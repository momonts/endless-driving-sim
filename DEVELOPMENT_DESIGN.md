# Endless Driving Simulator — Development Design and Codex Handoff

Version 1.0 | 2026-12-02 | Implementation baseline | Working title: Endless Driving Simulator

## 0. Instructions to the implementing agent

You are the primary implementation engineer. Build the complete game described here, not a tutorial, design-only repository, or collection of disconnected demos. The owner will run builds, review behavior and supply real hardware test results when needed. Proceed independently through the ordered milestones, implementing and verifying working vertical slices. Do not ask the owner to write code or perform routine engineering tasks. Do not wait for approval between milestones unless a material product decision, destructive operation, permission restriction or physical hardware test genuinely requires it. Continue independent work when a hardware test is blocked. Never claim tests or performance measurements were performed when they were not.

Inspect the existing repository, instructions, Git state and available tooling before modifying it. Preserve unrelated work and existing changes. If starting from an empty repository, initialize the project and establish reproducible build/test/export commands. Respect repository-specific instructions. Do not push, publish, overwrite user files, install system software without permission, or commit secrets. Use focused commits if committing is authorized; do not rewrite history. Avoid unnecessary abstractions, empty modules, duplicate logic, speculative features and unlicensed assets. Use readable names, small focused files and explicit control flow.

This document is the source of product requirements. Requirements marked MUST are MVP scope; SHOULD are preferred approaches or tunable defaults; LATER is excluded from MVP. Technical defaults are not proof of feasibility. Record deviations and rationale in `docs/decisions/`. If a chosen API is unavailable, implement a justified alternative that preserves the requirement. Do not replace directional force feedback with gamepad rumble and call it done. Do not declare MVP complete while required features are stubs or unvalidated mandatory acceptance gates remain open.

At every milestone: implement, run available checks, fix regressions, update `docs/IMPLEMENTATION_STATUS.md`, and proceed to the next feasible milestone. The status file must distinguish implemented, verified by automation, verified manually, blocked, and not started; include command results, actual benchmark conditions, open bugs, and the next work. Where execution is interrupted by session/context limits, leave an actionable checkpoint. No promise of background work is implied.

## 1. Product requirements

### 1.1 Vision

A lightweight offline single-player 3D free-driving simulator inspired by the relaxed experience of Slow Roads, with realistic-enough everyday car handling, traffic, and an effectively endless world. Players drive for the enjoyment of driving, not to race, earn money, complete missions or unlock content. The graphical style is intentionally stylized low-poly, not photorealism. Use original designs and assets; do not copy Slow Roads' code, models, UI or branding.

### 1.2 Fixed product decisions

| ID | Requirement |
|---|---|
| P01 | Pure free driving; no required goals, timers, career, economy or competitive systems. |
| P02 | Effectively endless procedurally generated world with connected city, suburban, countryside and highway environments. No loading screens during normal traversal. |
| P03 | Semi-realistic passenger-car physics, including steering, suspension, tire grip, engine, transmission and brakes. |
| P04 | Believable AI traffic with road rules, intersections, congestion, lane changes and merging. |
| P05 | Stylized low-poly 3D, designed for integrated graphics. |
| P06 | Functional dashboard, controls, rearview and side mirrors; cockpit and chase cameras. |
| P07 | Dynamic day/night cycle and weather, including rain and wet-road grip. |
| P08 | Collisions with physical response but no permanent damage, repair or penalties. Recovery action for stuck/overturned vehicles. |
| P09 | Automatic and manual transmission, with configurable clutch and shift controls. |
| P10 | Session-only world state. No save/resume, campaign or persistent world changes. Local application preferences may persist. |
| P11 | Manufacturer-independent wheel input and true directional force feedback through standard APIs; keyboard/controller fallback. |
| P12 | Windows x64 first; maintain portability for a later Linux release. Godot 4, GDScript and Rust. |
| P13 | One generic fictional region/style and one fictional car in MVP; regional styles and vehicles later. |

### 1.3 Player flow

Launch into a simple main menu. Quick Drive immediately creates a random seed and starts with sane defaults. New Drive lets the player choose an optional numeric seed, starting environment, starting time, weather mode, traffic density, transmission and assists. Invalid input is handled gracefully. Display session seed in pause/debug UI for reproducible reports; do not save it automatically. Pause freezes simulation time and stops FFB. Resume requires fresh valid input/force state. Reset/recover places car safely on a nearby valid road with zero velocity, neutralized controls as appropriate, no overlap with traffic, and no torque spike. End Drive frees session resources and returns to menu. Quitting exits cleanly. No accounts, network calls, telemetry or server required for play.

