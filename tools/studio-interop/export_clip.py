"""Exports original, hand-keyed maneuvers from the Created Good studio rig as surfstyle-clip/1 files (contract:
tools/studio-interop/CONTRACT.md) for SURF.EXE to retarget.

It drives the studio's own mannequin (render/blender/cg_mannequin.py, cg_standard preset) through its own surf stance
solver (cg_pose.solve: two-bone IK feet on the deck, spine / head / arm controls) and samples the solved armature at
30 fps. The motion is keyed here from surfing biomechanics; it is not reconstructed from any footage, so it carries
provenance "hand_keyed_original" and is clear for the public game repo.

usage (bpy 5.3 wheel, studio checkout of Pelogical/surfexe-media at CG_BLENDER_DIR):
  CG_BLENDER_DIR=/path/to/surfexe-media/render/blender python tools/studio-interop/export_clip.py OUT_DIR [--stance regular|goofy]
"""
import argparse
import json
import math
import os
import sys

CG = os.environ.get("CG_BLENDER_DIR", "render/blender")
sys.path.insert(0, os.path.abspath(CG))
import bpy  # noqa: E402
import cg_mannequin as M  # noqa: E402
import cg_pose as P  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Vector  # noqa: E402

ap = argparse.ArgumentParser()
ap.add_argument("out")
ap.add_argument("--stance", default="regular")
ap.add_argument("--render", default=None, help="also render each frame of the studio mannequin (Workbench) to this folder")
a = ap.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:])
os.makedirs(a.out, exist_ok=True)
FPS = 30

