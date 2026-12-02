# Performance evidence

The initial two-renderer city fixture is in [feasibility evidence](feasibility.md). The completed scenario records are in [Cloud release measurements](cloud-release-benchmarks.json).

Reproduce the internal Linux QA release using the matching Godot Linux export template:

```sh
./scripts/build.sh debug
godot --headless --path game --editor --import
./scripts/build.sh release
mkdir -p dist/qa
godot --headless --path game --export-release "Linux QA" "$PWD/dist/qa/EndlessDriving.x86_64"
./scripts/benchmark.sh
```

The runner uses real rendering, a fixed seed of 917, the default graphics preset, no engine audio device, and a 1920×1080 render target. Mirrors use 10 Hz in the on run. The run length and window resolution index are configurable via `BENCHMARK_SECONDS`, `BENCHMARK_WARMUP` and `BENCHMARK_RESOLUTION`. Each log reports frame count, nearest-rank median/P95/P99, FPS, reciprocal mean of the worst ceil(1%) frame times, draw calls, tile count, peak queue size, peak displayed traffic, CPU physics processing time, and sampled Linux RSS. Console JSON reports the actual backend, adapter, resolution and simulation time.

The target Windows PC, Intel integrated graphics, memory bandwidth and driver are unavailable in Cloud. The release FPS and 1% low gates require a dedicated clean-target run.

## Cloud release samples

Godot 4.7.2 Linux x86-64 release export, Compatibility/OpenGL on Xvfb, Mesa 25.0.7 llvmpipe with four raster threads and five logical CPUs available. Seed 917, default vegetation, shadows disabled, VSync disabled by request, three seconds of warm-up and approximately four measured seconds in each run. The city scenarios hold a fixed chase view and animate traffic. The highway scenario drives the native car. The two rainy-night mirror cases use the same cockpit and weather. CPU physics values include the processing done during a sampled frame. Lower frame rates run fewer physics ticks per wall second once the per-frame catch-up cap is reached.

| Scenario | Resolution | Traffic peak | Avg FPS | Median ms | P95 ms | P99 ms | 1% low FPS | Peak RSS MiB |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| empty | (1920, 1080) | 0 | 17.36 | 53.95 | 78.75 | 155.02 | 6.45 | 321.4 |
| city | (1920, 1080) | 0 | 11.33 | 82.29 | 129.45 | 151.46 | 6.60 | 348.9 |
| city-30 | (1920, 1080) | 30 | 11.98 | 79.33 | 110.63 | 163.28 | 6.12 | 343.2 |
| city-50 | (1920, 1080) | 50 | 12.12 | 79.42 | 121.11 | 126.59 | 7.90 | 358.7 |
| highway | (1920, 1080) | 34 | 15.25 | 64.11 | 92.28 | 111.86 | 8.94 | 335.4 |
| rain | (1920, 1080) | 8 | 14.98 | 66.09 | 78.00 | 121.19 | 8.25 | 360.7 |
| night | (1920, 1080) | 30 | 7.93 | 116.28 | 192.64 | 193.57 | 5.17 | 404.8 |
| mirrors-off | (1920, 1080) | 30 | 8.33 | 112.22 | 216.61 | 230.47 | 4.34 | 405.9 |
| mirrors-on | (1920, 1080) | 30 | 7.96 | 122.12 | 162.07 | 197.04 | 5.08 | 383.2 |
| city-50 (repeat) | (1920, 1080) | 50 | 11.79 | 81.42 | 104.47 | 164.07 | 6.10 | 362.9 |
| mirrors-on (repeat) | (1920, 1080) | 30 | 6.80 | 141.57 | 177.05 | 178.92 | 5.59 | 369.5 |
| city-50 | (1280, 720) | 50 | 17.50 | 52.72 | 79.52 | 141.24 | 7.08 | 348.1 |
| mirrors-on | (1280, 720) | 30 | 11.78 | 80.86 | 117.87 | 144.98 | 6.90 | 341.1 |

Replacing the dynamic radiance map with an analytic sky pass eliminated a reproduced Compatibility texture leak at exit. The final settings also use shared chunk scenery batches, a reusable road stencil, distance-culling of traffic tires and throttled mirror updates. The 1080p rainy-night pair reached 265 and 501 peak draw calls with mirrors off and on respectively. These short software-renderer samples characterize the Cloud build. The reference GPU renderer choice and release thresholds require target hardware.

This baseline preceded the final road signs, independent reverse lamps and cockpit readability adjustment. Final source was retested headless and visually smoke-tested in the exported game.

## Headless endurance

```sh
godot --headless --path game --fixed-fps 120 --script res://benchmarks/endurance.gd -- --automated --seconds=720
```

The route drives the real rigid body north on a seeded highway without contact with other traffic. Weather cycles automatically and the session's day length is six minutes. The command logs memory, active tiles, queue, cache, wetness, speed and origin shifts every simulated minute. This isolates vehicle and streaming stability. A two-hour clean reference-PC drive with traffic and the real renderer remains the release requirement.

PASS on Cloud for 12 simulated minutes in 40.3 wall seconds. The run completed 22 rebases with 0 unsafe samples and 0 urgent tile builds. Active tiles were 31 at the final sample and the retained cache stayed at or below 40. Sampled memory was 87.18 MiB at minute one and peaked at 87.23 MiB. The full trace is in [headless endurance](cloud-headless-endurance.json).
