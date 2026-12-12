#!/usr/bin/env python3
"""Authors data/surf_style.json, the Surf Style animation library (owner brief 2026-12-10).

Every move here is original: hand-keyed from surfing biomechanics (bottom turns load the inside rail low, top turns
extend and whip the shoulders, carves lead with the head and trailing arm, barrels compress under the lip), never
traced from footage and never named after a real surfer.

Pose space is the rig's stance space (x toward the nose, y toward the toes, z up off the deck, body heights). Keys are
authored frontside / toward the wave = +y; the game mirrors y on backside for shared slots. Fields are the barrel
stances' vocabulary plus `comp` (compression added), `swAdd`/`hyAdd` (shoulder / hip yaw added, degrees) and, for
longboards only, `fa`/`ba` foot places on the deck.

A move must change the body, not just the arms: SurfStyleTests.testEveryMoveIsItsOwnSilhouette measures each move's
hips, spine and knees against its slot's standard and fails arm-only variants.

usage: python3 tools/surf-style/library.py   (writes data/surf_style.json)
"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

RARITIES = [
    {"id": "common", "name": "Common", "color": "#C9D1DB"},
    {"id": "uncommon", "name": "Uncommon", "color": "#63D6C0"},
    {"id": "rare", "name": "Rare", "color": "#4FA6DA"},
    {"id": "epic", "name": "Epic", "color": "#9C6BF0"},
    {"id": "legendary", "name": "Legendary", "color": "#FCD265"},
]

SLOTS = [
    ("cruise", "Cruising", "Trimming between moves", "in_game"),
    ("pump", "Pumping", "Rhythm pumps down the line", "in_game"),
    ("bottom_turn", "Bottom turns", "The low turn that sets up everything", "in_game"),
    ("top_turn_fs", "Frontside top turns", "Snaps and hacks facing the wave", "in_game"),
    ("top_turn_bs", "Backside top turns", "Snaps and hacks with your back to the wave", "in_game"),
    ("carve", "Carves and cutbacks", "Roundhouses, cutbacks and rail carves", "in_game"),
    ("air", "Airs", "Grabs and tweaks while you fly", "in_game"),
    ("barrel_fs", "Frontside barrels", "Your stance inside the tube, facing the wall", "in_game"),
    ("barrel_bs", "Backside barrels", "Your stance inside the tube, back to the wall", "in_game"),
    ("longboard", "Longboard moves", "Cross-steps, nose rides and drop knees", "preview_only"),
    ("takeoff", "Takeoffs", "How you land the pop-up", "preview_only"),
    ("celebration", "Celebrations", "Claims after a great wave", "preview_only"),
    ("kickout", "Kickouts", "How you leave the wave", "preview_only"),
    ("wipeout", "Wipeouts", "When it all goes wrong", "in_game"),
]
SLOT_STATUS = {s[0]: s[3] for s in SLOTS}


def start():
    return {"type": "start"}


def count(metric, n, label):
    return {"type": "count", "metric": metric, "count": n, "label": label}


def feat(metric, at_least, label):
    return {"type": "feat", "metric": metric, "atLeast": at_least, "label": label}


MOVES = []


def move(id, slot, name, rarity, blurb, seconds, keys, unlock, loop=False, boards=None, mirror=True, ease=None, clip=None):
    m = {"id": id, "slot": slot, "name": name, "rarity": rarity, "blurb": blurb, "status": SLOT_STATUS[slot],
         "seconds": seconds, "unlock": unlock, "keys": keys}
    if clip:
        m["clip"] = clip
    if loop:
        m["loop"] = True
    if boards:
        m["boards"] = boards
    if not mirror:
        m["mirrorBS"] = False
    if ease:
        m["easeIn"], m["easeOut"] = ease
    MOVES.append(m)


def standard(slot, name, seconds=1.0, loop=False):
    move(f"{slot}_standard", slot, name, "common", "The clean, balanced original.", seconds, [], start(), loop=loop)


# ---------------------------------------------------------------- cruising (trim loop)
standard("cruise", "Easy Trim", 2.4, loop=True)
move("cruise_soul_arch", "cruise", "Soul Arch", "uncommon",
     "Tall and proud, chest out, back arched, arms loose at the hips.", 2.8, [
         {"u": 0.0, "comp": -0.22, "hipShift": [0.02, -0.03], "spine": [-0.05, -0.32, 0.95], "spineWeight": 0.9,
          "hf": [0.12, 0.18, -0.22], "hb": [-0.16, 0.2, -0.24], "look": [1, 0.1, 0.12]},
         {"u": 0.5, "comp": -0.26, "hipShift": [0.03, -0.04], "spine": [-0.06, -0.36, 0.94], "spineWeight": 0.9,
          "hf": [0.13, 0.2, -0.2], "hb": [-0.18, 0.22, -0.22], "look": [1, 0.15, 0.16]},
     ], count("rides", 5, "Ride 5 waves"), loop=True)
move("cruise_stalk", "cruise", "Low Stalk", "rare",
     "Crouched low like a cat, front hand hovering over the rail, eyes on the section.", 2.0, [
         {"u": 0.0, "comp": 0.32, "hipShift": [0.04, 0.02], "spine": [0.18, 0.42, 0.89], "spineWeight": 1,
          "hf": [0.34, 0.18, -0.12], "hb": [-0.2, 0.22, -0.16], "kb": [0.4, 0.9, -0.1], "kbWeight": 0.3,
          "look": [1, 0.05, -0.05]},
         {"u": 0.5, "comp": 0.36, "hipShift": [0.05, 0.03], "spine": [0.2, 0.46, 0.87], "spineWeight": 1,
          "hf": [0.36, 0.2, -0.14], "hb": [-0.22, 0.24, -0.14], "kb": [0.45, 0.88, -0.12], "kbWeight": 0.3,
          "look": [1, 0.0, -0.08]},
     ], count("maneuvers.bottom_turn", 15, "Land 15 bottom turns"), loop=True)
move("cruise_hands_back", "cruise", "Hands Behind", "epic",
     "Upright and unbothered, both hands clasped behind the back.", 3.0, [
         {"u": 0.0, "comp": -0.12, "hipShift": [-0.02, -0.02], "spine": [0.02, -0.12, 0.99], "spineWeight": 1,
          "hf": [-0.06, -0.12, -0.02], "hfWeight": 1, "hb": [-0.1, -0.1, -0.04], "hbWeight": 1, "swAdd": -10,
          "look": [1, 0.25, 0.08]},
         {"u": 0.5, "comp": -0.15, "hipShift": [-0.01, -0.03], "spine": [0.0, -0.15, 0.99], "spineWeight": 1,
          "hf": [-0.06, -0.12, 0.0], "hfWeight": 1, "hb": [-0.1, -0.1, -0.02], "hbWeight": 1, "swAdd": -14,
          "look": [1, 0.35, 0.1]},
     ], feat("score", 8500, "Score 8.5 or better on a wave"), loop=True)

# ---------------------------------------------------------------- pumping (one pump cycle, phase from the rules)
standard("pump", "Leg Pump", 0.8, loop=True)
move("pump_piston", "pump", "Piston", "uncommon",
     "Big, compact leg strokes: everything below the waist, arms tucked tight.", 0.8, [
         {"u": 0.0, "comp": 0.28, "spine": [0.15, 0.4, 0.9], "hf": [0.22, 0.1, -0.08], "hb": [-0.12, 0.12, -0.1]},
         {"u": 0.5, "comp": -0.18, "spine": [0.05, 0.15, 0.99], "hf": [0.24, 0.1, -0.02], "hb": [-0.12, 0.12, -0.06]},
     ], count("rides", 15, "Ride 15 waves"), loop=True)
move("pump_windmill", "pump", "Windmill", "rare",
     "Arms swing in big counter-circles, hips rock across the stringer.", 0.8, [
         {"u": 0.0, "comp": 0.12, "hipShift": [0.0, 0.05], "spine": [0.1, 0.35, 0.93], "hf": [0.3, 0.3, 0.2],
          "hb": [-0.3, -0.05, -0.1], "swAdd": 18},
         {"u": 0.5, "comp": -0.08, "hipShift": [0.0, -0.04], "spine": [0.0, -0.1, 0.99], "hf": [0.35, -0.05, -0.12],
          "hb": [-0.25, 0.3, 0.18], "swAdd": -18},
     ], count("maneuvers.top_turn", 25, "Land 25 top turns"), loop=True)
move("pump_glide", "pump", "Long Glide", "epic",
     "Slow, long-limbed and smooth: the hips drift fore and aft, the hands barely move.", 0.8, [
         {"u": 0.0, "comp": 0.15, "hipShift": [-0.06, 0.02], "spine": [-0.08, 0.2, 0.97], "hf": [0.3, 0.2, -0.16],
          "hb": [-0.3, 0.2, -0.18]},
         {"u": 0.5, "comp": -0.1, "hipShift": [0.06, 0.0], "spine": [0.15, 0.1, 0.98], "hf": [0.32, 0.2, -0.14],
          "hb": [-0.28, 0.2, -0.16]},
     ], feat("maneuversInRide", 6, "Link 6 maneuvers in one ride"), loop=True)

# ---------------------------------------------------------------- bottom turns (one pass over the turn)
standard("bottom_turn", "Drawn Bottom Turn", 0.8)
move("bt_drag", "bottom_turn", "Hand Drag", "uncommon",
     "Down so low the inside hand trails through the water through the whole arc.", 0.9, [
         {"u": 0.2, "comp": 0.3, "hipShift": [0.0, 0.06], "spine": [0.1, 0.55, 0.83], "hb": [-0.08, 0.36, 0.0],
          "hbFrame": "deck", "kb": [0.5, 0.85, -0.15], "kbWeight": 0.7},
         {"u": 0.65, "comp": 0.36, "hipShift": [0.0, 0.08], "spine": [0.12, 0.6, 0.79], "hb": [-0.12, 0.4, -0.04],
          "hbFrame": "deck", "kb": [0.55, 0.82, -0.18], "kbWeight": 0.8, "look": [0.7, 0.4, 0.5]},
     ], count("maneuvers.bottom_turn", 10, "Land 10 bottom turns"), ease=(0.15, 0.25))
move("bt_lay", "bottom_turn", "Long Lean", "rare",
     "Tall legs, whole body inclined into the turn like a motorbike on its side.", 1.0, [
         {"u": 0.3, "comp": -0.08, "hipShift": [0.0, 0.1], "spine": [0.0, 0.6, 0.8], "spineWeight": 1,
          "hf": [0.32, 0.36, -0.02], "hb": [-0.3, 0.32, -0.14], "look": [0.6, 0.6, 0.5]},
         {"u": 0.7, "comp": -0.05, "hipShift": [0.0, 0.12], "spine": [0.02, 0.64, 0.77], "spineWeight": 1,
          "hf": [0.3, 0.4, 0.02], "hb": [-0.3, 0.34, -0.12], "look": [0.4, 0.6, 0.7]},
     ], feat("score", 7000, "Score 7.0 or better on a wave"), ease=(0.2, 0.25))
move("bt_coil", "bottom_turn", "Coiled Spring", "epic",
     "Wound up tight with both arms forward, then exploding tall off the bottom.", 0.8, [
         {"u": 0.15, "comp": 0.4, "hipShift": [0.03, 0.03], "spine": [0.3, 0.4, 0.87], "hf": [0.4, 0.15, -0.05],
          "hb": [0.18, 0.18, -0.04], "swAdd": -25, "kb": [0.5, 0.85, -0.1], "kbWeight": 0.6},
         {"u": 0.6, "comp": 0.45, "hipShift": [0.04, 0.05], "spine": [0.32, 0.45, 0.84], "hf": [0.42, 0.18, -0.08],
          "hb": [0.2, 0.2, -0.06], "swAdd": -32, "kb": [0.55, 0.85, -0.12], "kbWeight": 0.7},
         {"u": 0.9, "comp": -0.15, "hipShift": [0.02, 0.0], "spine": [0.05, 0.1, 0.99], "hf": [0.3, 0.3, 0.25],
          "hb": [-0.32, 0.2, 0.12], "swAdd": 20},
     ], feat("maneuversInRide", 5, "Link 5 maneuvers in one ride"), ease=(0.1, 0.12))

# ---------------------------------------------------------------- frontside top turns
standard("top_turn_fs", "Frontside Snap", 0.6)
move("tt_fs_throw", "top_turn_fs", "Arm Throw Hack", "uncommon",
     "Deep load, then the back arm thrown high as the tail sprays.", 0.6, [
         {"u": 0.25, "comp": 0.3, "spine": [0.2, 0.45, 0.87], "hf": [0.3, 0.2, -0.15], "hb": [-0.2, 0.25, -0.1]},
         {"u": 0.55, "comp": 0.05, "hipShift": [-0.03, -0.03], "spine": [0.0, -0.1, 0.99], "hf": [0.3, -0.05, -0.18],
          "hb": [-0.25, 0.1, 0.42], "swAdd": 30},
         {"u": 0.85, "comp": 0.15, "spine": [0.1, 0.2, 0.97], "hb": [-0.3, 0.2, 0.2]},
     ], count("maneuvers.top_turn", 10, "Land 10 top turns"), mirror=False)
move("tt_fs_layback", "top_turn_fs", "Layback Snap", "rare",
     "Lays right back onto the tail, back hand sweeping the water behind.", 0.65, [
         {"u": 0.2, "comp": 0.2, "spine": [0.15, 0.3, 0.94]},
         {"u": 0.55, "comp": 0.28, "hipShift": [-0.08, -0.08], "hipDrop": -0.05, "spine": [-0.35, -0.55, 0.76],
          "spineWeight": 1, "hb": [-0.3, -0.28, 0.0], "hbFrame": "deck", "hf": [0.2, 0.3, 0.25],
          "look": [0.4, 0.6, 0.7], "swAdd": 25, "kf": [0.6, 0.6, 0.5], "kfWeight": 0.6},
         {"u": 0.85, "comp": 0.3, "hipShift": [-0.02, -0.02], "spine": [0.1, 0.2, 0.97], "hf": [0.32, 0.15, -0.1]},
     ], feat("score", 7500, "Score 7.5 or better on a wave"), mirror=False, ease=(0.15, 0.15))
move("tt_fs_fins_free", "top_turn_fs", "Fins-Free Whip", "epic",
     "Extends tall into the lip, whips the shoulders round and drops back over the board.", 0.6, [
         {"u": 0.25, "comp": -0.2, "hipShift": [0.02, 0.0], "spine": [0.0, 0.0, 1.0], "hf": [0.3, 0.3, 0.25],
          "hb": [-0.3, 0.3, 0.2], "swAdd": -20},
         {"u": 0.5, "comp": 0.0, "hipShift": [-0.04, -0.04], "spine": [-0.15, -0.25, 0.96], "hf": [-0.05, -0.3, 0.1],
          "hb": [-0.32, 0.25, 0.3], "swAdd": 55, "hyAdd": 20, "look": [-0.2, 0.9, 0.2]},
         {"u": 0.85, "comp": 0.35, "spine": [0.2, 0.45, 0.87], "hf": [0.3, 0.2, -0.15], "hb": [-0.2, 0.3, -0.15],
          "swAdd": 10},
     ], feat("maneuverScore.top_turn", 8000, "Score 8.0+ on a wave with a top turn"), mirror=False, ease=(0.1, 0.15))
move("tt_fs_tail_check", "top_turn_fs", "Quick Check", "common",
     "Small, tidy and fast: a flick of the hips, upper body barely moves.", 0.45, [
         {"u": 0.4, "comp": 0.12, "hipShift": [-0.04, -0.03], "hyAdd": 18, "spine": [0.08, 0.25, 0.97]},
     ], count("rides", 3, "Ride 3 waves"), mirror=False)

# ---------------------------------------------------------------- backside top turns
standard("top_turn_bs", "Backside Snap", 0.6)
move("tt_bs_backhand", "top_turn_bs", "Backhand Hack", "uncommon",
     "Shoulders open to the beach, back arm swung hard behind as the tail releases.", 0.6, [
         {"u": 0.25, "comp": 0.32, "hipShift": [0, -0.04], "spine": [0.25, -0.4, 0.88], "hf": [0.32, -0.15, -0.1]},
         {"u": 0.55, "comp": 0.12, "hipShift": [-0.03, 0.02], "spine": [-0.05, 0.1, 0.99], "hb": [-0.32, -0.3, 0.3],
          "hf": [0.3, 0.2, 0.1], "swAdd": -40, "look": [0.3, -0.9, 0.2]},
         {"u": 0.85, "comp": 0.25, "spine": [0.15, -0.25, 0.95]},
     ], count("maneuvers.top_turn", 10, "Land 10 top turns"), mirror=False)
move("tt_bs_crouch_snap", "top_turn_bs", "Crouch Snap", "rare",
     "Stays folded low through the whole turn, head tucked to the knee.", 0.55, [
         {"u": 0.3, "comp": 0.45, "hipShift": [0.02, -0.05], "spine": [0.4, -0.45, 0.8], "spineWeight": 1,
          "hf": [0.3, -0.2, -0.22], "hb": [-0.12, -0.1, -0.24], "kb": [0.55, 0.8, -0.2], "kbWeight": 0.8},
         {"u": 0.7, "comp": 0.42, "hipShift": [0.0, -0.04], "spine": [0.35, -0.4, 0.84], "spineWeight": 1,
          "hf": [0.32, -0.2, -0.18], "hb": [-0.18, 0.05, -0.2], "swAdd": -20},
     ], feat("maneuversInRide", 4, "Link 4 maneuvers in one ride"), mirror=False)
move("tt_bs_tail_lay", "top_turn_bs", "Tail Lay", "epic",
     "Drives the tail out and sits back over it, free arm reaching up the face.", 0.65, [
         {"u": 0.2, "comp": 0.2},
         {"u": 0.55, "comp": 0.32, "hipShift": [-0.08, 0.06], "hipDrop": -0.04, "spine": [-0.3, 0.45, 0.84],
          "spineWeight": 1, "hb": [-0.32, 0.3, 0.02], "hbFrame": "deck", "hf": [0.25, -0.35, 0.3], "swAdd": -30},
         {"u": 0.85, "comp": 0.28, "spine": [0.1, -0.2, 0.97]},
     ], feat("maneuverScore.top_turn", 8000, "Score 8.0+ on a wave with a top turn"), mirror=False, ease=(0.15, 0.15))

# ---------------------------------------------------------------- carves and cutbacks
standard("carve", "Rail Carve", 0.9)
move("carve_point", "carve", "Point the Way", "uncommon",
     "Lead hand points through the arc, head turned back to the white water.", 0.9, [
         {"u": 0.3, "comp": 0.25, "spine": [0.15, 0.35, 0.92], "hf": [-0.1, 0.4, 0.2], "swAdd": 30,
          "look": [-0.4, 0.8, 0.0]},
         {"u": 0.7, "comp": 0.3, "spine": [0.1, 0.4, 0.91], "hf": [-0.25, 0.35, 0.15], "swAdd": 45,
          "look": [-0.7, 0.6, -0.1], "hipShift": [-0.02, 0.04]},
     ], count("maneuvers.cutback", 8, "Land 8 cutbacks"), ease=(0.15, 0.25))
move("carve_rail_lay", "carve", "Full Rail Lay", "rare",
     "Buried rail, hips dropped right inside, trailing hand on the face.", 1.0, [
         {"u": 0.3, "comp": 0.38, "hipShift": [0.0, 0.1], "spine": [0.05, 0.62, 0.78], "spineWeight": 1,
          "hb": [-0.1, 0.38, 0.02], "hbFrame": "deck", "kb": [0.5, 0.85, -0.15], "kbWeight": 0.6},
         {"u": 0.7, "comp": 0.42, "hipShift": [-0.02, 0.12], "spine": [0.0, 0.66, 0.75], "spineWeight": 1,
          "hb": [-0.14, 0.42, 0.0], "hbFrame": "deck", "look": [-0.2, 0.7, 0.6]},
     ], count("maneuvers.carve", 15, "Land 15 carves"), ease=(0.15, 0.25))
move("carve_figure_eight", "carve", "Figure Eight", "epic",
     "Unwinds the whole body twice through the roundhouse, arms flowing like a dancer.", 1.0, [
         {"u": 0.2, "comp": 0.15, "hipShift": [0.04, 0.04], "spine": [0.15, 0.3, 0.94], "swAdd": -25, "hyAdd": -10,
          "hf": [0.35, 0.3, 0.1], "hb": [-0.1, 0.35, 0.1]},
         {"u": 0.5, "comp": 0.35, "hipShift": [-0.04, 0.06], "spine": [-0.05, 0.5, 0.86], "swAdd": 40, "hyAdd": 18,
          "hf": [-0.15, 0.4, 0.18], "hb": [-0.32, 0.0, 0.0], "look": [-0.6, 0.7, 0.1]},
         {"u": 0.8, "comp": 0.2, "hipShift": [0.02, 0.0], "spine": [0.12, 0.2, 0.97], "swAdd": -15,
          "hf": [0.35, 0.15, 0.1], "hb": [-0.25, 0.3, 0.05]},
     ], feat("maneuverScore.cutback", 8000, "Score 8.0+ on a wave with a cutback"), ease=(0.1, 0.2))

# ---------------------------------------------------------------- airs (grabs and tweaks; the spin is the rules')
standard("air", "Straight Air", 0.9)
move("air_indy", "air", "Indy Tuck", "uncommon",
     "Knees to the chest, back hand on the toe rail between the feet.", 0.9, [
         {"u": 0.3, "comp": 0.45, "hipDrop": -0.06, "spine": [0.3, 0.5, 0.81], "hb": [0.0, 0.12, 0.08],
          "hbFrame": "deck", "hf": [0.25, 0.25, 0.2], "kb": [0.5, 0.85, 0.0], "kbWeight": 0.6},
         {"u": 0.7, "comp": 0.45, "hipDrop": -0.06, "spine": [0.3, 0.5, 0.81], "hb": [0.0, 0.12, 0.08],
          "hbFrame": "deck", "hf": [0.3, 0.2, 0.3]},
     ], count("maneuvers.air", 3, "Land 3 airs"), ease=(0.2, 0.3))
move("air_stalefish", "air", "Stalefish", "rare",
     "Back hand reaches behind the back leg to the heel rail, front arm up for balance.", 0.9, [
         {"u": 0.35, "comp": 0.4, "hipDrop": -0.04, "hipShift": [0.04, 0.05], "spine": [0.2, 0.35, 0.91],
          "hb": [-0.18, -0.12, 0.06], "hbFrame": "deck", "hf": [0.25, 0.1, 0.4], "kb": [0.2, 1.0, 0.1]},
         {"u": 0.7, "comp": 0.42, "hipDrop": -0.04, "hipShift": [0.04, 0.05], "spine": [0.22, 0.38, 0.9],
          "hb": [-0.18, -0.12, 0.06], "hbFrame": "deck", "hf": [0.2, 0.05, 0.45]},
     ], count("maneuvers.air", 10, "Land 10 airs"), ease=(0.2, 0.3))
move("air_method", "air", "Tweaked Method", "epic",
     "Front hand on the heel rail, board kicked out behind, body arched over it.", 0.9, [
         {"u": 0.4, "comp": 0.3, "hipShift": [0.08, -0.06], "spine": [0.1, -0.35, 0.93], "spineWeight": 1,
          "hf": [0.12, -0.12, 0.08], "hfFrame": "deck", "hb": [-0.3, 0.3, 0.35], "kb": [-0.2, -0.6, 0.5],
          "kbWeight": 0.5, "kf": [0.5, -0.6, 0.4], "kfWeight": 0.5, "swAdd": 25},
         {"u": 0.65, "comp": 0.3, "hipShift": [0.08, -0.06], "spine": [0.08, -0.4, 0.91], "spineWeight": 1,
          "hf": [0.12, -0.12, 0.08], "hfFrame": "deck", "hb": [-0.35, 0.3, 0.38], "swAdd": 30},
     ], feat("maneuverScore.air", 8500, "Score 8.5+ on a wave with an air"), ease=(0.2, 0.25))
move("air_lookback", "air", "Look Back", "legendary",
     "Mid-flight, the head and shoulders turn back to the lip while the hips stay pointed down the line.", 0.9, [
         {"u": 0.45, "comp": 0.25, "spine": [-0.1, 0.2, 0.97], "swAdd": 70, "hyAdd": -10, "look": [-0.8, 0.5, 0.3],
          "hf": [-0.15, 0.3, 0.3], "hb": [-0.25, -0.3, 0.25], "hipShift": [-0.03, 0.03]},
     ], feat("score", 10000, "Score a perfect 10"), ease=(0.25, 0.3))

# ---------------------------------------------------------------- barrels (stances on top of the barrel poses)
standard("barrel_fs", "Frontside Crouch", 2.0, loop=True)
move("barrel_fs_drag", "barrel_fs", "Wall Drag", "uncommon",
     "Trailing hand buried in the face to stall deep, body folded toward the wall.", 2.0, [
         {"u": 0.0, "comp": 0.08, "hipShift": [-0.02, 0.05], "spine": [0.1, 0.5, 0.86], "hb": [-0.25, 0.38, 0.1],
          "hbFrame": "deck"},
         {"u": 0.5, "comp": 0.12, "hipShift": [-0.03, 0.06], "spine": [0.08, 0.55, 0.83], "hb": [-0.3, 0.4, 0.08],
          "hbFrame": "deck"},
     ], count("barrels", 3, "Get barreled 3 times"), loop=True, mirror=False)
move("barrel_fs_soul", "barrel_fs", "Tall and Calm", "rare",
     "Standing as tall as the tube allows, hands low, looking straight out the door.", 2.4, [
         {"u": 0.0, "comp": -0.12, "spine": [0.0, 0.05, 1.0], "spineWeight": 1, "hf": [0.2, 0.18, -0.2],
          "hb": [-0.15, 0.18, -0.22], "look": [1, 0, 0.02]},
         {"u": 0.5, "comp": -0.1, "spine": [0.02, 0.08, 1.0], "spineWeight": 1, "hf": [0.22, 0.18, -0.18],
          "hb": [-0.16, 0.2, -0.2], "look": [1, 0, 0.04]},
     ], count("barrels", 10, "Get barreled 10 times"), loop=True, mirror=False)
move("barrel_fs_squat", "barrel_fs", "Lock-In Squat", "epic",
     "Squats down tight, both hands out front like a skier, totally still.", 2.0, [
         {"u": 0.0, "comp": 0.25, "hipShift": [0.03, 0.0], "spine": [0.35, 0.3, 0.89], "hf": [0.4, 0.15, 0.0],
          "hb": [0.2, 0.2, 0.0], "swAdd": -25, "kb": [0.5, 0.85, -0.15], "kbWeight": 0.6},
     ], feat("barrelsInRide", 2, "Get barreled twice on one wave"), loop=True, mirror=False)

standard("barrel_bs", "Pig Dog", 2.0, loop=True)
move("barrel_bs_no_grab", "barrel_bs", "No-Grab Crouch", "uncommon",
     "Backside without the rail grab: low and square, arms out like wings.", 2.0, [
         {"u": 0.0, "comp": -0.05, "hipShift": [0.0, -0.02], "spine": [0.3, -0.1, 0.95], "spineWeight": 1,
          "hb": [-0.3, -0.2, 0.05], "hbWeight": 1, "hf": [0.35, -0.2, 0.05], "kb": [0.3, 1.0, 0.2], "kbWeight": 0.7},
     ], count("barrels", 3, "Get barreled 3 times"), loop=True, mirror=False)
move("barrel_bs_face_hand", "barrel_bs", "Hand on the Wall", "rare",
     "Free hand pressed into the face behind, shoulders turned to the curtain.", 2.0, [
         {"u": 0.0, "comp": 0.05, "hipShift": [-0.02, -0.05], "spine": [0.15, -0.5, 0.85], "hf": [-0.1, -0.42, 0.05],
          "hfFrame": "deck", "swAdd": -25, "look": [1, 0.1, 0.0]},
         {"u": 0.5, "comp": 0.08, "hipShift": [-0.03, -0.06], "spine": [0.12, -0.55, 0.83], "hf": [-0.12, -0.45, 0.03],
          "hfFrame": "deck", "swAdd": -30},
     ], count("barrels", 10, "Get barreled 10 times"), loop=True, mirror=False)
move("barrel_bs_deep_lock", "barrel_bs", "Deep Lock", "epic",
     "Knee down, chest on the thigh, eyes locked on the exit like a sprinter on the blocks.", 2.0, [
         {"u": 0.0, "comp": 0.2, "hipDrop": -0.03, "spine": [0.55, -0.3, 0.78], "spineWeight": 1,
          "kb": [0.4, 0.5, -0.9], "kbWeight": 0.9, "hf": [0.42, -0.1, -0.1], "look": [1, 0.0, 0.15]},
     ], feat("barrelsInRide", 2, "Get barreled twice on one wave"), loop=True, mirror=False)

# ---------------------------------------------------------------- longboard (feet walk the deck; preview only)
standard("longboard", "Classic Trim", 2.0, loop=True)
move("lb_cross_step", "longboard", "Cross-Step", "uncommon",
     "Walks to the nose one foot over the other, then back to the tail.", 3.2, [
         {"u": 0.0, "fa": [0.23, -0.03], "ba": [-0.27, 0.0], "comp": -0.1},
         {"u": 0.2, "fa": [0.23, -0.05], "ba": [0.36, 0.06], "comp": -0.05, "hf": [0.3, 0.3, 0.05], "hb": [-0.2, 0.3, 0.05]},
         {"u": 0.4, "fa": [0.48, -0.03], "ba": [0.36, 0.05], "comp": -0.1, "hipShift": [0.1, 0], "spine": [0.1, -0.1, 0.99]},
         {"u": 0.6, "fa": [0.48, -0.03], "ba": [0.36, 0.05], "comp": -0.1, "hipShift": [0.1, 0]},
         {"u": 0.8, "fa": [0.12, -0.05], "ba": [0.36, 0.06], "comp": -0.05},
         {"u": 1.0, "fa": [0.23, -0.03], "ba": [-0.27, 0.0], "comp": -0.1},
     ], count("board.longboard", 5, "Ride 5 waves on a longboard"), loop=True, boards=["longboard"])
move("lb_hang_five", "longboard", "Hang Five", "rare",
     "Front toes curled over the nose, back foot planted behind, arms out soft.", 2.4, [
         {"u": 0.0, "fa": [0.5, 0.0], "ba": [0.28, 0.0], "comp": -0.15, "hipShift": [0.14, 0], "spine": [-0.1, -0.15, 0.98],
          "spineWeight": 1, "hf": [0.2, 0.35, 0.05], "hb": [-0.2, 0.35, 0.02]},
         {"u": 0.5, "fa": [0.52, 0.0], "ba": [0.3, 0.0], "comp": -0.12, "hipShift": [0.15, 0], "spine": [-0.12, -0.18, 0.98],
          "spineWeight": 1, "hf": [0.22, 0.36, 0.08], "hb": [-0.18, 0.36, 0.05]},
     ], count("board.longboard", 15, "Ride 15 waves on a longboard"), loop=True, boards=["longboard"])
move("lb_drop_knee", "longboard", "Drop Knee", "epic",
     "Back knee drops behind the front heel, the whole body sinks and swings the board round.", 2.0, [
         {"u": 0.0, "fa": [0.2, 0.0], "ba": [-0.28, 0.0]},
         {"u": 0.4, "fa": [0.2, 0.0], "ba": [-0.28, 0.0], "comp": 0.5, "hipShift": [0.04, 0.02], "kb": [0.2, 0.3, -0.95],
          "kbWeight": 1, "spine": [0.05, 0.2, 0.98], "hf": [0.3, 0.3, 0.1], "hb": [-0.3, 0.25, 0.0]},
         {"u": 0.7, "fa": [0.2, 0.0], "ba": [-0.28, 0.0], "comp": 0.48, "hipShift": [0.04, 0.02], "kb": [0.2, 0.3, -0.95],
          "kbWeight": 1, "hf": [0.25, 0.4, 0.2], "hb": [-0.3, 0.3, 0.05]},
     ], feat("longboardScore", 8000, "Score 8.0+ on a longboard"), loop=True, boards=["longboard"])

# ---------------------------------------------------------------- takeoffs (the settle after the pop; preview only)
standard("takeoff", "Clean Pop", 0.9)
move("tk_late_drop", "takeoff", "Late Drop Crouch", "uncommon",
     "Lands the pop in a deep crouch, both hands near the rails, braced for the drop.", 0.9, [
         {"u": 0.15, "comp": 0.45, "spine": [0.35, 0.35, 0.87], "hf": [0.2, 0.3, -0.25], "hb": [-0.2, 0.3, -0.25],
          "kb": [0.5, 0.85, -0.15], "kbWeight": 0.6},
         {"u": 0.7, "comp": 0.3, "spine": [0.2, 0.3, 0.93]},
     ], count("rides", 10, "Ride 10 waves"), ease=(0.0, 0.3))
move("tk_casual", "takeoff", "Casual Stand", "rare",
     "Pops straight up tall and relaxed, like the wave is a walk in the park.", 0.9, [
         {"u": 0.2, "comp": -0.2, "spine": [-0.05, -0.1, 0.99], "spineWeight": 1, "hf": [0.1, 0.2, -0.22],
          "hb": [-0.12, 0.2, -0.24], "look": [0.9, 0.4, 0.1]},
     ], feat("streak", 5, "Reach a x5 streak"), ease=(0.0, 0.3))

# ---------------------------------------------------------------- celebrations (riding out; preview only)
standard("celebration", "Fist Pump", 1.4)
move("cel_shaka", "celebration", "Double Shaka", "common",
     "Stands tall riding out, both hands up in shakas.", 1.4, [
         {"u": 0.3, "comp": -0.2, "spine": [-0.05, 0.0, 1.0], "hf": [0.15, 0.25, 0.42], "hb": [-0.15, 0.25, 0.42],
          "look": [0.8, 0.6, 0.1]},
         {"u": 0.7, "comp": -0.22, "spine": [-0.05, 0.0, 1.0], "hf": [0.18, 0.22, 0.45], "hb": [-0.12, 0.22, 0.45]},
     ], count("completed", 10, "Finish 10 rides"))
move("cel_sky_point", "celebration", "Point to the Sky", "rare",
     "Leans back with both arms pointing straight up.", 1.4, [
         {"u": 0.4, "comp": -0.15, "hipShift": [-0.03, -0.04], "spine": [-0.15, -0.3, 0.94], "spineWeight": 1,
          "hf": [0.05, 0.0, 0.62], "hb": [-0.05, 0.05, 0.62], "look": [0.4, 0.2, 0.9]},
     ], feat("score", 8000, "Score 8.0 or better on a wave"))
move("cel_bow", "celebration", "Take a Bow", "epic",
     "A deep, formal bow to the beach, one arm across the waist.", 1.6, [
         {"u": 0.45, "comp": 0.1, "hipShift": [-0.04, 0.0], "spine": [0.25, 0.75, 0.62], "spineWeight": 1,
          "hf": [0.05, 0.14, 0.02], "hb": [-0.3, -0.1, 0.25], "look": [0.2, 0.6, -0.8]},
     ], feat("score", 9000, "Score 9.0 or better on a wave"))
move("cel_air_guitar", "celebration", "Air Guitar", "legendary",
     "Knees bent, head banging, strumming a solo all the way to the sand.", 1.2, [
         {"u": 0.2, "comp": 0.25, "hipShift": [0.0, 0.04], "spine": [0.15, 0.3, 0.94], "hf": [0.18, 0.22, 0.05],
          "hb": [-0.05, 0.2, -0.05], "look": [0.6, 0.3, -0.5]},
         {"u": 0.5, "comp": 0.3, "hipShift": [0.0, 0.05], "spine": [0.0, 0.15, 0.99], "hf": [0.2, 0.25, 0.12],
          "hb": [-0.02, 0.24, 0.05], "look": [0.6, 0.2, 0.5]},
         {"u": 0.8, "comp": 0.25, "spine": [0.15, 0.3, 0.94], "look": [0.6, 0.3, -0.5]},
     ], feat("streak", 10, "Reach a x10 streak"))

# ---------------------------------------------------------------- kickouts (the last beat before leaving; preview only)
standard("kickout", "Step Off", 0.8)
move("ko_arch", "kickout", "Arch Out", "uncommon",
     "Arches back over the tail with arms spread wide as the board climbs out.", 0.8, [
         {"u": 0.6, "comp": -0.15, "hipShift": [-0.08, -0.03], "spine": [-0.35, -0.2, 0.92], "spineWeight": 1,
          "hf": [0.2, 0.42, 0.25], "hb": [-0.32, 0.38, 0.25], "look": [0.3, 0.3, 0.9]},
     ], count("kickouts", 5, "Kick out of 5 waves"))
move("ko_flick", "kickout", "Flick Over", "rare",
     "Snaps low over the top, then flicks the board over the back of the wave.", 0.8, [
         {"u": 0.3, "comp": 0.4, "spine": [0.3, 0.4, 0.87], "hf": [0.3, 0.2, -0.1]},
         {"u": 0.7, "comp": -0.05, "hipShift": [-0.05, -0.05], "spine": [-0.1, -0.35, 0.93], "hb": [-0.3, -0.1, 0.4],
          "swAdd": 35},
     ], count("kickouts", 15, "Kick out of 15 waves"))

# ---------------------------------------------------------------- wipeouts
standard("wipeout", "Over the Falls", 0.6)
move("wo_flail", "wipeout", "Windmill Flail", "common",
     "Arms windmilling and hips thrown sideways as the board shoots out.", 0.6, [
         {"u": 0.2, "comp": -0.1, "hipShift": [-0.05, -0.08], "spine": [-0.3, -0.5, 0.81], "spineWeight": 1,
          "hf": [0.1, 0.3, 0.5], "hb": [-0.4, -0.2, 0.3], "swAdd": 40},
         {"u": 0.6, "comp": 0.0, "hipShift": [-0.06, -0.1], "spine": [-0.4, -0.6, 0.7], "spineWeight": 1,
          "hf": [0.3, -0.3, 0.4], "hb": [-0.2, 0.4, 0.5], "swAdd": -30},
     ], count("wipeouts", 5, "Wipe out 5 times"), ease=(0.05, 0.05))
move("wo_starfish", "wipeout", "Starfish", "uncommon",
     "Flung straight back, every limb spread wide.", 0.6, [
         {"u": 0.4, "comp": -0.25, "hipShift": [-0.06, -0.08], "spine": [-0.2, -0.75, 0.63], "spineWeight": 1,
          "hf": [0.35, -0.2, 0.45], "hb": [-0.4, -0.2, 0.45], "look": [0, -0.3, 1]},
     ], count("wipeouts", 15, "Wipe out 15 times"), ease=(0.05, 0.05))
move("wo_cannonball", "wipeout", "Cannonball", "rare",
     "Gives up gracefully: tucks into a ball and waits for the water.", 0.6, [
         {"u": 0.35, "comp": 0.55, "hipDrop": -0.06, "spine": [0.5, 0.45, 0.74], "spineWeight": 1,
          "hf": [0.12, 0.15, -0.05], "hb": [0.0, 0.18, -0.05], "kb": [0.6, 0.8, 0.0], "kbWeight": 0.8,
          "look": [0.3, 0.3, -0.9]},
     ], feat("wipeoutsInSession", 3, "Wipe out 3 times in one session (it happens)"), ease=(0.05, 0.05))


# ---------------------------------------------------------------- studio interop tests (Created Good rig -> game rig)
# The keys come from data/studio_clips/<clip>.json at load time (SurfRide StudioClip.swift); see
# tools/studio-interop/CONTRACT.md. Hand-keyed originals made on the studio's own mannequin and solver.
move("studio_bottom_turn", "bottom_turn", "Studio Drive Turn", "rare",
     "Made on the Created Good studio rig: a deep, reaching drive off the bottom.", 1.0, [],
     count("maneuvers.bottom_turn", 30, "Land 30 bottom turns"), clip="cg_bottom_turn_fs", ease=(0.1, 0.15))
move("studio_snap_fs", "top_turn_fs", "Studio Whip Snap", "rare",
     "Made on the Created Good studio rig: extend, whip the shoulders past the tail, regather.", 0.8, [],
     count("maneuvers.top_turn", 40, "Land 40 top turns"), clip="cg_snap_fs", mirror=False, ease=(0.1, 0.15))
move("studio_grab_air", "air", "Studio Tuck Grab", "epic",
     "Made on the Created Good studio rig: knees up, back hand to the rail, spot the landing.", 1.0, [],
     count("maneuvers.air", 15, "Land 15 airs"), clip="cg_grab_air_fs", ease=(0.15, 0.2))


def main():
    out = {
        "_comment": ("Surf Style animation library (owner brief 2026-12-10). Authored by tools/surf-style/library.py; "
                     "do not edit by hand. Moves are cosmetic: the rules (FreeSim) never read this file, so no move "
                     "changes speed, line, timing or score. Moves are earned through play, never sold."),
        "version": 1,
        "performanceIdentical": True,
        "space": "rig stance space: x nose, y toes (toward the wave on frontside), z up off the deck; body heights",
        "rarities": RARITIES,
        "slots": [{"id": s, "name": n, "blurb": b, "status": st} for s, n, b, st in SLOTS],
        "metrics": {
            "rides": "waves ridden (any outcome)", "completed": "rides finished without a fall",
            "kickouts": "intentional exits", "wipeouts": "falls",
            "maneuvers.<family>": "maneuvers landed by family (RideReport.maneuvers keys)",
            "barrels": "barrels ridden", "board.<class>": "waves ridden on that board class",
            "score": "one wave's score, milli (10.0 = 10000)", "maneuversInRide": "maneuvers landed on one wave",
            "barrelsInRide": "barrels on one wave", "maneuverScore.<family>": "one wave's score when it had that family",
            "longboardScore": "one wave's score on a longboard", "streak": "Free Surf streak step reached",
            "wipeoutsInSession": "falls in one session",
        },
        "moves": MOVES,
    }
    path = os.path.join(ROOT, "data", "surf_style.json")
    with open(path, "w") as f:
        json.dump(out, f, indent=1)
        f.write("\n")
    print(len(MOVES), "moves ->", path)


if __name__ == "__main__":
    main()
