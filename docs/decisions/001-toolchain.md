# Development toolchain

The Cloud image provides Godot 4.7.2 stable. The native crate pins godot-rust 0.5.6 with the Godot 4.7 API and Rust 1.94.0, the crate's declared minimum. Start with the Compatibility renderer and GodotPhysics3D at 120 Hz. This allows the same physics path in headless and rendered builds. Compare the renderers on the reference Windows system before choosing release settings. Build the shared library before Godot scans the GDExtension.
