# Pixel look v4: surfer, board, wave and camera as one system

Browser prototype for Jack's "Character Orientation, Animation and Dynamic Camera Overhaul" brief (Dec 8, 2026).

- `world.js`: the approved wave renderer (wave4), unchanged apart from being split out.
- `surfer.js`: shared world frame (comments at the top), board physics on the face, physics-driven rider pose
  through the articulated rig, maneuver controller (prepare / execute / recover steps that end on physical
  conditions), spray and wake from the tail and engaged rail, chase and barrel camera, debug overlay.
- `ctl4.js`: page controls; URL hash `#rec=1&scen=bt_snap&stance=goofy&dir=L&debug=1&slow=0.35` for recording.
- `build.sh` concatenates into `index.html` (uses `rig1.js`, the rig with an external view).
- `record.cjs` records real-time clips; `probe.cjs` logs the physics per step; `steps.cjs` + `crop.py` close-ups.

Left-hand waves are the right-hand world drawn mirrored; stance + wave direction decide frontside/backside.
