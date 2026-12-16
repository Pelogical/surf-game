#!/bin/sh
# Patches LabFilmTests (uncommitted) so LAB_SHOT=<case> picks RideScene.barrelShot, on branches that have the switch.
# Usage: tools/playtest-film/lab_shot.sh   (from the repo root; revert with git checkout of the file)
F=game/SurfCore/Tests/SurfRideTests/LabFilmTests.swift
python3 - "$F" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
hook = '''        let shotName = ProcessInfo.processInfo.environment["LAB_SHOT"] ?? "mouth"
        let shots: [String: RideScene.BarrelShot] = ["mouth": .mouth, "inside": .inside, "behind": .behind, "ahead": .ahead, "shoulder": .shoulder]
        let previous = RideScene.barrelShot
        RideScene.barrelShot = shots[shotName] ?? .mouth
        defer { RideScene.barrelShot = previous }
'''
s = s.replace("        // LAB_SHOT_HOOK\n", hook).replace("        // LAB_SHOT_HOOK: on a branch with RideScene.barrelShot, tools/playtest-film/lab_shot.sh patches in LAB_SHOT=case.\n", hook)
open(p, 'w').write(s)
PY
