use crate::{
    road::{self, Key},
    traffic::{self, DriveArea, Position, Traffic},
};
use godot::prelude::*;

#[derive(GodotClass)]
#[class(init, base=RefCounted)]
struct DrivingTraffic {
    model: Option<Traffic>,
}

#[godot_api]
impl DrivingTraffic {
    #[func]
    fn configure(&mut self, seed: i64) {
        self.model = Some(Traffic::new(seed as u64));
    }

    #[func]
    #[allow(clippy::too_many_arguments)]
    fn step(
        &mut self,
        dt: f32,
        origin_x: i64,
        origin_z: i64,
        at: Vector3,
        forward: Vector3,
        settings: Vector4,
        speed: f32,
        blocked: PackedInt32Array,
    ) -> VarDictionary {
        let origin = Key(origin_x, origin_z);
        let Some(model) = &mut self.model else {
            return VarDictionary::new();
        };
        model.tick(
            dt,
            DriveArea {
                position: Position {
                    key: origin,
                    x: at.x,
                    z: at.z,
                },
                forward: [forward.x, forward.z],
                density: settings.x,
                wetness: settings.y,
                night: settings.z,
                speed: speed.clamp(0.0, 80.0),
                view: settings.w,
            },
            blocked.as_slice(),
        );
        let mut ids = Vec::new();
        let mut poses = Vec::new();
        for state in model.states() {
            let point = state.position.normal();
            let height = road::terrain_height(model.seed, point.key, point.x, point.z);
            let [x, z] = point.local(origin);
            ids.push(state.id);
            poses.extend([
                x,
                height + 0.59,
                z,
                state.yaw,
                state.speed,
                if state.brake { 1.0 } else { 0.0 },
                state.turn as f32,
                state.color,
            ]);
        }
        let mut result = VarDictionary::new();
        result.set("ids", &PackedInt32Array::from(ids.as_slice()).to_variant());
        result.set(
            "poses",
            &PackedFloat32Array::from(poses.as_slice()).to_variant(),
        );
        result
    }

    #[func]
    fn signal_phase(&self, x: i64, z: i64) -> i32 {
        self.model.as_ref().map_or(3, |model| {
            i32::from(traffic::signals(model.seed, Key(x, z), model.elapsed))
        })
    }
}
