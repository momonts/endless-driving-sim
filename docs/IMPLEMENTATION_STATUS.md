# Implementation status

Base revision `84b9d6285c1eb61650ac5119f8a058cfea4bb6c8`. The current workspace contains the playable implementation and a cross-exported Windows x64 validation candidate. Cloud tests run on Linux x86-64 with Godot 4.7.2, Rust 1.94.0 and SDL3 3.4.22. The Windows PC, reference GPU and physical wheel are external acceptance requirements.

| Milestone | Implementation | Verification |
|---|---|---|
| M00 Bootstrap | Pinned project, Linux and Windows native scripts, Godot entry scene | PASS. Fresh project import and native method call from the loaded scene. |
| M01 Feasibility | SDL3 capability probe, directional watchdog, two-renderer fixture, Windows export | PASS for simulated watchdog, SDL3 scan without a connected device, both software renderers and x64 package inspection. Real hardware BLOCKED. |
| M02 Driving sandbox | 1,250 kg FWD hatchback, four suspension contacts, combined-slip tires, driveline and automatic/manual shifting | PASS for the fixed-step math and real rigid-body driving, braking, reverse, clutch and curb tests. |
| M03 FFB integration | SDL3 constant effect, calibration, persistent mappings, aligning torque and bounded owner diagnostic | PASS for simulated inputs, torque, clipping and stop paths. Physical sign, driver timing and reference wheel compatibility BLOCKED. |
| M04 Roads | Canonical roads, markings, surface grip and lane connectors | PASS for signed seams and real-body crossing and turning on the generated network. |
| M05 Regions | Connected city, suburban, country and highway corridors, deterministic grade and parcels | PASS for five seeded topology cases, seam height and sampled placement clearance. Wider visual route checks pending. |
| M06 Streaming | Bounded worker, tile collision, prefetch, cache, floating origin and occupancy-aware recovery | PASS for 14 forced signed rebases, deterministic revisit, cancellation and 2.14 km continuous rigid-body travel. |
| M07 Traffic | Localized native routing, following, reservations, signals, passing, merge connectors and controlled collision proxies | PASS for fixed-step clearance and gap tests, 120 s native density run, and moving collision proxy stopping on a player. Wider congestion and high-speed impact checks pending. |
| M08 Environment | Day/night, weather transitions, wet grip and materials, rain, headlights and wipers | PASS for daytime advance, pause and wet/dry braking. Reference night visibility pending. |
| M09 Experience | Original low-poly car and place assets, steering and dashboard, lamps, two cameras, three live mirrors and five generated sound loops | PASS for cockpit state, per-mirror options, audio resources and daytime and rainy-night captures. Physical audio and target renderer review pending. |
| M10 Session and UI | Quick/New Drive, pause/resume, safe recovery, end/restart, display settings and input bindings | PASS for three session cycles, invalid input and preferences without world data. |
| M11 Integration | Release performance runner, original asset license inventory, Windows packaging and repeatable checks | PASS for 13 Cloud release scenario runs and 12 simulated minutes of offscreen endurance. PASS for native Windows CI export and packaged headless launch. Target graphical play and benchmarks remain pending. |
| M12 Closure | Source, test matrix, candidate build, manual hardware procedure and reproducible commands | Acceptance audit delivered. Final MVP release gates remain open. |

## Current checks and decisions

- `./scripts/test.sh` validates the native model plus the executable Godot fixtures. `cargo clippy --locked --all-targets -- -D warnings` passes in `native/`.
- The full suite passed with 17 Rust tests and 12 Godot fixtures. A clean project import passed after registering the GDExtension at engine startup to avoid a Godot 4.7.2 cold-scan abort.
- The 15 m/s braking fixture measured **13.13 m dry** and **15.08 m wet**. The road test reached (107.01 m, 65.62 m) through a generated right turn. See [vehicle results](testing/vehicle.md) and [world results](testing/world.md).
- The Windows x64 export is reproducible with `./scripts/export-windows-cross.sh`. A ZIP of the exported EXE, PCK, SDL3 DLL and native DLL is under `dist/`. ZIP integrity, package checksums, x64 PE headers and the native entry point passed inspection. The ZIP used for the original Cloud verification had SHA-256 `a7af62d9f475b93b6fe153d8593da04435498377b8fa70da2ccc5ca1e30addc6`. GitHub Actions verified the native MSVC build, the Windows test suite and a headless driving session from the exported EXE before uploading the ZIP. [Windows x64 build](https://github.com/momonts/endless-driving-sim/actions/runs/46831378228)
- The most important engineering choices are in [decisions](decisions/003-streaming-and-rendering.md). The rendering target remains 1080p at 60 FPS with a 45 FPS 1% low on the reference system. See [performance evidence](testing/performance.md).
- Trace requirement acceptance through [A01–A17](testing/acceptance.md). Scope still needing wider evidence includes render-rate handling, dense congestion and merges, high-speed collision response, audio listening and visual night visibility.
- There is no real wheel or target Windows system attached. Use the low-force [reference procedure](testing/wheel.md) only with explicit consent. The reference wheel, graphical play on the target PC and two-hour target endurance remain blocked.

## Wheel input follow-up

- Windows SDL favors DirectInput over the GameInput joystick paths, sends bounded steering-axis effects, and reports per-device haptic availability. A mapped wheel requires explicit enable. Pausing suspends output and a disconnect or fault requires re-enabling it.
- The bindings panel starts racing hardware unassigned and captures each axis, button or hat individually. Previously saved manual assignments can be cleared individually or together. Automatic gamepad defaults apply only to separately identified standard gamepads.
- Automated fixtures cover manual capture, input isolation, fresh-sample rearming and disconnect or backend error handling. Steering force and driver timing on the MOZA R3 still require physical validation.

## Resume

Activate the Cloud toolchain with `source /workspace/.endless-driving-tools/activate.sh`, then run `./scripts/test.sh` from the checkout. Read the acceptance evidence and the current package manifest before making changes. Continue M11/M12 with the missing target validation and its resulting fixes. In Cloud, expand congestion and driving coverage and profile any remaining script or renderer bottlenecks. Keep tested conditions and external gates explicit.
