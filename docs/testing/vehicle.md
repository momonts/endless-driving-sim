# Vehicle evidence

A02/A04 baseline PASS on GodotPhysics3D at 120 Hz in Cloud Linux. `./scripts/test.sh` runs the native force and driveline tests plus the headless Godot sandbox using `--fixed-fps 120`.

The 1,250 kg hatchback remained upright after settling, held altitude within 0.47–0.65 m with all four contacts, and remained below 0.14 m/s with brakes engaged. At 85% accelerator for 1190 fixed ticks it reached 15.22 m/s in second gear. Full service brake reduced signed speed to within 0.25 m/s of zero. Reverse reached −2.20 m/s. A right steering input moved the chassis to the right, manually selecting second with the clutch fully depressed left the vehicle stopped while the engine revved, and the two-wheel curb case settled at 0.621 m height. Numerical checks cover combined-slip bounds, airborne spin, Ackermann symmetry and reverse lockout. Advanced handling, wet braking, sustained curb impact and render-rate invariance remain acceptance work.

The dry turning fixture held a 3.5 m/s target pace at full steering lock. Its measured chassis path diameter was 9.51 m. The same scripted tests at fixed render rates of 30, 60 and 120 Hz gave the same displayed diameter, acceleration speed and braking/reverse pass conditions while keeping physics at 120 Hz. These are scripted input comparisons on Cloud Linux.