# Control keys in cg_pose terms. comp 0 tall .. 1 deep; lean = torso pitch toward the rider's front (+); side_lean toward
# the nose (+); twist = shoulders toward the nose; hips = hips toward the nose; head = head toward the nose; arm and
# forearm directions are (toward nose, toward rider's front, up). board = reference attitude (roll toward the toes +,
# pitch nose up +, yaw toward the wave +), degrees: the game ignores it because the rules own the board.
CLIPS = {
    "cg_bottom_turn_fs": {
        "family": "bottom_turn", "side": "fs", "seconds": 1.0,
        "phases": [["setup", 0.0, 0.2], ["compress", 0.2, 0.45], ["drive", 0.45, 0.8], ["release", 0.8, 1.0]],
        "keys": [
            {"u": 0.0, "comp": 0.4, "lean": 12, "side_lean": 0, "twist": 22, "hips": 16, "head": 60,
             "arm_front": (0.75, -0.30, -0.45), "fore_front": (0.85, -0.25, -0.35),
             "arm_back": (-0.35, -0.35, -0.80), "fore_back": (-0.10, -0.55, -0.80), "board": (0, 0, 0)},
            {"u": 0.35, "comp": 0.8, "lean": 34, "side_lean": 4, "twist": 30, "hips": 18, "head": 75,
             "arm_front": (0.70, 0.45, -0.55), "fore_front": (0.75, 0.45, -0.45),
             "arm_back": (-0.25, 0.55, -0.80), "fore_back": (-0.05, 0.70, -0.70), "board": (38, 0, 30)},
            {"u": 0.65, "comp": 0.7, "lean": 28, "side_lean": 6, "twist": 42, "hips": 26, "head": 90,
             "arm_front": (0.80, 0.35, -0.30), "fore_front": (0.85, 0.30, -0.25),
             "arm_back": (-0.20, 0.60, -0.75), "fore_back": (0.05, 0.75, -0.60), "board": (34, 4, 70)},
            {"u": 1.0, "comp": 0.45, "lean": 14, "side_lean": 2, "twist": 30, "hips": 20, "head": 80,
             "arm_front": (0.75, 0.0, -0.40), "fore_front": (0.85, 0.0, -0.30),
             "arm_back": (-0.30, -0.10, -0.80), "fore_back": (-0.10, -0.20, -0.80), "board": (8, 2, 95)},
        ],
    },
    "cg_snap_fs": {
        "family": "top_turn", "side": "fs", "seconds": 0.8,
        "phases": [["approach", 0.0, 0.25], ["extend", 0.25, 0.45], ["whip", 0.45, 0.7], ["regather", 0.7, 1.0]],
        "keys": [
            {"u": 0.0, "comp": 0.45, "lean": 16, "side_lean": 0, "twist": 30, "hips": 20, "head": 70,
             "arm_front": (0.75, -0.30, -0.45), "fore_front": (0.85, -0.25, -0.35),
             "arm_back": (-0.35, -0.35, -0.80), "fore_back": (-0.10, -0.55, -0.80), "board": (10, 8, 0)},
            {"u": 0.35, "comp": 0.15, "lean": 6, "side_lean": -4, "twist": 40, "hips": 26, "head": 85,
             "arm_front": (0.70, 0.10, 0.20), "fore_front": (0.80, 0.20, 0.25),
             "arm_back": (-0.40, 0.20, -0.40), "fore_back": (-0.30, 0.30, -0.30), "board": (-20, 18, -20)},
            {"u": 0.6, "comp": 0.35, "lean": -8, "side_lean": -8, "twist": -35, "hips": -10, "head": 40,
             "arm_front": (0.20, -0.60, -0.20), "fore_front": (0.10, -0.70, -0.30),
             "arm_back": (-0.30, 0.20, 0.85), "fore_back": (-0.40, 0.10, 0.80), "board": (-35, 10, -110)},
            {"u": 1.0, "comp": 0.55, "lean": 20, "side_lean": 0, "twist": 20, "hips": 14, "head": 75,
             "arm_front": (0.75, -0.20, -0.45), "fore_front": (0.85, -0.20, -0.35),
             "arm_back": (-0.35, -0.10, -0.70), "fore_back": (-0.10, -0.30, -0.80), "board": (-5, 0, -160)},
        ],
    },
    "cg_grab_air_fs": {
        "family": "air", "side": "fs", "seconds": 1.0,
        "phases": [["launch", 0.0, 0.2], ["tuck", 0.2, 0.45], ["grab", 0.45, 0.7], ["spot", 0.7, 0.85], ["land", 0.85, 1.0]],
        "keys": [
            {"u": 0.0, "comp": 0.55, "lean": 18, "side_lean": 0, "twist": 30, "hips": 20, "head": 70,
             "arm_front": (0.70, -0.10, -0.30), "fore_front": (0.80, -0.10, -0.20),
             "arm_back": (-0.40, -0.20, -0.70), "fore_back": (-0.20, -0.30, -0.70), "board": (0, 20, 0)},
            {"u": 0.35, "comp": 0.85, "lean": 30, "side_lean": 0, "twist": 20, "hips": 14, "head": 60,
             "arm_front": (0.50, -0.20, 0.50), "fore_front": (0.60, -0.20, 0.60),
             "arm_back": (0.10, -0.40, -0.85), "fore_back": (0.25, -0.30, -0.90), "board": (0, 10, 0)},
            {"u": 0.6, "comp": 0.9, "lean": 34, "side_lean": 0, "twist": 18, "hips": 12, "head": 55,
             "arm_front": (0.45, -0.25, 0.60), "fore_front": (0.55, -0.20, 0.70),
             "arm_back": (0.12, -0.45, -0.85), "fore_back": (0.28, -0.35, -0.90), "board": (0, -5, 0)},
            {"u": 0.82, "comp": 0.6, "lean": 22, "side_lean": 0, "twist": 26, "hips": 18, "head": 80,
             "arm_front": (0.70, -0.30, -0.10), "fore_front": (0.80, -0.30, -0.10),
             "arm_back": (-0.40, -0.30, -0.50), "fore_back": (-0.20, -0.40, -0.60), "board": (0, -18, 0)},
            {"u": 1.0, "comp": 0.7, "lean": 22, "side_lean": 0, "twist": 26, "hips": 18, "head": 70,
             "arm_front": (0.75, -0.30, -0.45), "fore_front": (0.85, -0.25, -0.35),
             "arm_back": (-0.35, -0.35, -0.80), "fore_back": (-0.10, -0.55, -0.80), "board": (0, 0, 0)},
        ],
    },
}


def smooth(t):
    return t * t * (3 - 2 * t)


def at(keys, u):
    i = max(j for j, k in enumerate(keys) if k["u"] <= u + 1e-9)
    if i == len(keys) - 1:
        return dict(keys[i])
    k0, k1 = keys[i], keys[i + 1]
    t = smooth((u - k0["u"]) / (k1["u"] - k0["u"]))
    out = {}
    for f, v in k0.items():
        if f == "u":
            continue
        w = k1[f]
        out[f] = tuple(x + (y - x) * t for x, y in zip(v, w)) if isinstance(v, tuple) else v + (w - v) * t
    return out


