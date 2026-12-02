# Directional force feedback

Use SDL3 3.4.22, with the pinned sdl3-sys definitions and dynamic loading from the application directory. Keeping runtime loading explicit allows keyboard and gamepad driving on machines without the wheel runtime. Report constant-force support from both SDL's capability flags and its effect-type check. Do not map rumble onto steering force.

The Godot main thread owns SDL joystick and haptic handles. The native watchdog accepts fresh finite samples, sends a single 75 ms effect each 30 ms while active and disarms on a 100 ms input gap. Stop and destroy before closing the haptic handle, then close the joystick. Explicitly run each updated pulse, since updating does not renew its lifetime. This bounds the requested lifetime when the game thread stops servicing the device. Actual driver timing needs physical validation. Linux joystick support is a development path. Windows x64 is the release target.
