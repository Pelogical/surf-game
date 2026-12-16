# Waist review — WIP

All sheets are Linux software renders. `maneuvers-before-after.png` and `pigdog-before-after.png` compare the branch baseline above with the provisional rig below. `layback-parts-debug.png` shows the actual rendered shape groups at f323 and f327, with a flat-color legend. The protruding vertical pink shape at f323 is the **front thigh** (cyan in the debug mask), not the pelvis (yellow) or rear thigh (magenta). Its geometry and appearance still need refinement.

Angles below are unsigned angles between the spine direction (hip to neck) and hip-to-knee thigh vector; knee angles are between knee-to-hip and knee-to-ankle. They describe the solved rig pose and are not clinical joint angles.

| Frame | Front thigh vs spine | Rear thigh vs spine | Front knee | Rear knee |
| --- | ---: | ---: | ---: | ---: |
| 323 | 63.53° | 125.58° | 36.60° | 59.73° |
| 327 | 120.77° | 160.57° | 86.79° | 37.64° |

The rig sorts shapes by camera depth, far to near. At f323 the rear thigh's mean depth is -0.1251 versus the lower torso's -0.0019, so it draws **in front** of the torso; at f327 the rear thigh is -0.0945 versus torso -0.3194, so it draws behind. The WIP rig now clamps rear-limb sort depth behind the lower torso; the depth values above describe the original diagnostic before that correction. The front-thigh protrusion remains unresolved. The debug diagnostic runs with `WAIST_DEBUG=/tmp/waist-debug swift test --package-path game/SurfCore --filter ManeuverFilmTests/testWaistDebugCapture`.
