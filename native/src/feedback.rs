use std::time::{Duration, Instant};

pub const PULSE_MS: u32 = 75;
const REFRESH: Duration = Duration::from_millis(30);
const TIMEOUT: Duration = Duration::from_millis(100);
pub const MAX_FORCE: f32 = 0.35;

pub trait ForceOutput {
    fn play(&mut self, force: f32, duration_ms: u32) -> Result<(), String>;
    fn stop(&mut self);
}

#[derive(Default)]
pub struct Watchdog {
    armed: bool,
    last_pulse: Option<Instant>,
    last_sample: Option<Instant>,
}

impl Watchdog {
    pub fn arm(&mut self, now: Instant) {
        self.armed = true;
        self.last_sample = Some(now);
        self.last_pulse = None;
    }

    pub fn armed(&self) -> bool {
        self.armed
    }

    pub fn disarm(&mut self, output: &mut impl ForceOutput) {
        output.stop();
        *self = Self::default();
    }

    pub fn sample(
        &mut self,
        now: Instant,
        timestamp: Instant,
        force: f32,
        valid: bool,
        output: &mut impl ForceOutput,
    ) -> Result<(), String> {
        if !self.armed {
            return Ok(());
        }
        let current = now
            .checked_duration_since(timestamp)
            .is_some_and(|age| age < TIMEOUT);
        let continuous = self.last_sample.is_some_and(|last| {
            timestamp
                .checked_duration_since(last)
                .is_some_and(|gap| gap < TIMEOUT)
        });
        if !valid || !force.is_finite() || !current || !continuous {
            self.disarm(output);
            return Err("Force feedback stopped because input was interrupted.".into());
        }
        self.last_sample = Some(timestamp);
        if force.abs() < 0.0005 {
            if self.last_pulse.take().is_some() {
                output.stop();
            }
        } else if self.last_pulse.is_none_or(|last| now - last >= REFRESH) {
            if let Err(error) = output.play(force.clamp(-MAX_FORCE, MAX_FORCE), PULSE_MS) {
                self.disarm(output);
                return Err(error);
            }
            self.last_pulse = Some(now);
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[derive(Default)]
    struct Fake {
        pulses: Vec<(f32, u32)>,
        stops: usize,
        failed: bool,
    }

    impl ForceOutput for Fake {
        fn play(&mut self, force: f32, duration_ms: u32) -> Result<(), String> {
            if self.failed {
                return Err("simulated device failure".into());
            }
            self.pulses.push((force, duration_ms));
            Ok(())
        }

        fn stop(&mut self) {
            self.stops += 1;
        }
    }

    #[test]
    fn finite_bounded_pulses_and_no_restart_after_stale() {
        let mut watchdog = Watchdog::default();
        let mut device = Fake::default();
        let now = Instant::now();
        watchdog.sample(now, now, 1.0, true, &mut device).unwrap();
        assert!(device.pulses.is_empty());
        watchdog.arm(now);
        watchdog.sample(now, now, -1.0, true, &mut device).unwrap();
        assert_eq!(device.pulses, [(-MAX_FORCE, PULSE_MS)]);
        assert!(Duration::from_millis(u64::from(device.pulses[0].1)) < TIMEOUT);
        let later = now + TIMEOUT;
        assert!(
            watchdog
                .sample(later, later, 1.0, true, &mut device)
                .is_err()
        );
        assert_eq!(device.stops, 1);
        assert!(!watchdog.armed());
        watchdog
            .sample(later, later, 1.0, true, &mut device)
            .unwrap();
        assert_eq!(device.pulses.len(), 1);
    }

    #[test]
    fn stale_timestamp_invalid_and_backend_failure_all_stop() {
        for (advance, force, valid, failure) in [
            (101, 0.2, true, false),
            (1, f32::NAN, true, false),
            (1, 0.2, false, false),
            (1, 0.2, true, true),
        ] {
            let mut watchdog = Watchdog::default();
            let now = Instant::now();
            let mut device = Fake {
                failed: failure,
                ..Default::default()
            };
            watchdog.arm(now);
            assert!(
                watchdog
                    .sample(
                        now + Duration::from_millis(advance),
                        now,
                        force,
                        valid,
                        &mut device
                    )
                    .is_err()
            );
            assert!(!watchdog.armed());
            assert_eq!(device.stops, 1);
        }
    }

    #[test]
    fn zero_stops_immediately_between_refreshes() {
        let now = Instant::now();
        let mut watchdog = Watchdog::default();
        let mut device = Fake::default();
        watchdog.arm(now);
        watchdog.sample(now, now, 0.18, true, &mut device).unwrap();
        watchdog.sample(now, now, 0.0, true, &mut device).unwrap();
        assert_eq!(device.stops, 1);
        assert!(watchdog.armed());
    }
}
