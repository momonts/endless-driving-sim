// SDL handles live on the Godot main thread. The library outlives its functions and handles.
use crate::feedback::ForceOutput;
use libloading::Library;
use sdl3_sys::{
    guid::SDL_GUID,
    haptic::*,
    init::{SDL_INIT_HAPTIC, SDL_INIT_JOYSTICK, SDL_InitFlags},
    joystick::{SDL_Joystick, SDL_JoystickID},
};
use std::{
    ffi::{CStr, c_char, c_void},
    path::Path,
};

macro_rules! sdl_api {
    ($( $field:ident : $symbol:ident ( $( $arg:ty ),* ) $( -> $ret:ty )? ),+ $(,)?) => {
        struct Api {
            $( $field: unsafe extern "C" fn($( $arg ),*) $( -> $ret )?, )+
            _library: Library,
        }

        impl Api {
            fn load(path: &Path) -> Result<Self, String> {
                // All symbols use signatures from the pinned SDL3 C headers.
                unsafe {
                    let lib = Library::new(path).map_err(|error| error.to_string())?;
                    Ok(Self {
                        $( $field: *lib.get(concat!(stringify!($symbol), "\0").as_bytes())
                            .map_err(|error| error.to_string())?, )+
                        _library: lib,
                    })
                }
            }
        }
    };
}

sdl_api! {
    version: SDL_GetVersion() -> i32,
    error: SDL_GetError() -> *const c_char,
    init: SDL_InitSubSystem(SDL_InitFlags) -> bool,
    quit: SDL_QuitSubSystem(SDL_InitFlags),
    free: SDL_free(*mut c_void),
    set_events: SDL_SetJoystickEventsEnabled(bool),
    update: SDL_UpdateJoysticks(),
    ids: SDL_GetJoysticks(*mut i32) -> *mut SDL_JoystickID,
    open: SDL_OpenJoystick(SDL_JoystickID) -> *mut SDL_Joystick,
    close: SDL_CloseJoystick(*mut SDL_Joystick),
    connected: SDL_JoystickConnected(*mut SDL_Joystick) -> bool,
    name: SDL_GetJoystickName(*mut SDL_Joystick) -> *const c_char,
    serial: SDL_GetJoystickSerial(*mut SDL_Joystick) -> *const c_char,
    guid: SDL_GetJoystickGUID(*mut SDL_Joystick) -> SDL_GUID,
    num_axes: SDL_GetNumJoystickAxes(*mut SDL_Joystick) -> i32,
    num_buttons: SDL_GetNumJoystickButtons(*mut SDL_Joystick) -> i32,
    num_hats: SDL_GetNumJoystickHats(*mut SDL_Joystick) -> i32,
    axis: SDL_GetJoystickAxis(*mut SDL_Joystick, i32) -> i16,
    button: SDL_GetJoystickButton(*mut SDL_Joystick, i32) -> bool,
    hat: SDL_GetJoystickHat(*mut SDL_Joystick, i32) -> u8,
    haptic_open: SDL_OpenHapticFromJoystick(*mut SDL_Joystick) -> *mut SDL_Haptic,
    haptic_close: SDL_CloseHaptic(*mut SDL_Haptic),
    features: SDL_GetHapticFeatures(*mut SDL_Haptic) -> u32,
    supported: SDL_HapticEffectSupported(*mut SDL_Haptic, *const SDL_HapticEffect) -> bool,
    create: SDL_CreateHapticEffect(*mut SDL_Haptic, *const SDL_HapticEffect) -> SDL_HapticEffectID,
    update_effect: SDL_UpdateHapticEffect(*mut SDL_Haptic, SDL_HapticEffectID, *const SDL_HapticEffect) -> bool,
    run: SDL_RunHapticEffect(*mut SDL_Haptic, SDL_HapticEffectID, u32) -> bool,
    stop: SDL_StopHapticEffect(*mut SDL_Haptic, SDL_HapticEffectID) -> bool,
    destroy: SDL_DestroyHapticEffect(*mut SDL_Haptic, SDL_HapticEffectID),
    stop_all: SDL_StopHapticEffects(*mut SDL_Haptic) -> bool,
}

