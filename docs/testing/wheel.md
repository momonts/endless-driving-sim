# Wheel and directional force validation

Automated checks exercise the asymmetric/inverted steering range, combined and independent pedals, deadzone, invalid travel, separate device mapping with an ordinal for identical devices, and manual gear selection. The native torque tests cover direction, grip-loss fade, invalid data, gain, cap, inversion and slew. Simulated watchdog tests cover stale time, broken devices, immediate stop and a locked-out reconnect. These tests never open haptic hardware.

## Reference Windows test (A08, blocked until hardware and owner consent)

Record OS build, wheel and pedals, driver/firmware versions, whether the device exposes constant force, game build and the calibrated range. Park the car, put the wheel in a clear area, keep the physical stop accessible, and set device-side and game-side gain low. Open **Wheel and pedals** with F2. Select each input device, move the relevant control to identify its axis, capture rest/left/right for steering and rest/full press for pedals. Use the listener for switches, H-pattern gears and hats. Verify all input values and reserve the stop action (F8).

After explicitly consenting in the panel, hold each low-force test briefly. Verify direction, button release and automatic timeout at the lowest usable device setting. Check that losing focus stops the pulse. Confirm both directions and timeout in the panel only after observing them. Recalibrate or reverse the sign if necessary and recheck. Use **Arm force for this drive** only while stationary, with steering calibrated and the wheel verified. Turn slowly and confirm a restoring reaction from the tires, then test lighter aligning torque on low grip. Stop output with F8 and confirm loss of focus, pause, recovery, end drive and exit all zero the wheel. Disconnect and reconnect with output disabled or at the low diagnostic level and confirm re-arm is required. Record observed behavior and any oscillation, unexpected direction or duration fault. Stop testing immediately if a driver holds a pulse past the requested lifetime.

| Device/OS | Input | Constant force | Timing / stop |
|---|---|---|---|
| Cloud Linux with SDL3 3.4.22 | Probe ran, no joystick connected | BLOCKED | Software simulation only |
| MOZA R3 on reference Windows PC | BLOCKED | BLOCKED | BLOCKED |