Settings persist resolution/window mode, render scale, graphics, sound, input profiles and calibration, wheel rotation, FFB preferences, assists and control bindings. Use a versioned local settings format, safe defaults on corruption, and atomic replacement where supported. Never persist player position, traffic, weather/time or generated world as saved games.

## 2. Reference platform and measurable targets

Owner reference: Intel Core i7-14650HX, 32 GB dual-channel RAM, Intel integrated graphics (shared memory), MOZA R3 wheel/pedals. MOZA is the test device, not a dependency. Windows x64 release is required; development may happen on Linux, so document cross-build or native Windows build workflows separately. Do not infer target-machine results from the agent environment.

| Metric | Initial engineering target (not measured) |
|---|---|
| Rendering | 1920x1080 display, low preset, 60 FPS target; 1% low >=45 FPS |
| Fallback | 1280x720 or lower internal render scale, 60 FPS target |
| Frame budget | 16.67 ms at 60 FPS; measure CPU and GPU separately where possible |
| Player physics | 120 Hz candidate, 60 Hz alternative if stability and FFB tests justify it |
| Active AI traffic | 30–50 representative city agents; scalable density |
| Memory | <=8 GiB process working-memory target; record GPU/shared usage separately where available |
| Endurance | 2 hours of continuous exploration; no crash, persistent leaks or broken roads |

Benchmark release builds, not only editor/debug runs. Fix resolution, preset, seed, camera, mirror mode, traffic count and weather; record hardware, driver, engine/build revision, warm-up, duration and frame-time statistics (median/p95/p99, average FPS and explicitly defined 1% low). Measure CPU/GPU/memory and streaming queue sizes when tools permit. Repeat runs. Test each representative scenario, including rainy night with mirrors; do not hide the worst case. A documented 720p fallback does not count as passing the 1080p target. If targets are infeasible, report actual results and optimization tradeoffs rather than falsifying or silently relaxing them.

## 3. Technical architecture

### 3.1 Stack and dependency policy

Use a stable Godot 4 release, Compatibility renderer first, and benchmark Mobile on the reference system before selecting the release renderer. GDScript handles scenes, lifecycle, UI, cameras, audio and visuals. Rust via godot-rust/GDExtension implements native device integration, vehicle mathematical models, deterministic world planning, lane graphs and traffic computations. Godot owns the physics world and rigid-body integration. Do not integrate the same chassis twice or duplicate math across languages. Choose a supported physics backend and document it. Pin compatible Godot, export templates, Rust toolchain, gdext and SDL3 versions; commit the application Cargo.lock and document dependency licenses. Verify API versions against official docs, not guessed names. Windows export must include native binaries and dependencies and run without an editor or Rust toolchain installed.

Use SDL3 joystick/haptic APIs as the first wheel backend. If a capability or driver issue is demonstrated, provide a standard Windows DirectInput or GameInput backend where justified. Keep Linux evdev or SDL support as a future platform extension. Select maintained Rust bindings or a minimal audited FFI adapter. Do not require a manufacturer SDK for baseline functionality. No general-purpose engine rewrite, ECS framework, database, microservice or networking stack.

### 3.2 Ownership and boundaries

| Module | Owns | Exposes / consumes |
|---|---|---|
| Session | Lifecycle, seed, pause, clock, cancellation token | Coordinates systems; no device-specific code |
| Input/hardware | Devices, bindings, calibration, capabilities, haptic handles | Normalized DriverInput; accepts FfbCommand |
| Vehicle | Vehicle config, wheel/drivetrain state, force calculations | Contact samples in, forces/torque/telemetry out |
| World | Global/local transform, active chunk lifecycle, cache and generation jobs | Chunk data requests, activation events |
| Generation | Pure seeded region, terrain, road and parcel planning | Immutable generation data; no scene mutations |
| Road | Canonical topology, road geometry data, lanes, surface IDs | Queries for world, traffic, vehicle and recovery |
| Traffic | Agent states, routes, intersection reservations and spawn policies | Pose snapshots, local collision integration |
| Environment | Sim time, weather transitions, road wetness | Lighting parameters, surface friction, visibility |
| Presentation | Scene nodes, meshes, dashboard, mirrors, cameras, audio | Consumes snapshots; not authoritative physics |
| Settings | Versioned local user preferences | Validated configs and device profiles |
| Diagnostics | Logs, metrics, benchmark controls | Export local diagnostic data, no network |

Use one composition root/session coordinator. Prefer explicit function calls and simple data structures over a global event bus or universal service locator. Keep GDExtension calls coarse-grained enough to avoid thousands of per-agent cross-language calls. Keep pure math/generation testable without Godot. Data model fields below are conceptual contracts, not compulsory class names or a request to create all files upfront.

### 3.3 Data contracts and conventions

