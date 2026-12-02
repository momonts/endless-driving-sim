# Wheel and directional force validation

Automated checks exercise the asymmetric/inverted steering range, combined and independent pedals, deadzone, invalid travel, separate device mapping with an ordinal for identical devices, and manual gear selection. The native torque tests cover direction, grip-loss fade, invalid data, gain, cap, inversion and slew. Simulated watchdog tests cover stale time, broken devices, immediate stop and a locked-out reconnect. These tests never open haptic hardware.

## Reference Windows test (A08, blocked until hardware and owner consent)

Record the OS build, driver and firmware, wheel and pedal models, game build and reported directional force capability. Open **Wheel and pedals** with F2. Choose **Bind** for each action. Center the wheel and release the pedals before capture. Move the intended control and follow the prompts to capture full travel. Press a button or move a hat to bind a switch. Each action can be cleared independently. Choose **Clear all wheel bindings** to start over.

Park in a clear area with the ignition on and keep the physical stop accessible. Start with low force gain on both the wheel and game. In the **Force feedback** tab, the mapped steering wheel and its SDL status are shown. If you want to check direction and timeout, explicitly allow the test and hold each low-force button briefly. Verify release and loss of focus stop the pulse. Reverse force if necessary.

Choose **Enable force feedback** while parked, then drive slowly and turn to check for a restoring reaction. The game defaults to force off. Pause and focus loss suspend output. Resuming with fresh inputs may restore authorized force on the same connection. F8, disconnect, end of drive and backend failure clear the authorization. Verify each stop condition and check that reconnecting requires explicit enable. Record the observed timing and any unexpected direction, duration or oscillation. Stop testing immediately if a sustained force outlasts the pulse.

| Device/OS | Input | Constant force | Timing / stop |
|---|---|---|---|
| Cloud Linux with SDL3 3.4.22 | Probe ran, no joystick connected | BLOCKED | Software simulation only |
| MOZA R3 on reference Windows PC | BLOCKED | BLOCKED | BLOCKED |
