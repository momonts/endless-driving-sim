#[derive(Clone, Copy)]
pub struct Axis {
    pub rest: f32,
    pub negative: f32,
    pub positive: f32,
    pub deadzone: f32,
    pub bipolar: bool,
    pub inverted: bool,
}

impl Axis {
    pub fn map(self, raw: f32) -> Option<f32> {
        if ![raw, self.rest, self.negative, self.positive, self.deadzone]
            .into_iter()
            .all(f32::is_finite)
        {
            return None;
        }
        let right = self.positive - self.rest;
        let left = self.negative - self.rest;
        if right.abs() < 0.075
            || (self.bipolar && (left.abs() < 0.075 || right.signum() == left.signum()))
        {
            return None;
        }
        let delta = raw - self.rest;
        let right_side = delta * right >= 0.0;
        let normalized = if right_side {
            delta / right
        } else if self.bipolar {
            -delta / left
        } else {
            0.0
        };
        let deadzone = self.deadzone.clamp(0.0, 0.25);
        let sign = if self.inverted && self.bipolar {
            -1.0
        } else {
            1.0
        };
        let mut value = normalized.signum()
            * ((normalized.abs() - deadzone) / (1.0 - deadzone)).clamp(0.0, 1.0);
        if self.inverted && !self.bipolar {
            value = 1.0 - value;
        }
        Some(sign * value)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn asymmetric_wheel_and_combined_pedals() {
        let wheel = Axis {
            rest: 0.1,
            negative: 1.0,
            positive: -0.7,
            deadzone: 0.04,
            bipolar: true,
            inverted: false,
        };
        assert_eq!(wheel.map(0.11), Some(0.0));
        assert_eq!(wheel.map(-0.71), Some(1.0));
        assert_eq!(wheel.map(0.99).unwrap().round(), -1.0);
        assert_eq!(
            Axis {
                inverted: true,
                ..wheel
            }
            .map(-0.8),
            Some(-1.0)
        );
        let gas = Axis {
            rest: 0.0,
            positive: -1.0,
            bipolar: false,
            ..wheel
        };
        let brake = Axis {
            positive: 1.0,
            ..gas
        };
        assert_eq!(gas.map(-1.0), Some(1.0));
        assert_eq!(brake.map(-1.0), Some(0.0));
        assert_eq!(gas.map(1.0), Some(0.0));
        assert_eq!(brake.map(1.0), Some(1.0));
        assert_eq!(gas.map(f32::NAN), None);
        assert_eq!(
            Axis {
                positive: 0.01,
                ..gas
            }
            .map(0.0),
            None
        );
    }
}