Use SI units internally (meters, kilograms, seconds, radians, Newtons, Newton-meters); convert speed to km/h and angles to degrees only for presentation/calibration. Godot Y up, vehicle forward convention documented (normally -Z). Document signs for steering, wheel angular velocity, lateral tire force and FFB; use explicit conversions at the engine boundary.

- `DriverInput`: timestamp, steering [-1,1], throttle/brake/clutch [0,1], handbrake, requested gear/shift events, lights and other actions. Define clutch convention explicitly. Clamp and validate finite values.
- `VehicleConfig`: mass, inertia/COM, wheelbase, track widths, wheel radius/inertia, suspension travel/rate/damping, engine torque curve, gears/final drive, differential, steering ratio/limits, tire parameters, brake limits.
- `WheelContact`: valid contact, point, normal, suspension length, local velocities, surface ID/friction. `VehicleTelemetry`: speed, RPM, gear, wheel slip/load, steering and torque.
- `FfbCommand`: signed normalized force, monotonic timestamp, validity and enable state; physical torque remains separately available for telemetry.
- `WorldKey`: session seed, generator version, style ID, integer region/chunk coordinates. `GlobalPosition`: signed 64-bit chunk coordinates plus bounded high-precision offset. Use checked arithmetic and floor division for negative positions.
- `RoadSegment`: stable ID, canonical centerline, elevation profile, lane count/width, direction, class, speed limit, surface, endpoint junction IDs. `Lane`: stable ID, path/arc length, predecessor/successor IDs, permitted maneuvers, speed limit. `Junction`: connections, conflict zones, priority/signal state references.
- `ChunkData`: key, bounds, terrain/road geometry descriptors, static collision descriptors, parcels/props, lane references; deterministic and immutable after generation. Avoid duplicate ownership at boundaries.
- `TrafficAgent`: stable session ID, lane/path progress, speed, acceleration, dimensions, route, desired speed, behavior state, collision mode. `EnvironmentState`: time, sun direction, rain intensity, cloudiness, wetness, ambient visibility.

## 4. Vehicle, controls and force feedback

### 4.1 Player vehicle (V01–V05)

V01: One original compact FWD hatchback, about 1,250 kg, 2.6 m wheelbase, 120 hp gasoline engine, 5 forward gears + neutral/reverse, reference 900-degree steering wheel range. These are adjustable fictional tuning defaults, not measurements of a real car. Use realistic dimensions and configure parameters as data, not scattered constants.

V02: One rigid-body chassis with four raycast/shape-cast wheel contacts, spring-damper suspension, wheel angular dynamics, engine torque curve, clutch coupling, gear ratios/final drive, simplified differential, braking, rolling resistance, aerodynamic drag, Ackermann steering and limited tire combined-slip forces. Apply forces at contacts; let rigid-body dynamics produce weight transfer rather than double-counting it. Handle zero/low-speed slip robustly (no division by zero, sign flips or NaNs), airborne wheels, reverse, parking and curb contact. Use a simple saturating slip model with friction-circle/ellipse constraints before more complex tire formulas. Avoid unrealistic artificial yaw/velocity overrides in the final vehicle. A kinematic or built-in VehicleBody3D experiment may exist as a benchmark but is not the shipping player model.

V03: Automatic mode selects forward gears and reverse/neutral through explicit controls, with stable shift hysteresis. Manual mode supports sequential/paddles and configurable clutch; support discrete H-pattern binding when the peripheral exposes it. Provide configurable auto-clutch/anti-stall assist for devices lacking clutch pedals. Prevent accidental reverse engagement at speed. Provide handbrake, ignition, indicators, hazards, horn, headlights and wipers. Functional brake/reverse/indicator lights for player and relevant AI. Start with simple ABS/power-steering assist if needed for credible feel; do not require advanced traction control.

V04: Cockpit camera, chase camera, working speedometer, tachometer, gear display, steering animation, indicators, headlight state and three functional mirrors (disable individually or globally for performance). Bind controls to actual simulation state. Use low-poly original/procedurally built assets and readable dashboard. Mirror cameras must use correct orientation, culling and no recursive mirror rendering; render targets start at 128–256 pixels, 10–15 Hz; benchmark actual cost. Add engine RPM-dependent audio, road/tire sound, horn, weather and ambient sound. Use generated or appropriately licensed sound assets, not silent placeholders in final MVP.

V05: Static and vehicle collision response; no deformation, health, repairs or permanent damage. Nearby AI collision proxies must not teleport through the player. Recovery returns vehicle to valid collision-free road; if no safe location exists, choose a verified fallback. Avoid recovery while actively applying FFB.

### 4.2 Input and FFB (H01–H05)

