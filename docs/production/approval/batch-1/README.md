# Maneuver review, batch 1

All images and videos are **Linux software renders**, not iOS device recordings. The contact sheets show the baseline on top and the revised pose below. Videos show the actual chase camera at left and the same pose drawn larger at right. The overview contains all four comparisons.

- `01-fs-power-carve-compare.png`, `01-fs-power-carve.mp4`
- `02-fs-layback-compare.png`, `02-fs-layback.mp4`
- `03-bs-vertical-snap-compare.png`, `03-bs-vertical-snap.mp4`
- `04-bs-pigdog-compare.png`, `04-bs-pigdog.mp4`
- `00-overview.png`

The layback, snap and barrel use the deterministic waves and thumb scripts from the original package, with baseline and revision both using clips. The carve uses the same Trestles seed 101 but a new held low-face input and the app's contextual and sustained-turn flags. Both versions have identical rules frames: the power carve spans hQ 410–620, and the rider reaches foam at tick 369. The top sheet label says bottom turn because that is how the rules start the held move; it becomes a power carve during the swing. Peak time is declared at clip time 0.5, aligned to the rules hit event.

Known defects: the carve's upward extension is not yet clear at chase scale, and the foam ending obscures recovery. The existing tests do not establish clearance for the entire animated board against the curved wave or biomechanical joint angular-velocity limits. The barrel hand target changes coordinate frames during the blend and needs a continuity check. These renders are review evidence, not approval or proof of device performance.

2026-12-15 fallback: the four compare sheets were re-rendered with the original layback keys and current rig. The MP4s and overview are from the earlier capture and do not show this fallback. All are Linux software renders.