for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
body, arm, params = M.build_body("Rider", M.PRESETS["cg_standard"])
J = P.joints(arm)
if a.render:
    import cg_boards as B
    os.makedirs(a.render, exist_ok=True)
    board = B.build_board("shortboard")
    deck = B.deck_height(eval(board["cg_board"]), 0.45)
    arm.parent = board
    arm.location = (0, -0.05, deck)
    arm.rotation_euler = (0, 0, math.radians(90 if a.stance == "regular" else -90))
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 8; sc.cycles.use_denoising = False
    sc.render.resolution_x = sc.render.resolution_y = 360
    body.data.materials.append(M.mannequin_material())
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.10, 0.12, 0.23, 1)
    sc.world.node_tree.nodes["Background"].inputs[1].default_value = 1.2
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sc.collection.objects.link(sun)
    sun.data.energy = 4; sun.rotation_euler = (math.radians(50), math.radians(20), math.radians(110))
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
    cam.data.lens = 50
    tgt = Vector((0, 0, 0.75)); pos = Vector((4.2, 1.3, 1.9))
    cam.location = pos
    cam.rotation_euler = (tgt - pos).to_track_quat("-Z", "Y").to_euler()
bones = [(b.name, b.parent.name if b.parent else None) for b in arm.data.bones]
length = {b.name: b.length for b in arm.data.bones}

for cid, c in CLIPS.items():
    n = round(c["seconds"] * FPS) + 1
    frames = []
    for f in range(n):
        u = f / (n - 1)
        k = at(c["keys"], u)
        spec = {x: k[x] for x in k if x != "board"}
        spec["stance"] = a.stance
        mats = P.solve(arm, J, spec)
        joints = {}
        for name, _ in bones:
            if name == "root" or name not in mats:
                continue
            m = mats[name]
            joints[name] = [round(float(m[r][3]), 5) for r in range(3)]
        hm = mats["head"]
        top = [hm[r][3] + hm[r][1] * length["head"] for r in range(3)]
        joints["head_top"] = [round(float(x), 5) for x in top]
        fwd = [round(float(hm[r][2]), 5) for r in range(3)]
        roll, pitch, yaw = k["board"]
        if a.render:
            P.apply(arm, mats)
            board.rotation_euler = (math.radians(pitch), math.radians(-roll), 0)
            bpy.context.scene.render.filepath = os.path.join(a.render, f"{cid}_{f:02d}.png")
            bpy.ops.render.render(write_still=True)
        frames.append({"t": round(u * c["seconds"], 5), "joints": joints, "headForward": fwd,
                       "board": {"rollDeg": roll, "pitchDeg": pitch, "yawDeg": yaw},
                       "contact": {"l": True, "r": True}})
    clip = {
        "format": "surfstyle-clip/1",
        "id": cid,
        "maneuver": {"family": c["family"], "side": c["side"]},
        "stance": a.stance,
        "fps": FPS,
        "seconds": c["seconds"],
        "space": {"units": "metres", "up": "+Z", "nose": "+X for regular, -X for goofy", "faces": "-Y (toes side)",
                  "origin": "board centre on the deck plane; the deck is z = 0", "rootMotion": "none (the game's rules own travel)"},
        "skeleton": {"source": "created-good-mannequin/1 cg_standard", "heightM": params["height"],
                     "bones": [[b, p] for b, p in bones if b != "root"],
                     "lengths": {b: round(length[b], 5) for b, _ in bones if b != "root"}},
        "phases": [{"name": p, "start": s, "end": e} for p, s, e in c["phases"]],
        "frames": frames,
        "provenance": {"type": "hand_keyed_original", "tool": "surf-game tools/studio-interop/export_clip.py via cg_pose.solve",
                       "source": None, "rightsRecord": None, "clearedFor": ["game", "marketing"],
                       "note": "Keyed from surfing biomechanics; no footage, no real surfer, no likeness."},
    }
    path = os.path.join(a.out, f"{cid}{'' if a.stance == 'regular' else '_goofy'}.json")
    with open(path, "w") as fh:
        json.dump(clip, fh, separators=(",", ":"))
    print(cid, n, "frames ->", path)
