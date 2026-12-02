# Feasibility evidence

## Native build and packaging

- PASS on Linux x64 with Godot 4.7.2 stable, Rust 1.94.0 and godot-rust 0.5.6. `./scripts/test.sh` imported the project and called the native protocol in the 3D scene.
- PASS for three simulated watchdog tests covering default disabled, finite pulse, signed clamping, invalid/stale input, a backend error, immediate zero and explicit re-arm.
- PASS for real SDL3 3.4.22 initialization and an empty joystick scan. There was no physical device connected and no effect was played. Command `godot --headless --path game --script res://benchmarks/device_probe.gd`.
- PASS for a Windows x64 export spike on Linux. The locked Rust project was built for `x86_64-pc-windows-gnu` using Debian's MinGW compiler extracted from signed packages. The checksum-verified Godot templates and SDL3 DLL were used. `godot --headless --path game --export-release 'Windows x64' dist/m01/EndlessDriving.exe` emitted EXE, PCK, SDL3.dll and endless_driving.dll. PE inspection found x86-64 and exported `gdext_rust_init`. Windows launch, MSVC build-script execution and physical device compatibility are BLOCKED in Cloud.

## Representative city render fixture

Cloud Linux x86-64, 5 logical CPUs available to the task, 33 GiB, Xvfb 1920×1080, Mesa 25.0.7 llvmpipe with LLVM 19.1.7 and four raster threads. The fixture uses 121 block batches, 36 moving proxy cars and seed 190522. Runtime run using the Godot 4.7.2 editor executable. VSync disabled where supported. Two-second warm-up and five-second samples. Firmware and target GPU metrics are pending.

```sh
godot --path game --audio-driver Dummy --resolution 1920x1080 --rendering-method gl_compatibility --script res://benchmarks/render_fixture.gd -- --seconds=5 --warmup=2
```

| Compatibility run | Average FPS | Median ms | P95 ms | P99 ms | 1% low FPS |
|---|---:|---:|---:|---:|---:|
| 1 | 18.30 | 53.47 | 69.98 | 86.09 | 11.62 |
| 2 | 15.64 | 56.74 | 112.76 | 208.65 | 4.79 |

The 1% low is 1000 divided by the mean duration of the slowest ceil(1%) sampled frames. CPU rasterizer evidence does not establish Windows iGPU performance. Mobile initially hung at Vulkan startup on the virtual display. See the current implementation status for any later runs.

Mobile completed a follow-up using a writable XDG runtime directory and the Mesa Vulkan software ICD. Average 8.19 FPS, median 120.32 ms, P95 149.72 ms, P99 158.80 ms, 1% low 6.30 FPS, 42 sampled frames. This run used the same resolution, fixture and durations as Compatibility.
