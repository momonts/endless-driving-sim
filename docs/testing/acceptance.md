# Acceptance matrix

These are the measured Cloud and GitHub Actions results and remaining release checks. Run `./scripts/test.sh` with Godot 4.7.2 and Rust 1.94.0. See the other testing files for details and conditions.

| Test | Automated evidence | Remaining acceptance |
|---|---|---|
| A01 Session and preferences | PASS. Three launch/pause/resume/end cycles, invalid seed, version fallback and round trip with no persisted seed. | Manual UI and input check on Windows. |
| A02 Native driving | PASS. 120 Hz rigid-body acceleration, steering, braking, reverse, air and two-wheel curb tests. | Wider handling envelope on the reference PC. |
| A03 Grip and tuning | PASS for flat-strip 15 m/s braking, 13.13 m dry and 15.08 m wet. | The scripted turning circle was 9.51 m at 30/60/120 render Hz. Wider curb and bump testing remains. |
| A04 Cockpit controls | PASS for manual clutch/shift, dashboard values, steering/wiper animation, and mirror state tests. | Manual audit of all vehicle and gamepad bindings and sound mix. |
| A05 Collision and recovery | PASS. Rigid body stayed behind a solid barrier, recovery skipped a blocked candidate, and the moving traffic proxy stopped 3.90 m from the parked player. | High-speed scripted traffic impact and manual recovery checks on Windows. |
| A06 Input and discovery | PASS in simulated independent/duplicate devices, calibration, H-pattern and fallback. Real SDL3 initialized and enumerated zero devices in Cloud. | Multi-device, firmware, and real hotplug checks. |
| A07 Force safety and torque | PASS in native simulated sign, cap, damping, fade, stale, invalid data, zero and backend failure tests. | Device timing and focus/exit stop confirmation on Windows. |
| A08 Real wheel | BLOCKED. The project provides an opt-in limited pulse diagnostic. | Follow [wheel validation](wheel.md) with owner consent and a connected reference wheel. |
| A09 Static world | PASS for deterministic regeneration, signed seam coordinates, tangent/width/lane matches and physical seam travel. | Wider reproducible navigation and visual seams on target. |
| A10 Regional network | PASS for connected four-environment seed corpus and sampled road/parcel separation. | Manual assessment of regional variation and transitions. |
| A11 Streaming | PASS for 14 forced rebases, 2.14 km continuous rigid-body travel, bounded streams, collision coverage and revisit equality. | High-speed continuous trial with traffic on target. |
| A12 Traffic | PASS for signal clearance, box obstruction, lane gap, connectors, density, and proxy stop. | Broader multi-agent congestion and long-run deadlock studies. |
| A13 Time and wetness | PASS for daylight advance, pause freeze, rain wetness, drying and material grip effect. | Visually check headlights and rain visibility on Windows. |
| A14 Visuals and audio | PASS for dashboard and wipers, mirror orientation and layer masking, controls for each feed, five original WAV streams and rendered day and rainy-night captures. | Listen on a real audio output and verify hardware renderer options. |
| A15 Windows package | PASS for offline archive content, x64 PE and entry symbol inspection, and headless driving from the exported EXE on a Windows runner. [Windows x64 build](https://github.com/momonts/endless-driving-sim/actions/runs/46831378228) | Graphical launch, input, settings and exit on the reference PC remain pending. |
| A16 Performance | See [performance evidence](performance.md) for release scenario results and limits. | BLOCKED for target iGPU 1080p, 1% lows, and repeat Mobile comparison. |
| A17 Endurance | PASS for 12 simulated minutes of offscreen highway driving with 22 rebases and zero unsafe samples. | BLOCKED for two actual hours on the reference Windows machine. |
