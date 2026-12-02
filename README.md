# Endless Driving Simulator

An offline low-poly free-driving game with seeded roads, a native four-wheel vehicle, traffic, weather, and cockpit and chase cameras. The Windows build is a validation candidate. See the [implementation status](docs/IMPLEMENTATION_STATUS.md) for measured results and remaining acceptance checks.

## Play

Sign in to GitHub, open the latest successful Windows x64 build, and select the ZIP under **Artifacts**. The workflow runs on pushes to `master` and can also be started from the Actions tab. [Windows x64 builds](https://github.com/momonts/endless-driving-sim/actions/workflows/windows-build.yml)

Extract the Windows package and open `EndlessDriving.exe`. Keep the PCK and both DLLs beside it. **Quick Drive** starts a random world. **New Drive** selects a starting area, weather, time, traffic, assists, transmission, and optional seed. **Settings** controls display, sound, vegetation, and each mirror. Game and device preferences use Godot's `user://` location. Every drive creates a new session.

| Control | Default |
|---|---|
| Steer, accelerate, brake | A/D, W/S, or arrow keys |
| Drive, reverse, neutral | F, R, N |
| Shift down/up, clutch, handbrake | Q/E, Shift, Space |
| Cockpit/chase, recover, pause | C, Backspace, Esc |
| Lights, indicators, hazards | L, comma/period, H |
| Ignition, horn, wipers | I, J, K |
| Wheel setup, force off, diagnostics | F2, F8, F3 |

A standard controller uses the left stick and triggers, shoulders for shifting, and Start to pause. The Controls menu supports rebinding keyboard keys and controller buttons. For pedals, steering, shifters or hats, open **Wheel and pedals**. Force output starts off and requires calibration, an explicit device verification and an arm action for the drive. Use the [wheel validation procedure](docs/testing/wheel.md) for physical tests.

## Development

Use Godot **4.7.2 stable** with matching export templates, Rust **1.94.0** via rustup, and SDL **3.4.22** for optional joystick/haptic access. The crate pins godot-rust **0.5.6** targeting Godot 4.7. The game uses GodotPhysics3D at 120 Hz and defaults to Compatibility. On the prepared Cloud machine, run `source /workspace/.endless-driving-tools/activate.sh` first.

Linux x64, with a C linker and standard shell tools:

```sh
./scripts/test.sh
godot --path game
(cd native && cargo clippy --locked --all-targets -- -D warnings)
```

Windows x64, with MSVC x64 C++ build tools and Godot's console executable on PATH:

```powershell
./scripts/install-sdl.ps1
./scripts/test.ps1
godot --path game
./scripts/export.ps1
```

To cross-export on Linux, install the Godot Windows templates, the Rust `x86_64-pc-windows-gnu` target and an x86-64 MinGW linker. Run `./scripts/export-windows-cross.sh`. The Linux QA export is for internal validation. Benchmarks and headless endurance commands are documented in [performance evidence](docs/testing/performance.md).

See the [design](DEVELOPMENT_DESIGN.md), [acceptance matrix](docs/testing/acceptance.md), and [asset provenance](docs/asset-licenses.md).