H01: Discover arbitrary joystick axes, buttons, hats and device capabilities. Map physical devices to actions using calibration UI; no fixed MOZA-specific IDs or axes. Support separate wheel, pedals, shifter and handbrake. Store profiles with stable identifiers where available and allow manual selection for identical devices. Handle axis inversion, independent/combined pedals where exposed, dead zones, steering range, reconnect, multiple devices and keyboard/controller fallback. Avoid duplicate events from Godot and SDL for the same device. Smooth digital steering without affecting direct wheel response. Device absence never prevents launching or driving.

H02: Use a narrow backend interface for enumerate/open/read, haptic capability checks, set directional force, stop and close. SDL3 joystick/haptic support is the initial backend; hold joystick handles for the lifetime of associated haptic handles. Honor documented thread requirements for every SDL function. Capability detection must distinguish constant directional force from rumble. If only rumble is exposed, mark wheel FFB unsupported and continue input-only; never present rumble as steering torque. Use an injectable fake backend for automated tests, explicitly marked as simulated.

H03: Derive approximate steering-wheel torque from front tire lateral forces, mechanical/pneumatic trail, steering geometry/ratio and power-steering gain. Include damping, slip-dependent aligning torque, bounded road/suspension effects and optional soft lock. Do not implement simple spring centering as the only FFB. Compute signed force in normalized range using explicit gain/reference torque; check finite values, clamp, slew-limit and filter. Test sign conventions, saturation/clipping, grip-loss behavior, low-speed behavior and zero stale input. Tune through telemetry and owner feedback.

H04: Safety is mandatory. Default force output disabled until player explicitly enables calibrated hardware and starts a safe session. Conservative initial gain and configurable maximum; no automatic full-strength tests. Stop effects on pause, focus loss, disconnect, session end, shutdown, invalid/stale command or backend failure. Prefer finite-duration effects refreshed only while valid; verify actual device/driver semantics, including whether effect updates renew duration. Use a monotonic freshness watchdog (initial timeout 100 ms) and keep safety execution independent of a blocked rendering loop where backend threading permits. If safety cannot be demonstrated for a backend, disable its FFB rather than relying on unverified guarantees. Zero/stop/destroy effects and release handles in correct order; no stale force on reconnection. Provide immediate disable action and visible active/disabled/error status. Do not promise software can prevent every hardware/driver failure; physical power-off remains a last resort.

H05: Manual hardware validation requires owner consent and a physically connected wheel. Provide a separate opt-in low-force diagnostic with directions, output cap, timeout and stop control. Do not actuate hardware during unattended automated tests or CI. Maintain tested device/OS/driver matrix. A successful fake test or device enumeration is not a real directional FFB test. Target MOZA R3 first, invite other compatible devices for validation; no universal compatibility guarantee. If SDL3 fails, investigate standard backend alternatives with recorded evidence.

## 5. Endless procedural world (W01–W06)

W01: Generate deterministically from (seed, generator version, style, global coordinates). Use an explicit stable PRNG/hash algorithm, independent random streams for topology/assets/weather, and order-independent generation. Do not use process-random hashes or mutable global RNG sequence for chunks. Same static layout when revisited within a session, regardless of approach/load order. Dynamic traffic/weather need not be deterministic across real-time play. Seed and generator version are available for bug reproduction.

W02: Hierarchy: regional centers and connecting highways -> urban/suburban/rural density and terrain -> arterial/collector/local roads -> intersections and lane links -> parcels -> chunk geometry and props. Use a deterministic coarse lattice/region graph with guaranteed cross-region connectivity and canonical shared boundary anchors. Start with grid streets, then add modest curves, rural roads and simple highways. Regional transitions must be coherent rather than independently random chunks. Support flat or gentle hills initially; terrain and road profiles must agree, preserve continuous grade, and avoid impossible slopes or abrupt road edges. Limit complex bridges, tunnels and interchanges to post-MVP unless a simple safe solution suffices.

W03: Canonical road data drives visual road meshes/markings, colliders, lane graph, signs and traffic signals. Shared boundary ownership and IDs must be stable. Match position, tangent, elevation, width, lane count and direction at seams. Junction turning connectors must be valid and stay within road surfaces. No duplicate coplanar meshes, gaps, overlapping contradictory colliders or disconnected boundary lanes. Keep buildings/props out of road right-of-way and spawn clear of intersections. Test graph connectivity and geometry across positive and negative coordinates, multiple seeds and generation orders.

