# Endless Driving Simulator

Read DEVELOPMENT_DESIGN.md and docs/IMPLEMENTATION_STATUS.md before changing the game. Follow the milestone order and use the acceptance matrix in the design. Preserve unrelated changes and use the existing checkout.

Use Godot for scenes and rigid-body integration. Keep deterministic generation, vehicle and traffic math, and hardware handling in Rust. Keep physics in SI units with Godot Y up and vehicle forward along local −Z. Build with the repository scripts and update the status and evidence after each milestone.

Automated tests must never actuate physical hardware. Directional force feedback requires explicit owner consent for physical testing. Record hardware, export and performance checks separately from headless or simulated checks. Use original assets or document their provenance.
