# Traffic acceptance evidence

A12 automated baseline PASS on Cloud Linux. The native model held 36–54 active agents around the seeded city for 3,600 steps at 30 Hz, exercised density zero, stopped for a red light and a player occupying the box, then released and cleared the reservation on green. The lane-change test blocked a pass with a fast rear occupant and allowed it after the gap cleared. Sampled connectors stayed on the canonical paved surface. The Godot collision scene used a moving nearby traffic proxy and a real parked player rigid body. The proxy ended 3.90 m from the player without sustained push or overlap.

Traffic uses bounded local routing and a single reservation per junction for conservative conflicts. High-density mixed traffic, merging under a moving player and sustained deadlock metrics require wider integration scenarios.

The two-to-one lane merge test held the highway car at the stop line while the receiving lane was occupied, then verified it entered the one-lane road and released the junction when the gap cleared.