W04: Chunk streaming begins at 128 m chunks, radius 2 (25 near chunks, 0.4096 km²), configurable. Separate collision, traffic, visible, prefetch and retention radii. Highway prefetch accounts for speed, direction, braking distance and longer sightlines. Generate plain data off main thread when needed; instantiate/retire scene objects on supported threads under a per-frame budget. Use bounded queues/caches, deduplicate requests, prioritize imminent chunks, cancel obsolete jobs using session IDs, and discard stale results. Never remove road collision underneath/just ahead of player. If generation cannot keep up, fail safely with a controlled pause/recovery and diagnostic rather than allowing a fall through the world. No normal traversal loading screens. Clear queues/caches on session end. Use LRU or equivalent bounded retention; avoid retaining the entire visited road graph or world history.

W05: Floating origin: global logical position independent from local Godot coordinates. Rebase at a controlled physics boundary (candidate threshold ~512–1024 m; tune experimentally), shifting all loaded transforms, player, traffic, cameras, colliders and interpolated prior poses consistently. Preserve velocities/angular velocities, lane progress and deterministic global keys. Coordinate in-flight generation in global space; convert to local only on activation. Test repeated shifts, including negative positions and high-speed motion; no camera jump, physics impulse or lost lane state.

W06: Generic fictional right-hand-traffic style in MVP. Represent driving side, lane widths, road hierarchy, speed rules, intersection types, density, asset palettes and vegetation in a small style configuration. Future Japanese/European/American/Philippine-inspired styles reuse the generator; do not implement them now. One rule set per world initially. Highways link populated areas and countryside; no teleport transition.

## 6. Traffic simulation (T01–T04)

T01: AI agents use a simplified lane-progress/kinematic model, not full player tire/drivetrain physics. Maintain lane occupancy and local spatial index for obstacles including player. Follow lanes, desired speeds, safe gaps, acceleration and braking. Begin with simple car-following; consider IDM after baseline tests. Nearby motion interpolated between updates; conservative collision checks must account for relative speed and time step. Avoid O(N²) all-agent scans where lane occupancy/spatial query suffices.

T02: Directed lane graph routing using A* or bounded local routing. Vehicles have destinations/routes limited to available/prefetched graph; extend or safely reroute when needed, never assume entire infinite graph resident. Traffic lights use deterministic phases with safe clearance; intersections manage conflicting movements/yield priority and prevent blocked-box entry. Implement turns, safe lane changes, merging/gap acceptance and response to stationary player/obstacles. Detect stuck agents and resolve deadlocks without visibly teleporting or spawning into traffic. Rain/night adjusts desired speed and braking gaps.

T03: Spawn and retire outside obvious view and collision range, with safe occupancy, no pop-in within mirrors, environment-dependent density and configurable maximum. Dense urban, medium suburban, sparse rural, variable highway. Initial near/medium simulation radii 75/250 m; adapt based on speed, visibility and measured performance. Near agents get collision interaction; distant agents use cheaper logic or aggregate traffic. Rendering distance and AI detail independent. Preserve consistent agent position when promoting/demoting detail. Do not let kinematic collision proxies inject unbounded forces; implement controlled collision response near player with test coverage.

T04: Acceptance: representative city with 30–50 active agents, stops at red lights, queues behind player, turns without crossing opposing lanes incorrectly, merges/lane changes with safe gaps in controlled tests, clears intersections after obstruction removed. Traffic density zero works. Bounded memory and no persistent systemic deadlock during endurance tests. Record known limitations rather than claiming realistic human driving.

## 7. Environment, graphics and audio (E01–E04)

E01: Simulation clock with smooth dynamic day/night, configurable duration (default proposed 60 real minutes per in-game day). Use interpolated sun/ambient/sky colors, daylight/night visibility and headlights. Pause freezes clock. Regional lighting is stylistic; no astronomical fidelity required.

E02: Weather state machine with clear, overcast and rain; gradual transitions with independent wetness accumulation/drying. Use surface-dependent friction multipliers for player and conservative AI stopping behavior. No real-world weather service. Use inexpensive camera-local rain particles/visuals, wet road shader/color and functioning windshield wipers; avoid expensive real-time wet reflections. Fog, storms, snow later. Weather fixed/automatic options and repeatable benchmark mode.

E03: Rendering-first budget: simple low-poly meshes, shared materials, texture atlases, chunk-local batching/instancing (MultiMesh where appropriate), frustum/distance culling, simplified collisions, LOD and fog to hide far detail. Avoid giant all-world instance batches that defeat culling. One primary directional light; limited real lights near player, cheap emissive windows/streetlight proxies far away. Low preset no costly postprocessing, dynamic shadows optional/limited, low mirror resolution/refresh, vegetation sparse. Provide independently adjustable resolution, render scale (implementation supported by chosen renderer), draw distance, traffic, shadows, vegetation, rain, mirror quality and audio. Use compatible alternatives when Compatibility lacks an effect. High settings remain lightweight. Validate night headlights illuminate enough to drive safely in game.

