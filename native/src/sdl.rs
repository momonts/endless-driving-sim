// SDL handles live on the Godot main thread. The library outlives its functions and handles.
use crate::feedback::{ForceOutput, PULSE_MS};
use libloading::Library;
use sdl3_sys::{
    guid::SDL_GUID,
    haptic::*,
    hints::{
        SDL_HINT_JOYSTICK_DIRECTINPUT, SDL_HINT_JOYSTICK_GAMEINPUT,
        SDL_HINT_JOYSTICK_GAMEINPUT_RAW, SDL_HINT_OVERRIDE, SDL_HintPriority,
    },
    init::{SDL_INIT_HAPTIC, SDL_INIT_JOYSTICK, SDL_InitFlags},
    joystick::{SDL_JOYSTICK_TYPE_GAMEPAD, SDL_Joystick, SDL_JoystickID, SDL_JoystickType},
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
    set_hint: SDL_SetHintWithPriority(*const c_char, *const c_char, SDL_HintPriority) -> bool,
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
    joystick_type: SDL_GetJoystickType(*mut SDL_Joystick) -> SDL_JoystickType,
    num_axes: SDL_GetNumJoystickAxes(*mut SDL_Joystick) -> i32,
    num_buttons: SDL_GetNumJoystickButtons(*mut SDL_Joystick) -> i32,
    num_hats: SDL_GetNumJoystickHats(*mut SDL_Joystick) -> i32,
    axis: SDL_GetJoystickAxis(*mut SDL_Joystick, i32) -> i16,
    button: SDL_GetJoystickButton(*mut SDL_Joystick, i32) -> bool,
    hat: SDL_GetJoystickHat(*mut SDL_Joystick, i32) -> u8,
    is_haptic: SDL_IsJoystickHaptic(*mut SDL_Joystick) -> bool,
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
    pub guid: String,
    pub name: String,
    pub gamepad: bool,
    pub constant: bool,
    pub haptic_status: String,
    pub axes: Vec<f32>,
    pub buttons: Vec<i32>,
    pub hats: Vec<i32>,
}

struct Device {
    id: SDL_JoystickID,
    stick: *mut SDL_Joystick,
    key: String,
    guid: String,
    name: String,
    gamepad: bool,
    haptic: *mut SDL_Haptic,
    constant: bool,
    haptic_status: String,
    axes: i32,
    buttons: i32,
    hats: i32,
}

struct ActiveEffect {
    id: SDL_HapticEffectID,
    pulse: Pulse,
}

