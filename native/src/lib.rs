mod aligning;
mod calibration;
mod car_bridge;
mod devices;
mod feedback;
mod land;
mod road;
mod sdl;
mod stream;
mod traffic;
mod traffic_bridge;
mod vehicle;
mod world_bridge;

use godot::prelude::*;

struct DrivingExtension;

#[gdextension]
unsafe impl ExtensionLibrary for DrivingExtension {}

#[derive(GodotClass)]
#[class(init, base=RefCounted)]
struct DrivingNative;

#[godot_api]
impl DrivingNative {
    #[func]
    fn protocol_version(&self) -> i32 {
        1
    }

    #[func]
    fn resident_kib(&self) -> i64 {
        #[cfg(target_os = "linux")]
        if let Ok(status) = std::fs::read_to_string("/proc/self/status")
            && let Some(kib) = status.lines().find_map(|line| {
                line.strip_prefix("VmRSS:")?
                    .split_whitespace()
                    .next()?
                    .parse()
                    .ok()
            })
        {
            return kib;
        }
        0
    }
}