const FLAGS: SDL_InitFlags = SDL_InitFlags(SDL_INIT_JOYSTICK.0 | SDL_INIT_HAPTIC.0);

pub struct Sample {
    pub id: u32,
    pub key: String,
    pub name: String,
    pub constant: bool,
    pub axes: Vec<f32>,
    pub buttons: Vec<i32>,
    pub hats: Vec<i32>,
}

struct Device {
    id: SDL_JoystickID,
    stick: *mut SDL_Joystick,
    key: String,
    name: String,
    haptic: *mut SDL_Haptic,
    constant: bool,
    axes: i32,
    buttons: i32,
    hats: i32,
}

pub struct Sdl {
    devices: Vec<Device>,
    selected: Option<u32>,
    effect: Option<SDL_HapticEffectID>,
    api: Api,
}

impl Sdl {
    pub fn open(path: &Path) -> Result<Self, String> {
        if !path.is_absolute() {
            return Err("SDL3 must be loaded from an absolute application path.".into());
        }
        let api = Api::load(path)?;
        unsafe {
            let version = (api.version)();
            if version != 3_004_022 {
                return Err(format!("SDL3 runtime build {version}; expected 3004022."));
            }
            if !(api.init)(FLAGS) {
                return Err(format!(
                    "SDL3 joystick/haptic initialization failed: {}",
                    text((api.error)())
                ));
            }
            (api.set_events)(false);
        }
        Ok(Self {
            devices: vec![],
            selected: None,
            effect: None,
            api,
        })
    }

    pub fn refresh(&mut self) -> bool {
        let mut unplugged = false;
        unsafe {
            (self.api.update)();
            for index in (0..self.devices.len()).rev() {
                if !(self.api.connected)(self.devices[index].stick) {
                    if self.selected == Some(self.devices[index].id.0) {
                        self.stop();
                        self.selected = None;
                        unplugged = true;
                    }
                    let device = self.devices.swap_remove(index);
                    self.close_device(device);
                }
            }
            let mut count = 0;
            let ids = (self.api.ids)(&mut count);
            if !ids.is_null() {
                for &id in std::slice::from_raw_parts(ids, count.clamp(0, 64) as usize) {
                    if self.devices.iter().any(|device| device.id == id) {
                        continue;
                    }
                    let stick = (self.api.open)(id);
                    if stick.is_null() {
                        continue;
                    }
                    let name = text((self.api.name)(stick));
                    let guid = (self.api.guid)(stick);
                    let mut key: String =
                        guid.data.iter().map(|byte| format!("{byte:02x}")).collect();
                    let serial = text((self.api.serial)(stick));
                    if !serial.is_empty() {
                        key.push(':');
                        key.push_str(&serial);
                    }
                    let haptic = (self.api.haptic_open)(stick);
                    let constant = !haptic.is_null()
                        && (self.api.features)(haptic) & u32::from(SDL_HAPTIC_CONSTANT.0) != 0
                        && (self.api.supported)(haptic, &constant_effect(0.0, 75));
                    self.devices.push(Device {
                        id,
                        stick,
                        key,
                        name,
                        haptic,
                        constant,
                        axes: (self.api.num_axes)(stick).clamp(0, 64),
                        buttons: (self.api.num_buttons)(stick).clamp(0, 256),
                        hats: (self.api.num_hats)(stick).clamp(0, 16),
                    });
                }
                (self.api.free)(ids.cast());
            }
        }
        self.devices.sort_unstable_by_key(|device| device.id.0);
        unplugged
    }