E04: Original simple modular assets are acceptable and preferred over downloading large packs. Create meshes in Godot/procedurally or via Blender/scripted export as appropriate. Include recognizable urban buildings, houses, countryside vegetation/fields, roads/markings/signs, traffic cars and functional interior. Keep art consistent; avoid visible debug primitives as the only finished visual treatment. Include asset provenance/license inventory for all external assets; no trademark-dependent models, scraped audio or proprietary game assets. Audio controls separate master, engine, ambient/weather; no external music needed.

## 8. Execution, threading and failure handling

Start with the simplest correct implementation and profile before parallelizing traffic/math. Candidate rates: physics 120 Hz, FFB compute 120 Hz (hardware send cadence backend-dependent), rendering 60 FPS, near traffic logic/movement 30 Hz, traffic decisions 10 Hz, distant traffic 2 Hz, weather logic 2 Hz, mirrors 10–15 Hz. Interpolate visuals and weather; ensure collision safety at all rates. Fixed-step state changes must not depend on render delta. Limit physics catch-up and report missed deadlines; never allow runaway substeps.

Typical fixed step: sample controls/contact and environment -> calculate drivetrain/suspension/tire/brake forces -> apply to Godot body -> engine integrates -> collect resulting telemetry and derive/update FFB with documented timing -> scheduled traffic updates. Use engine callbacks correctly; do not manually advance Godot physics twice. Render reads consistent snapshots. Hardware output respects API thread affinity; no assumptions that every subsystem requires its own thread. Workers generate immutable plain data and never mutate live scene nodes; main thread commits results within budget. All queues bounded and cancellation explicit.

Validate configuration at load; reject non-finite state and invalid indices. Log actionable failures with subsystem/context but avoid per-frame log spam. Handle missing native DLL, unsupported hardware or generation failure visibly; keyboard fallback for unsupported wheel, not for a broken mandatory native simulation. No silent fallback to mock FFB or fake worlds in release. Debug tools include FPS/frame times, chunk/agent counts, seed/global position, vehicle RPM/gear/slip, haptic capability/command, weather and memory where available. Toggle debug overlay off in normal play.

## 9. Repository and build deliverables

Adapt to existing repository if present. Suggested eventual layout (create only when useful):

```text
AGENTS.md
README.md
DEVELOPMENT_DESIGN.md
game/
    project.godot
    export_presets.cfg
    scenes/
    scripts/
    assets/
    resources/
    native/             # packaged native runtime libraries / gdextension descriptor
native/
    Cargo.toml
    Cargo.lock
    src/
    tests/
benchmarks/
scripts/                # build, test, export, benchmark automation
docs/
    IMPLEMENTATION_STATUS.md
    decisions/
    testing/
    asset-licenses.md
```

Choose actual native artifact paths consistent with `.gdextension` configuration. Keep pure Rust tests independent of editor when practical (split a small core crate only if justified by build/testing needs). Include documented setup from a clean checkout, exact tool versions, build/test/run/export commands, troubleshooting, controls, supported devices and known limitations. Provide a Windows build script (PowerShell acceptable), Godot export config and native DLL packaging. If only Linux toolchain is available, document cross-compilation feasibility and actual blockers; do not claim Windows export is tested. CI/headless tests must not require physical devices, graphical desktop or private resources. Include `.gitignore` for generated caches and binaries; distribution archives need not be committed. For packaged release, test clean Windows environment without editor/toolchain where possible.

## 10. Implementation milestones and exit gates

Implement in order, with independent work allowed when a dependency is blocked. Every milestone leaves a runnable project or independently executable test/prototype, not only a design. Keep experimental code clearly separated; migrate successful experiments into the actual game. No learning lessons or owner coding assignments.

