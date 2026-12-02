// SI units. Wheel angular speed is positive in forward travel. A positive
// steering angle turns right and a positive lateral force points to the right.
use std::f32::consts::TAU;

const FINAL_DRIVE: f32 = 4.10;
const RATIOS: [f32; 7] = [-3.35, 0.0, 3.55, 1.93, 1.33, 0.97, 0.78];
const TORQUE_CURVE: [(f32, f32); 7] = [
    (800.0, 89.0),
    (1500.0, 126.0),
    (2700.0, 152.0),
    (4200.0, 170.0),
    (5200.0, 161.0),
    (6200.0, 135.0),
    (6800.0, 0.0),
];
const IDLE: f32 = 860.0;
const ENGINE_INERTIA: f32 = 0.31;
const WHEEL_INERTIA: f32 = 1.18;

pub const MASS: f32 = 1250.0;
pub const RADIUS: f32 = 0.305;
pub const REST: f32 = 0.36;
pub const DROOP: f32 = 0.14;
pub const HALF_TRACK: f32 = 0.75;
pub const HALF_WHEELBASE: f32 = 1.30;
pub const SPAWN_HEIGHT: f32 = 0.65;
pub const COM: [f32; 3] = [0.0, -0.13, -0.12];
pub const MOUNTS: [[f32; 3]; 4] = [
    [-HALF_TRACK, 0.0, -HALF_WHEELBASE],
    [HALF_TRACK, 0.0, -HALF_WHEELBASE],
    [-HALF_TRACK, 0.0, HALF_WHEELBASE],
    [HALF_TRACK, 0.0, HALF_WHEELBASE],
];

const SPRING: f32 = 34_000.0;
const DAMPER: f32 = 3_650.0;
const BUMP_STOP: f32 = 78_000.0;
const GRIP: f32 = 1.02;

#[derive(Clone, Copy)]
pub struct DriverInput {
    pub throttle: f32,
    pub brake: f32,
    pub clutch: f32,
    pub handbrake: f32,
    pub gear: Option<i8>,
    pub automatic: bool,
    pub auto_clutch: bool,
    pub ignition: bool,
}

impl Default for DriverInput {
    fn default() -> Self {
        Self {
            throttle: 0.0,
            brake: 0.0,
            clutch: 0.0,
            handbrake: 0.0,
            gear: None,
            automatic: true,
            auto_clutch: true,
            ignition: true,
        }
    }
}

#[derive(Clone, Copy, Default)]
pub struct Contact {
    pub touching: bool,
    pub length: f32,
    pub normal_speed: f32,
    pub forward_speed: f32,
    pub lateral_speed: f32,
    pub grip: f32,
}

#[derive(Clone, Copy, Default)]
pub struct Wheel {
    pub normal: f32,
    pub forward: f32,
    pub lateral: f32,
    pub spin: f32,
    pub slip: f32,
}

pub struct Car {
    pub gear: i8,
    pub wheels: [Wheel; 4],
    pub rpm: f32,
    pub drag: f32,
    shift_timer: f32,
    ignition_was_on: bool,
}

impl Default for Car {
    fn default() -> Self {
        Self {
            gear: 1,
            wheels: [Wheel::default(); 4],
            rpm: IDLE,
            drag: 0.0,
            shift_timer: 0.0,
            ignition_was_on: true,
        }
    }
}

impl Car {
    pub fn turn_angles(input: f32, speed: f32) -> [f32; 2] {
        let rack = finite(input).clamp(-1.0, 1.0);
        let limit = 0.53 / (1.0 + 0.00135 * finite(speed).powi(2));
        let angle = rack * limit;
        if angle.abs() < 0.0001 {
            return [0.0, 0.0];
        }
        let wheelbase = HALF_WHEELBASE * 2.0;
        let turn_radius = wheelbase / angle.tan();
        [
            (wheelbase / (turn_radius + HALF_TRACK)).atan(),
            (wheelbase / (turn_radius - HALF_TRACK)).atan(),
        ]
    }

