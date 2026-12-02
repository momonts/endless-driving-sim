use crate::{feedback::Watchdog, sdl::Sdl};
use godot::prelude::*;
use std::{path::Path, time::Instant};

#[derive(GodotClass)]
#[class(init, base=RefCounted)]
pub struct DrivingDevices {
    sdl: Option<Sdl>,
    watchdog: Watchdog,
    status: String,
}

#[godot_api]
impl DrivingDevices {
    #[func]
    fn calibrate(&self, value: f32, calibration: Vector4, bipolar: bool, inverted: bool) -> f32 {
        crate::calibration::Axis {
            rest: calibration.x,
            negative: calibration.y,
            positive: calibration.z,
            deadzone: calibration.w,
            bipolar,
            inverted,
        }
        .map(value)
        .unwrap_or(f32::NAN)
    }

    #[func]
    fn initialize(&mut self, library: GString) -> bool {
        self.shutdown();
        match Sdl::open(Path::new(&library.to_string())) {
            Ok(sdl) => {
                self.sdl = Some(sdl);
                self.status = "SDL3 ready · force off".into();
                true
            }
            Err(message) => {
                self.status =
                    format!("SDL3 unavailable · keyboard/controller available ({message})");
                false
            }
        }
    }

    #[func]
    fn poll(&mut self) -> VarArray {
        let mut result = VarArray::new();
        let Some(sdl) = &mut self.sdl else {
            return result;
        };
        if sdl.refresh() {
            self.watchdog.disarm(sdl);
            self.status = "Wheel disconnected · force off".into();
        }
        for sample in sdl.samples() {
            let mut entry = VarDictionary::new();
            entry.set("id", sample.id);
            entry.set("key", &GString::from(&sample.key).to_variant());
            entry.set("guid", &GString::from(&sample.guid).to_variant());
            entry.set("name", &GString::from(&sample.name).to_variant());
            entry.set("gamepad", sample.gamepad);
            entry.set("constant", sample.constant);
            entry.set(
                "haptic_status",
                &GString::from(&sample.haptic_status).to_variant(),
            );
            entry.set(
                "axes",
                &PackedFloat32Array::from(sample.axes.as_slice()).to_variant(),
            );
            entry.set(
                "buttons",
                &PackedInt32Array::from(sample.buttons.as_slice()).to_variant(),
            );
            entry.set(
                "hats",
                &PackedInt32Array::from(sample.hats.as_slice()).to_variant(),
            );
            result.push(&entry.to_variant());
        }
        result
    }

    #[func]
    fn status(&self) -> GString {
        GString::from(&self.status)
    }

    #[func]
    fn arm(&mut self, device: u32) -> bool {
        let Some(sdl) = &mut self.sdl else {
            return false;
        };
        self.watchdog.disarm(sdl);
        if let Err(error) = sdl.select(device) {
            self.status = error;
            return false;
        }
        self.watchdog.arm(Instant::now());
        self.status = "Directional force armed".into();
        true
    }

    #[func]
    fn submit(&mut self, force: f32, valid: bool) -> bool {
        let Some(sdl) = &mut self.sdl else {
            return false;
        };
        let now = Instant::now();
        if let Err(error) = self.watchdog.sample(now, now, force, valid, sdl) {
            self.status = error;
        }
        self.watchdog.armed()
    }

    #[func]
    fn stop(&mut self) {
        if let Some(sdl) = &mut self.sdl {
            self.watchdog.disarm(sdl);
            self.status = "Force off".into();
        }
    }

    #[func]
    fn shutdown(&mut self) {
        self.stop();
        self.sdl = None;
    }
}