| Milestone | Implementation deliverable | Required gate |
|---|---|---|
| M00 — Bootstrap | Inspect repository; pin toolchain; Godot 3D project; Rust extension loading; build/test scripts; status docs; simple scene | Clean documented build, native method called from Godot; smoke run and tests where toolchain available |
| M01 — Feasibility | Representative rendering benchmark; native wheel capability diagnostic; safe FFB backend and fake tests; Windows export spike | Measure available renderer(s); enumerate device if connected; mock watchdog and cleanup pass; real wheel/target GPU tests explicitly pending until owner runs them |
| M02 — Driving sandbox | Test track, camera/input, custom four-wheel physics, engine/brakes/steering/suspension, automatic/manual | Car starts, turns, brakes, reverses and shifts; stable low-speed/curb tests; basic telemetry and repeatable physics tests |
| M03 — FFB integration | Physics-derived torque, calibration UI/profile, safety, controls and backend integration | Direction/sign, clipping, stale and stop-path tests; opt-in physical wheel validation requested via clear test instructions |
| M04 — Roads | Canonical road/lane data; mesh/collider generation; straight/curved roads and basic intersections | Road surfaces and lane paths align; driving and turning on test network; topology tests |
| M05 — Procedural regions | Seeded city, suburban, rural and highway planning; coherent terrain, parcels and asset placement | Multiple seeds deterministic; all four environments connected on finite generation test; no invalid boundaries or road/building overlaps in tested seeds |
| M06 — Endless streaming | Chunk job lifecycle, cache, prefetch, floating origin, debug counts | Long drive across chunk boundaries/rebases; correct negative coordinates; bounded memory/queues; revisit same static layout |
| M07 — Living traffic | Spawn/retire, lane following, car following, signals, turns, merging, lane changes and collision interaction | Controlled traffic cases pass; configured density works; no persistent deadlocks in test runs |
| M08 — Environment | Day/night, weather, rain, grip, night lighting, headlights, wipers | Smooth transitions, pause behavior, correct wet/dry friction and visibility; scenario profiling |
| M09 — Cockpit and experience | Final low-poly car/world assets, dashboards, three mirrors, lights, audio, control bindings and cameras | All required controls functional; each mirror works and can be disabled; no unlicensed assets or missing sounds |
| M10 — Session/UI | Main menu, Quick Drive, new drive settings, pause/resume, recover, end drive, local settings | Repeated restart cleanup; no saved world; settings round-trip; unsupported wheel still playable |
| M11 — Integration/optimization | Profile and optimize representative scenes; regression and endurance testing; Windows packaging | Release-mode benchmarks documented, all automated tests pass, real hardware/Windows tests marked with actual results, release package works on clean target |
| M12 — MVP closure | Audit requirements and fix incomplete features, docs, build artifacts and known limitations | All MUST requirements traced to implementation and passing acceptance evidence; no hidden mocks/stubs; unresolved real-hardware gates reported as blocked, not passed |

Physical hardware validation and performance measurement on reference hardware are owner-assisted gates, not reasons to stop all engineering work. Implement diagnostic tools and continue other milestones. If access is unavailable, produce a release candidate explicitly labeled unvalidated and leave steps for completing those gates. Do not silently downgrade the finished game to a fixed map, arcade physics, decorative mirrors or rumble-only support.

## 11. Testing and acceptance matrix

Create executable tests and deterministic fixtures, not merely manual checklists. Choose practical harnesses: Rust unit/property/integration tests; headless Godot scene/smoke tests; scripted benchmark scenes; manual tests where hardware or visual quality is essential. Avoid requiring a physical device for automated tests. Track cases and results in `docs/testing/` with a requirement-to-test mapping.

| Test ID / requirement | Acceptance evidence |
|---|---|
| A01 / P01,P10 | Quick Drive starts; no objectives or saved-world resume; end/restart clears session; settings persist; invalid config recovered |
| A02 / V01,V02 | Fixed-step vehicle test: finite state at rest, acceleration, braking, reverse, cornering and airborne contact; no unexplained energy gain or oscillation; comparable results with different render rates |
| A03 / V02 | Reference flat dry/wet braking tests and turning circle with expected ranges documented from chosen tuning; repeatability, low-speed stability and suspension response measured |
| A04 / V03,V04 | Automatic/manual gears, clutch/shift, indicators, lights, horn, wipers, speed/RPM displays, camera and mirrors reflect actual state |
| A05 / V05 | Collision against barrier and AI; no damage state; recovery collision-free and stops FFB during reset |
| A06 / H01,H02 | Fake device multi-axis/button/hotplug scenarios, calibration bounds/inversion, independent device bindings, no duplicate input, unsupported wheel fallback |
| A07 / H03,H04 | Pure torque model and fake backend: sign, clipping, finite values, gain, slew, stale timeout, pause/focus/disconnect/invalid data/shutdown/failure stop paths, no force on reconnection |
| A08 / H05 | Manual opt-in physical test: device/driver recorded, axis mapping, low force both directions, self-aligning torque in turn, grip response, disable, pause, disconnect/reconnect and shutdown; no unsafe oscillation. Do not test crash/disconnect at high force. |
| A09 / W01,W03 | Many seeds and coordinates, including negatives, generated in shuffled orders; stable static hashes, matching seam geometry/lanes, canonical IDs, reachable paths and no duplicate ownership |
| A10 / W02,W06 | Sample regions contain city, suburbs, countryside and highways; connected routes and plausible transitions; roads follow terrain; right-hand traffic |
| A11 / W04,W05 | Automated traversal crossing many chunks and origin shifts; revisit same layout; velocity/relative transforms preserved; cancellation on restart; no missing imminent collision; bounded queues/caches |
| A12 / T01–T04 | Lead car braking, player blocking lane, red/green, intersection conflict, safe merge/lane change, spawn safety, zero/high density; agents recover from blockage without recurring deadlock |
| A13 / E01,E02 | Continuous day/night and weather transition, pause/resume, road wetness persists after rain and dries, wet braking changes consistently; headlights and rain visual checks |
| A14 / E03,E04 | Low-poly assets render correctly; settings change real behavior; mirror culling/no recursion; night visibility; working audio; asset-license audit |
| A15 / P12 | Windows x64 package includes native libraries; run on clean environment without editor/Rust; no internet required; controls/settings and exit tested |
| A16 / performance | Empty track, dense city no traffic, city with 30/50 agents, highway, rain, night, all mirrors on/off, rainy night with mirrors, repeated sessions; record actual release build frame-time data |
| A17 / endurance | Two-hour representative drive on target, including highway/chunk rebases and environment changes; sample memory, agent/chunk count, queues and FPS over time; verify no unbounded growth, crash, missing roads or stuck session |