    pub fn tick(&mut self, dt: f32, mut input: DriverInput, contacts: [Contact; 4], speed: f32) {
        let dt = finite(dt).clamp(0.001, 0.025);
        let speed = finite(speed);
        input.throttle = unit(input.throttle);
        input.brake = unit(input.brake);
        input.clutch = unit(input.clutch);
        input.handbrake = unit(input.handbrake);
        self.shift_timer = (self.shift_timer - dt).max(0.0);

        let previous = self.gear;
        if let Some(request) = input.gear.filter(|gear| (-1..=5).contains(gear)) {
            // Reverse and forward changes must wait until the chassis is nearly stopped.
            if (request >= 0 || speed <= 0.9) && (request <= 0 || speed >= -0.9) {
                self.gear = request;
            }
        } else if input.automatic && self.gear > 0 && self.shift_timer == 0.0 {
            if self.rpm > 5600.0 && self.gear < 5 && speed > 9.0 {
                self.gear += 1;
            } else if self.gear > 1 && (self.rpm < 1700.0 || speed < 4.0) {
                self.gear -= 1;
            }
        }
        if self.gear != previous {
            self.shift_timer = 0.32;
        }
        if input.ignition && !self.ignition_was_on {
            self.rpm = self.rpm.max(IDLE);
        }
        self.ignition_was_on = input.ignition;

        let engine = self.rpm * TAU / 60.0;
        let ratio = RATIOS[(self.gear + 1) as usize] * FINAL_DRIVE;
        let shaft = (self.wheels[0].spin + self.wheels[1].spin) * 0.5 * ratio;
        let throttle = if input.ignition && self.rpm > 380.0 {
            input.throttle
        } else {
            0.0
        };
        let friction = (8.0 + 0.115 * engine) * (engine / 12.0).clamp(0.0, 1.0);
        let idle = if input.ignition && self.rpm > 380.0 {
            ((IDLE + 125.0 - self.rpm) * 0.155).clamp(0.0, 48.0)
        } else {
            0.0
        };
        let motor = torque_at(self.rpm) * throttle + idle - friction;

        let mut engagement = 1.0 - input.clutch;
        if input.automatic || input.auto_clutch {
            let release = ((self.rpm - 780.0) / 820.0).clamp(0.0, 1.0);
            let launch = 0.07 + throttle * 0.35;
            engagement *= release.max(launch);
            if speed.abs() < 1.0 && input.brake > 0.22 && throttle < 0.15 {
                engagement = 0.0;
            }
            if self.shift_timer > 0.22 {
                engagement *= (0.32 - self.shift_timer) * 8.0;
            }
        }
        let coupled = if ratio == 0.0 {
            0.0
        } else {
            ((engine - shaft) * 3.1).clamp(-200.0, 210.0) * engagement
        };
        self.rpm =
            ((engine + (motor - coupled) * dt / ENGINE_INERTIA) * 60.0 / TAU).clamp(0.0, 7000.0);
        let axle_torque = coupled * ratio * 0.88;
        for (index, contact) in contacts.into_iter().enumerate() {
            let front = index < 2;
            let torque = if front { axle_torque * 0.5 } else { 0.0 };
            let brake = if front {
                input.brake * 1050.0
            } else {
                input.brake * 550.0 + input.handbrake * 1050.0
            };
            let wheel = &mut self.wheels[index];
            let abs = if input.auto_clutch
                && brake > 0.0
                && input.handbrake == 0.0
                && contact.forward_speed.abs() > 4.0
                && wheel.slip * contact.forward_speed.signum() < -0.17
            {
                0.47
            } else {
                1.0
            };
            *wheel = solve_wheel(dt, contact, wheel.spin, torque, brake * abs);
        }
        self.drag = 0.39 * speed * speed.abs();
    }
}

fn finite(value: f32) -> f32 {
    if value.is_finite() { value } else { 0.0 }
}
fn unit(value: f32) -> f32 {
    finite(value).clamp(0.0, 1.0)
}

fn torque_at(rpm: f32) -> f32 {
    for pair in TORQUE_CURVE.windows(2) {
        let [(a, lo), (b, hi)] = [pair[0], pair[1]];
        if rpm <= b {
            return lo + (hi - lo) * ((rpm - a) / (b - a)).clamp(0.0, 1.0);
        }
    }
    0.0
}

