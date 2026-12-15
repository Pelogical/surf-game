# Signed joint angles — WIP

`signed-joint-angles-wip.csv` records the four deterministic review rides. Positive hip angles point toward the shoulder-facing vector projected perpendicular to the spine; negative angles point behind it. The angle is measured in that sagittal plane from the downward spine. The knee angle is between knee-to-hip and knee-to-ankle; smaller numbers represent deeper bends. A missing sagittal projection is recorded as NaN. These are rig-space measurements rather than clinical measurements.

A strict knee angle of at least 45 degrees flags 44 of 113 frames selecting the approved BS snap, 39 of 74 frames selecting the frontside layback, and 4 of 27 frames selecting the frontside power carve. Among 7 recorded pigdog `grab`, `lean`, or `hold` frames, none fall below 45 degrees; this phase-based subset is not a complete tube-only report. The snap's minimum knee angle is 13.5 degrees. Thus the requested 45-degree limit and preserving the recorded approved snap without exceptions do not both hold for the present rig. No limits are enforced, no poses were changed, and the hip-extension margin is not calibrated. The frame counts are diagnostic, not approval.

Regenerate using `JOINT_REPORT=/tmp/signed-joint-angles.csv swift test --package-path game/SurfCore --filter ManeuverFilmTests/testJointAngleReport`.