    pub fn samples(&self) -> Vec<Sample> {
        self.devices
            .iter()
            .map(|device| unsafe {
                Sample {
                    id: device.id.0,
                    key: device.key.clone(),
                    name: device.name.clone(),
                    constant: device.constant,
                    axes: (0..device.axes)
                        .map(|axis| {
                            let raw = (self.api.axis)(device.stick, axis);
                            f32::from(raw) / if raw < 0 { 32768.0 } else { 32767.0 }
                        })
                        .collect(),
                    buttons: (0..device.buttons)
                        .map(|button| i32::from((self.api.button)(device.stick, button)))
                        .collect(),
                    hats: (0..device.hats)
                        .map(|hat| i32::from((self.api.hat)(device.stick, hat)))
                        .collect(),
                }
            })
            .collect()
    }

    pub fn select(&mut self, id: u32) -> bool {
        self.stop();
        self.selected = self
            .devices
            .iter()
            .find(|d| d.id.0 == id && d.constant)
            .map(|d| d.id.0);
        self.selected.is_some()
    }

    fn active_handle(&self) -> Option<*mut SDL_Haptic> {
        let selected = self.selected?;
        self.devices
            .iter()
            .find(|device| device.id.0 == selected)
            .map(|device| device.haptic)
    }

    fn close_device(&self, device: Device) {
        unsafe {
            if !device.haptic.is_null() {
                (self.api.haptic_close)(device.haptic);
            }
            (self.api.close)(device.stick);
        }
    }
}

impl ForceOutput for Sdl {
    fn play(&mut self, force: f32, duration_ms: u32) -> Result<(), String> {
        let haptic = self
            .active_handle()
            .ok_or("Directional force device is missing.")?;
        let pulse = constant_effect(force, duration_ms);
        unsafe {
            let effect = if let Some(effect) = self.effect {
                if !(self.api.update_effect)(haptic, effect, &pulse) {
                    return Err(format!(
                        "SDL3 could not update the force: {}",
                        text((self.api.error)())
                    ));
                }
                effect
            } else {
                let id = (self.api.create)(haptic, &pulse);
                if id.0 < 0 {
                    return Err(format!(
                        "SDL3 could not create the force: {}",
                        text((self.api.error)())
                    ));
                }
                self.effect = Some(id);
                id
            };
            // Updating the effect alone does not renew its duration. Run explicitly once.
            if !(self.api.run)(haptic, effect, 1) {
                return Err(format!(
                    "SDL3 could not run the force: {}",
                    text((self.api.error)())
                ));
            }
        }
        Ok(())
    }

    fn stop(&mut self) {
        let effect = self.effect.take();
        if let (Some(haptic), Some(effect)) = (self.active_handle(), effect) {
            unsafe {
                if !(self.api.stop)(haptic, effect) {
                    (self.api.stop_all)(haptic);
                }
                (self.api.destroy)(haptic, effect);
            }
        }
    }
}

impl Drop for Sdl {
    fn drop(&mut self) {
        self.stop();
        for device in std::mem::take(&mut self.devices) {
            self.close_device(device);
        }
        unsafe { (self.api.quit)(FLAGS) };
    }
}

fn constant_effect(force: f32, duration_ms: u32) -> SDL_HapticEffect {
    // Initialize the entire union before handing it to the C driver.
    let mut effect: SDL_HapticEffect = unsafe { std::mem::zeroed() };
    effect.constant = SDL_HapticConstant {
        r#type: SDL_HAPTIC_CONSTANT,
        direction: SDL_HapticDirection {
            r#type: SDL_HAPTIC_CARTESIAN,
            dir: [1, 0, 0],
        },
        level: (force * f32::from(i16::MAX)).round() as i16,
        length: duration_ms,
        ..Default::default()
    };
    effect
}

unsafe fn text(value: *const c_char) -> String {
    if value.is_null() {
        return String::new();
    }
    unsafe { CStr::from_ptr(value) }
        .to_string_lossy()
        .into_owned()
}