pub struct Sdl {
    devices: Vec<Device>,
    selected: Option<u32>,
    effect: Option<ActiveEffect>,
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
            if cfg!(target_os = "windows") {
                // SDL's GameInput joystick path can claim a wheel before DirectInput,
                // but this SDL release provides no GameInput haptic backend.
                (api.set_hint)(
                    SDL_HINT_JOYSTICK_GAMEINPUT,
                    c"0".as_ptr(),
                    SDL_HINT_OVERRIDE,
                );
                (api.set_hint)(
                    SDL_HINT_JOYSTICK_GAMEINPUT_RAW,
                    c"0".as_ptr(),
                    SDL_HINT_OVERRIDE,
                );
                (api.set_hint)(
                    SDL_HINT_JOYSTICK_DIRECTINPUT,
                    c"1".as_ptr(),
                    SDL_HINT_OVERRIDE,
                );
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
                    let raw_guid = (self.api.guid)(stick);
                    let guid: String = raw_guid
                        .data
                        .iter()
                        .map(|byte| format!("{byte:02x}"))
                        .collect();
                    let mut key = guid.clone();
                    let serial = text((self.api.serial)(stick));
                    if !serial.is_empty() {
                        key.push(':');
                        key.push_str(&serial);
                    }
                    let (haptic, haptic_status) = self.open_haptic(stick);
                    self.devices.push(Device {
                        id,
                        stick,
                        key,
                        guid,
                        name,
                        gamepad: (self.api.joystick_type)(stick) == SDL_JOYSTICK_TYPE_GAMEPAD,
                        haptic,
                        constant: !haptic.is_null(),
                        haptic_status,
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

    fn open_haptic(&self, stick: *mut SDL_Joystick) -> (*mut SDL_Haptic, String) {
        let none = std::ptr::null_mut();
        unsafe {
            if !(self.api.is_haptic)(stick) {
                return (
                    none,
                    "SDL3 reports no directional haptic device for this input".into(),
                );
            }
            let haptic = (self.api.haptic_open)(stick);
            if haptic.is_null() {
                return (
                    none,
                    format!(
                        "SDL3 could not open force feedback: {}",
                        text((self.api.error)())
                    ),
                );
            }
            let pulse = Pulse::new(0.0, PULSE_MS);
            if (self.api.features)(haptic) & u32::from(SDL_HAPTIC_CONSTANT.0) == 0
                || !(self.api.supported)(haptic, &pulse.effect())
            {
                (self.api.haptic_close)(haptic);
                return (
                    none,
                    "The haptic device does not report constant-force support".into(),
                );
            }
            (haptic, "Steering-axis constant force available".into())
        }
    }

    pub fn samples(&self) -> Vec<Sample> {
        self.devices
            .iter()
            .map(|device| unsafe {
                Sample {
                    id: device.id.0,
                    key: device.key.clone(),
                    guid: device.guid.clone(),
                    name: device.name.clone(),
                    gamepad: device.gamepad,
                    constant: device.constant,
                    haptic_status: device.haptic_status.clone(),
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

    pub fn select(&mut self, id: u32) -> Result<(), String> {
        self.stop();
        self.selected = None;
        let device = self
            .devices
            .iter()
            .find(|device| device.id.0 == id)
            .ok_or("The selected force feedback device is disconnected")?;
        if !device.constant {
            return Err(device.haptic_status.clone());
        }
        self.selected = Some(id);
        Ok(())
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
        let pulse = Pulse::new(force, duration_ms);
        unsafe {
            let effect = if let Some(active) = &mut self.effect {
                // DirectInput requests all effect parameters if an SDL update
                // changes none. Refresh equal pulses by starting them again.
                if active.pulse != pulse {
                    if !(self.api.update_effect)(haptic, active.id, &pulse.effect()) {
                        return Err(format!(
                            "SDL3 could not update the force: {}",
                            text((self.api.error)())
                        ));
                    }
                    active.pulse = pulse;
                }
                active.id
            } else {
                let id = (self.api.create)(haptic, &pulse.effect());
                if id.0 < 0 {
                    return Err(format!(
                        "SDL3 could not create the force: {}",
                        text((self.api.error)())
                    ));
                }
                self.effect = Some(ActiveEffect { id, pulse });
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
                if !(self.api.stop)(haptic, effect.id) {
                    (self.api.stop_all)(haptic);
                }
                (self.api.destroy)(haptic, effect.id);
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

#[derive(Clone, Copy, PartialEq, Eq)]
struct Pulse {
    level: i16,
    duration_ms: u32,
}

impl Pulse {
    fn new(force: f32, duration_ms: u32) -> Self {
        Self {
            level: (force * f32::from(i16::MAX)).round() as i16,
            duration_ms,
        }
    }

    fn effect(self) -> SDL_HapticEffect {
        // Initialize the entire union before handing it to the C driver.
        let mut effect: SDL_HapticEffect = unsafe { std::mem::zeroed() };
        effect.constant = SDL_HapticConstant {
            r#type: SDL_HAPTIC_CONSTANT,
            direction: SDL_HapticDirection {
                r#type: SDL_HAPTIC_STEERING_AXIS,
                dir: [0, 0, 0],
            },
            level: self.level,
            length: self.duration_ms,
            ..Default::default()
        };
        effect
    }
}

unsafe fn text(value: *const c_char) -> String {
    if value.is_null() {
        return String::new();
    }
    unsafe { CStr::from_ptr(value) }
        .to_string_lossy()
        .into_owned()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pulse_uses_the_steering_axis_with_signed_finite_duration_force() {
        for force in [-0.125, 0.125] {
            let pulse = Pulse::new(force, PULSE_MS);
            let effect = unsafe { pulse.effect().constant };
            assert!(effect.r#type == SDL_HAPTIC_CONSTANT);
            assert!(effect.direction.r#type == SDL_HAPTIC_STEERING_AXIS);
            assert_eq!(effect.level, if force < 0.0 { -4096 } else { 4096 });
            assert_eq!(effect.length, PULSE_MS);
        }
        assert!(Pulse::new(0.125, PULSE_MS) == Pulse::new(0.125001, PULSE_MS));
    }
}
