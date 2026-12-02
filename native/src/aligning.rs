use crate::{
    feedback::MAX_FORCE,
    vehicle::{Contact, Wheel},
};

pub struct AligningForce {
    previous_steer: f32,
    front_load: f32,
    filtered: f32,
    gain: f32,
    cap: f32,
    rotation: f32,
    inverted: bool,
}

impl Default for AligningForce {
    fn default() -> Self {
        Self {
            previous_steer: 0.0,
            front_load: 0.0,
            filtered: 0.0,
            gain: 0.45,
            cap: 0.18,
            rotation: 900.0,
            inverted: false,
        }
    }
}

impl AligningForce {
    pub fn tune(&mut self, gain: f32, cap: f32, rotation: f32, inverted: bool) {
        *self = Self {
            gain: safe(gain).clamp(0.0, 1.0),
            cap: safe(cap).clamp(0.0, MAX_FORCE),
            rotation: safe(rotation).clamp(180.0, 1080.0),
            inverted,
            ..Self::default()
        };
    }

    pub fn clear(&mut self) {
        self.previous_steer = 0.0;
        self.front_load = 0.0;
        self.filtered = 0.0;
    }

    pub fn step(
        &mut self,
        dt: f32,
        steer: f32,
        speed: f32,
        wheels: &[Wheel; 4],
        contacts: &[Contact; 4],
    ) -> (f32, f32) {
        if ![dt, steer, speed].into_iter().all(f32::is_finite) || dt <= 0.0 {
            self.clear();
            return (0.0, 0.0);
        }
        let dt = dt.min(0.025);
        let steering_ratio = (self.rotation * 0.5).to_radians() / 0.53;
        let mut reaction = 0.0;
        let mut load = 0.0;
        for (wheel, contact) in wheels[..2].iter().zip(&contacts[..2]) {
            let slip_angle = contact
                .lateral_speed
                .abs()
                .atan2(contact.forward_speed.abs().max(1.5));
            let trail =
                0.018 + 0.050 / (1.0 + (slip_angle * 8.0).powi(2) + (wheel.slip * 5.0).powi(2));
            reaction -= safe(wheel.lateral * trail) / steering_ratio;
            load += safe(wheel.normal);
        }
        let movement = (speed.abs() / 4.0).clamp(0.0, 1.0);
        let damper = (-(steer - self.previous_steer) / dt * 0.12).clamp(-1.8, 1.8);
        let bump = ((load - self.front_load) / 4100.0).clamp(-0.35, 0.35) * steer.signum();
        let torque = if load > 100.0 {
            movement * (reaction * 0.55 + damper + bump)
        } else {
            0.0
        };
        self.previous_steer = steer;
        self.front_load = load;
        let sign = if self.inverted { -1.0 } else { 1.0 };
        let target = (torque * sign * self.gain / 7.0).clamp(-self.cap, self.cap);
        let low_pass = (target - self.filtered) * (1.0 - (-dt * 19.0).exp());
        self.filtered =
            (self.filtered + low_pass.clamp(-dt * 2.4, dt * 2.4)).clamp(-self.cap, self.cap);
        (torque, self.filtered)
    }
}

fn safe(value: f32) -> f32 {
    if value.is_finite() { value } else { 0.0 }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn self_alignment_fades_with_slip_and_respects_slew_and_inversion() {
        let mut ffb = AligningForce::default();
        let wheels = [Wheel {
            normal: 3250.0,
            lateral: 2500.0,
            ..Default::default()
        }; 4];
        let mut contacts = [Contact {
            forward_speed: 15.0,
            lateral_speed: 1.0,
            ..Default::default()
        }; 4];
        let dt = 1.0 / 120.0;
        let (normal, first) = ffb.step(dt, 0.4, 15.0, &wheels, &contacts);
        assert!(normal < 0.0 && first < 0.0 && first.abs() <= 2.4 * dt + 0.00001);
        let (low_slip, _) = ffb.step(dt, 0.4, 15.0, &wheels, &contacts);
        contacts
            .iter_mut()
            .for_each(|contact| contact.lateral_speed = 11.0);
        let (high_slip, _) = ffb.step(dt, 0.4, 15.0, &wheels, &contacts);
        assert!(high_slip.abs() < low_slip.abs() * 0.6);
        ffb.tune(1.0, 0.08, 540.0, true);
        let mut output = 0.0;
        for _ in 0..120 {
            (_, output) = ffb.step(dt, 0.4, 15.0, &wheels, &contacts);
        }
        assert!(output > 0.0 && output <= 0.08);
        assert_eq!(ffb.step(dt, f32::NAN, 15.0, &wheels, &contacts), (0.0, 0.0));
        assert_eq!(ffb.step(dt, 0.0, 0.0, &wheels, &contacts), (0.0, 0.0));
    }
}