For numeric physics tests, define the expected tolerance before running each test; record the model, parameters and test conditions. Do not claim professional-grade validation against real vehicles. For procedural tests, use a repeatable seed corpus and expand it when bugs are found. For traffic, use deterministic stepping where feasible rather than requiring exact identical runtime simulations. Benchmark and acceptance evidence must include commands/revisions and status: PASS, FAIL, BLOCKED or NOT RUN. Do not mark a test PASS based on code inspection alone.

## 12. Release definition of done

A playable Windows x64 game with original low-poly assets, a complete free-driving loop, endless coherent generated roads through all four environment types, realistic-enough passenger car controls, functioning traffic, dynamic day/night and rain, functional cockpit/mirrors/audio, both transmission modes, collision/recovery, adjustable performance, session reset and persistent device/application preferences. True standard directional FFB must be validated on at least the reference wheel before calling hardware integration complete. Other brands supported according to detected capabilities and tested matrix; no claim of universal compatibility. A release candidate can exist before owner-assisted validation but must be labeled accordingly.

Deliver source, build/export scripts, reproducible instructions, test evidence, benchmark results, implementation/requirements status, dependency/asset licenses, known limitations and a Windows package if the environment permits. No missing MVP features hidden behind TODOs, fake backend defaults, placeholders or disabled-by-default core gameplay. Document any remaining blocker, what was attempted, how the owner can reproduce it, and the smallest next step. User can choose to accept changed targets explicitly; agent cannot silently change scope.

## 13. Out of scope / future expansion

No multiplayer, online accounts, cloud services, economy, missions, racing, career, saved worlds, permanent damage, licensed vehicle brands, pedestrians, real city map imports, photorealistic rendering, advanced meteorology, snow, complex interchanges/tunnels, full cockpit mouse interaction, fuel system, additional cars, multiple regional styles, Linux release or Steam integration for MVP. Preserve sensible extension points but do not build unused implementations. Post-MVP changes require a new scope decision.

## 14. Decision register and unresolved validation

Accepted product baseline: P01–P13. Engineering defaults selected in this design: generic right-hand style; one fictional hatchback and its tuning defaults; weather states; 60-minute day cycle; persistent preferences only; recovery; optional seed selection; numeric performance/update/chunk budgets. All are adjustable where they do not conflict with fixed product requirements. Proposed implementation choices: Compatibility renderer first, gdext version selection, SDL3 first, 120 Hz fixed physics, region/chunk hierarchy, floating origin, simplified kinematic traffic. Record actual selected versions, benchmark comparisons and changes. No code has been built or executed as part of writing this document; no physical wheel or reference GPU has been tested. Validate early, not at release.

## 15. Official technical references

Consult documentation matching pinned releases:
- Godot renderers: https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html
- Godot VehicleBody3D limitations: https://docs.godotengine.org/en/stable/classes/class_vehiclebody3d.html
- Godot thread-safety: https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html
- Godot large world coordinates / origin shifting: https://docs.godotengine.org/en/stable/tutorials/physics/large_world_coordinates.html
- godot-rust compatibility and version selection: https://godot-rust.github.io/book/toolchain/compatibility.html and https://godot-rust.github.io/book/toolchain/godot-version.html
- godot-rust extension configuration: https://godot-rust.github.io/book/intro/hello-world
- SDL3 haptics: https://wiki.libsdl.org/SDL3/CategoryHaptic
- SDL3 joystick haptics: https://wiki.libsdl.org/SDL3/SDL_OpenHapticFromJoystick
- SDL3 constant force: https://wiki.libsdl.org/SDL3/SDL_HapticConstant
- SDL3 effect update: https://wiki.libsdl.org/SDL3/SDL_UpdateHapticEffect

End of specification.
