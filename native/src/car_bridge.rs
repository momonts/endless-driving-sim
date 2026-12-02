use crate::aligning::AligningForce;
use crate::vehicle::{self, Car, Contact, DriverInput, MOUNTS};
use godot::prelude::*;

#[derive(GodotClass)]
#[class(init, base=RefCounted)]
struct DrivingCar {
    car: Car,
    feedback: AligningForce,
}

#[godot_api]
impl DrivingCar {
    #[func]
    fn rig(&self) -> VarDictionary {
        let mut result = VarDictionary::new();
        let mounts = MOUNTS.map(|p| Vector3::new(p[0], p[1], p[2]));
        let com = vehicle::COM;
        result.set(
            "mounts",
            &PackedVector3Array::from(&mounts[..]).to_variant(),
        );
        result.set("center", Vector3::new(com[0], com[1], com[2]));
        result.set("mass", vehicle::MASS);
        result.set("radius", vehicle::RADIUS);
        result.set("rest", vehicle::REST);
        result.set("ray", vehicle::REST + vehicle::DROOP + vehicle::RADIUS);
        result.set("spawn_height", vehicle::SPAWN_HEIGHT);
        result
    }

    #[func]
    fn steer_angles(&self, amount: f32, speed: f32) -> Vector2 {
        let [left, right] = Car::turn_angles(amount, speed);
        Vector2::new(left, right)
    }

    #[func]
    fn reset(&mut self) {
        self.car = Car::default();
        self.feedback.clear();
    }

    #[func]
    fn tune_feedback(&mut self, gain: f32, cap: f32, rotation: f32, inverted: bool) {
        self.feedback.tune(gain, cap, rotation, inverted);
    }

    #[func]
    fn step(
        &mut self,
        dt: f32,
        speed: f32,
        controls: PackedFloat32Array,
        contacts: PackedFloat32Array,
    ) -> PackedFloat32Array {
        let values = controls.as_slice();
        if values.len() != 9 || contacts.len() != 24 {
            return PackedFloat32Array::new();
        }
        let gear = if values[5].is_finite() && (-1.0..=5.0).contains(&values[5]) {
            Some(values[5] as i8)
        } else {
            None
        };
        let input = DriverInput {
            throttle: values[1],
            brake: values[2],
            clutch: values[3],
            handbrake: values[4],
            gear,
            automatic: values[6] > 0.5,
            auto_clutch: values[7] > 0.5,
            ignition: values[8] > 0.5,
        };
        let mut wheels = [Contact::default(); 4];
        for (wheel, record) in wheels.iter_mut().zip(contacts.as_slice().chunks_exact(6)) {
            *wheel = Contact {
                touching: record[0] > 0.5,
                length: record[1],
                normal_speed: record[2],
                forward_speed: record[3],
                lateral_speed: record[4],
                grip: record[5],
            };
        }
        self.car.tick(dt, input, wheels, speed);
        let (torque, command) = self
            .feedback
            .step(dt, values[0], speed, &self.car.wheels, &wheels);
        let mut out = [0.0; 25];
        out[23] = torque;
        out[24] = command;
        out[0] = self.car.rpm;
        out[1] = f32::from(self.car.gear);
        out[2] = self.car.drag;
        for (wheel, record) in self.car.wheels.iter().zip(out[3..23].chunks_exact_mut(5)) {
            record.copy_from_slice(&[
                wheel.normal,
                wheel.forward,
                wheel.lateral,
                wheel.spin,
                wheel.slip,
            ]);
        }
        PackedFloat32Array::from(&out[..])
    }
}