fn solve_wheel(dt: f32, c: Contact, spin: f32, drive: f32, brake: f32) -> Wheel {
    let angular = spin * WHEEL_INERTIA + drive * dt;
    if !c.touching
        || ![
            c.length,
            c.normal_speed,
            c.forward_speed,
            c.lateral_speed,
            c.grip,
        ]
        .into_iter()
        .all(f32::is_finite)
    {
        return Wheel {
            spin: sign_subtract(angular, brake * dt + angular.abs() * 0.002) / WHEEL_INERTIA,
            ..Wheel::default()
        };
    }

    let compression = (REST - c.length).max(0.0);
    let spring = SPRING * compression + BUMP_STOP * (compression - 0.19).max(0.0);
    let normal = (spring - DAMPER * c.normal_speed).clamp(0.0, 17_000.0);
    let maximum = normal * GRIP * c.grip.clamp(0.25, 1.15);
    let reference = c.forward_speed.abs().max(2.0);
    let mechanical = dt / (MASS * 0.25);
    let long_compliance = reference / (normal * 10.0 + 1.0) + mechanical;
    let lat_compliance = reference / (normal * 6.5 + 1.0) + mechanical;
    let mut lateral = (-c.lateral_speed / lat_compliance).clamp(-maximum, maximum);
    // Reserve friction for the other axis. The lateral request saturates smoothly.
    lateral *= 0.85;
    let forward_limit = (maximum.powi(2) - lateral.powi(2)).max(0.0).sqrt();
    let locked = (-c.forward_speed / long_compliance).clamp(-forward_limit, forward_limit);
    let rolling_torque = 0.011 * normal * RADIUS * (c.forward_speed * 1.5).tanh();
    let available = angular - rolling_torque * dt;
    let lock_reaction = available - locked * RADIUS * dt;
    let (forward, spin) = if lock_reaction.abs() <= brake * dt {
        (locked, 0.0)
    } else {
        let momentum = available - lock_reaction.signum() * brake * dt;
        // Implicit wheel coupling avoids an explicit step oscillation near rest.
        let rolling = momentum / WHEEL_INERTIA * RADIUS;
        let impulse_compliance = dt * RADIUS.powi(2) / WHEEL_INERTIA;
        let force = ((rolling - c.forward_speed) / (long_compliance + impulse_compliance))
            .clamp(-forward_limit, forward_limit);
        (force, (momentum - force * RADIUS * dt) / WHEEL_INERTIA)
    };
    Wheel {
        normal,
        forward,
        lateral,
        spin: spin.clamp(-1000.0, 1000.0),
        slip: (spin * RADIUS - c.forward_speed) / reference,
    }
}

fn sign_subtract(value: f32, amount: f32) -> f32 {
    value.signum() * (value.abs() - amount).max(0.0)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ackermann_inside_turns_further_and_high_speed_reduces_angle() {
        let left = Car::turn_angles(-1.0, 0.0);
        let right = Car::turn_angles(1.0, 0.0);
        assert!(right[1] > right[0] && right[0] > 0.0);
        assert_eq!(left, [-right[1], -right[0]]);
        assert!(Car::turn_angles(1.0, 35.0)[1] < 0.5 * right[1]);
    }

    #[test]
    fn rest_airborne_and_combined_slip_are_bounded() {
        let c = Contact {
            touching: true,
            length: REST - 0.09,
            grip: 1.0,
            ..Default::default()
        };
        let rest = solve_wheel(1.0 / 120.0, c, 0.0, 0.0, 1500.0);
        assert_eq!((rest.forward, rest.lateral, rest.spin), (0.0, 0.0, 0.0));
        assert!((rest.normal - 3060.0).abs() < 0.02);
        let c = Contact {
            forward_speed: 11.0,
            lateral_speed: -8.0,
            grip: 0.65,
            ..c
        };
        let sliding = solve_wheel(1.0 / 120.0, c, 0.0, 0.0, 1500.0);
        assert!(sliding.forward < 0.0 && sliding.lateral > 0.0);
        assert!(sliding.forward.hypot(sliding.lateral) <= sliding.normal * GRIP * c.grip + 0.01);
        let air = solve_wheel(1.0 / 120.0, Contact::default(), 0.0, 350.0, 0.0);
        assert!(air.spin > 0.0 && air.normal == 0.0 && air.forward == 0.0);
    }

    #[test]
    fn reverse_and_manual_clutch() {
        let mut car = Car::default();
        let air = [Contact::default(); 4];
        let reverse = DriverInput {
            gear: Some(-1),
            throttle: 0.65,
            ..Default::default()
        };
        car.tick(1.0 / 120.0, reverse, air, 5.0);
        assert_eq!(car.gear, 1);
        car = Car::default();
        car.tick(1.0 / 120.0, reverse, air, 0.0);
        for _ in 0..72 {
            car.tick(1.0 / 120.0, reverse, air, 0.0);
        }
        assert_eq!(car.gear, -1);
        assert!(car.wheels[0].spin < -5.0);
        let mut car = Car::default();
        let manual = DriverInput {
            gear: Some(2),
            automatic: false,
            auto_clutch: false,
            clutch: 1.0,
            throttle: 0.6,
            ..Default::default()
        };
        car.tick(1.0 / 120.0, manual, air, 0.0);
        assert_eq!(car.gear, 2);
        assert_eq!(car.wheels[0].spin, 0.0);
        assert!(car.rpm > IDLE);
    }
}
