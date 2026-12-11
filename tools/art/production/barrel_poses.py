"""Barrel stance pose data (owner brief 2026-12-08, "Authentic Barrel Riding Biomechanics").

Writes art/production/anim/barrel_poses.json for the Swift rider (game/SurfCore/Sources/SurfRide, RigPose), in the
format agreed with WS01:
  * rig1 stance space: x toward the nose, y toward the toes (the side the rider faces), z up off the deck; units of
    body height; regular foot (goofy = WS01's mirror). Board attitude (th/pi/ro) is NOT authored: physics owns it.
  * Each entry is a target the procedural pose (v5 buildPose) blends toward, with weights, not an absolute pose.
  * Keys: side FS|BS x phase (9 steps) x clearance open|tight. WS01 blends open<->tight by the clearance ratio
    (room under the lip / body height) and steps phases from wave geometry, not timers.
  * headTop (body heights) is computed here with the same formula the game's clearance check uses
    (v5 headTop: P.z + normalize(sp).z * 0.3 + 0.175), so the drawn pose and the check agree.
Starting numbers are v5's (what Jack saw): pig dog kb -> [0.35, 0.55, -0.9], grab hb [0.02, 0.17, 0.06],
hips -0.04 * comp; frontside drag hb = P + [-0.12, 0.34, -0.26], hf = P + [0.36, 0.1, 0.06].

Biomechanics (from backside/frontside tube-riding technique as coached and seen in footage):
  Backside (back to the wave; heels on the face side, y < 0):
    - pig dog: deep hip and knee compression, rear knee tucked in toward the front foot and dropped toward the deck;
    - the trailing hand grabs the OUTSIDE (toe-side) rail beside the front foot to lock the heel-side rail in;
    - the whole body leans BACK INTO THE FACE across the board (spine tips toward -y, heels side), not toward the
      tail, so the silhouette follows the hollow under the pitching lip;
    - head turned over the front shoulder toward the exit; free (front) arm forward/low for balance.
  Frontside (chest to the wave; toes on the face side, y > 0):
    - compact knee and hip compression, chest open to the face, toe-side rail engaged;
    - leading arm forward toward the exit, trailing hand free or dragging on the face to stall;
    - eyes on the exit; tight barrels fold the waist more and bring the arms in.
Open barrels allow a relaxed, taller stance; tight barrels need deeper compression, more lean and compact arms.
If the tight pose's headTop is still above the room under the lip, the lip contacts the rider (wipeout risk):
the rider is never scaled and the barrel never stretched.
"""
import json
import math
import os

import numpy as np
from PIL import Image, ImageDraw

import lib

FOOT_Z = 0.035      # ankle height above the deck (v5)
REGULAR_NOTE = 'regular foot; goofy = mirror (WS01)'


def nrm(v):
    v = np.asarray(v, float)
    return (v / (np.linalg.norm(v) or 1)).tolist()


def base_hip_z(comp):
    """v5: P = mid + dirHip * hipD with hipD = 0.44 - 0.27 * comp and dirHip ~ up on a flat deck."""
    return FOOT_Z + 0.44 - 0.27 * comp


def head_top(comp, hip_drop, spine):
    return base_hip_z(comp) + hip_drop + nrm(spine)[2] * 0.3 + 0.175


def entry(comp, hip_drop, hip_shift, spine, spine_w, kb=None, kb_w=0.0, kf=None, hb=None, hb_frame='hip', hb_w=0.0,
          hf=None, hf_w=0.0, look=(1, 0, 0.03), sw=0, hy=0, rail=None, drag=False, grab=False, note=''):
    e = {'comp': comp, 'hipDrop': hip_drop, 'hipShift': list(hip_shift), 'spine': [round(v, 3) for v in nrm(spine)],
         'spineWeight': spine_w}
    if kb is not None:
        e['kb'] = list(kb); e['kbWeight'] = kb_w
    if kf is not None:
        e['kf'] = list(kf)
    if hb is not None:
        e['hb'] = list(hb); e['hbFrame'] = hb_frame; e['hbWeight'] = hb_w
    if hf is not None:
        e['hf'] = list(hf); e['hfFrame'] = 'hip'; e['hfWeight'] = hf_w
    e['look'] = [round(v, 3) for v in nrm(look)]
    e['swDeg'] = sw
    e['hyDeg'] = hy
    if rail:
        e['rail'] = rail
    e['handDrag'] = drag
    e['railGrab'] = grab
    e['headTop'] = round(head_top(comp, hip_drop, spine), 3)
    if note:
        e['note'] = note
    return e


PHASES = ['approach', 'compress', 'engage', 'grab', 'lean', 'hold', 'release', 'extend', 'exit']
TRIGGERS = {
    'approach': 'a pitching section ahead will cover the rider within ~1.2 s (lip x ahead, lip tip height known)',
    'compress': 'time to cover < 0.5 s or the predicted room under the lip < open headTop',
    'engage': 'compression reached; load the face-side rail (BS heel rail, FS toe rail) to hold the high line',
    'grab': 'BS: trailing hand reaches the outside (toe) rail; FS: trailing hand readies for a drag (no grab)',
    'lean': 'covered: lean across the board into the face so the silhouette follows the hollow',
    'hold': 'covered and stable: adjust continuously by clearance ratio, speed and depth (drag = stall, pump = go)',
    'release': 'exit within ~0.4 s or the lip ahead lifts (room grows): let go of the rail',
    'extend': 'clear of the lip tip: rise out of the crouch',
    'exit': 'uncovered: back to the normal riding pose (blend weight -> 0)',
}


def backside():
    """Back to the wave. Face side = heels = -y. Outside rail = toe side, y ~ +0.17 beside the front foot (x ~ 0)."""
    B = {}
    lk = (1, -0.2, 0.05)   # over the front shoulder, toward the exit
    B['approach'] = {
        'open': entry(0.45, -0.0, (0, -0.01), (0.10, -0.06, 1), 0.3, look=lk, sw=-30, hy=-12, rail='heel'),
        'tight': entry(0.55, -0.01, (0, -0.02), (0.14, -0.10, 1), 0.4, look=lk, sw=-32, hy=-12, rail='heel'),
    }
    B['compress'] = {
        'open': entry(0.68, -0.02, (0, -0.03), (0.2, -0.16, 0.93), 0.55, kb=(0.15, 0.75, -0.3), kb_w=0.45, look=lk, sw=-28, rail='heel'),
        'tight': entry(0.82, -0.03, (0, -0.04), (0.24, -0.22, 0.85), 0.6, kb=(0.25, 0.65, -0.6), kb_w=0.6, look=lk, sw=-26, rail='heel'),
    }
    B['engage'] = {
        'open': entry(0.72, -0.025, (0, -0.04), (0.2, -0.22, 0.9), 0.65, kb=(0.25, 0.65, -0.55), kb_w=0.6, look=lk, sw=-24, rail='heel'),
        'tight': entry(0.9, -0.035, (0, -0.05), (0.26, -0.28, 0.78), 0.7, kb=(0.32, 0.58, -0.8), kb_w=0.75, look=lk, sw=-22, rail='heel'),
    }
    # The default backside barrel is a rail grab (decision): rear knee bent but up off the deck. The pig dog (knee to
    # the deck) is only the tight end, when the lip forces it.
    RAIL_GRAB_KB = (0.2, 0.75, -0.3)
    grab = (0.02, 0.17, 0.06)   # deck point on the outside (toe) rail beside the front foot (v5)
    B['grab'] = {
        'open': entry(0.72, -0.03, (0, -0.05), (0.22, -0.24, 0.88), 0.75, kb=RAIL_GRAB_KB, kb_w=0.5, hb=grab, hb_frame='deck', hb_w=0.9,
                      hf=(0.34, -0.12, 0.10), hf_w=0.5, look=lk, sw=-18, hy=-6, rail='heel', grab=True),
        'tight': entry(0.95, -0.04, (0, -0.06), (0.3, -0.32, 0.72), 0.8, kb=(0.35, 0.55, -0.9), kb_w=0.85, hb=grab, hb_frame='deck', hb_w=1.0,
                       hf=(0.32, -0.16, 0.04), hf_w=0.6, look=lk, sw=-16, hy=-6, rail='heel', grab=True),
    }
    # lean: the defining move. Spine tips toward the face (-y) and down; hips go heel-side and low.
    B['lean'] = {
        'open': entry(0.76, -0.035, (0, -0.07), (0.22, -0.38, 0.86), 0.9, kb=RAIL_GRAB_KB, kb_w=0.55, hb=grab, hb_frame='deck', hb_w=1.0,
                      hf=(0.36, -0.22, 0.12), hf_w=0.6, look=lk, sw=-14, hy=-4, rail='heel', grab=True,
                      note='rail grab (default, 2026-12-10): rear knee stays up, trailing hand on the outside rail, lean into the face'),
        'tight': entry(1.0, -0.04, (0, -0.09), (0.30, -0.48, 0.60), 0.95, kb=(0.35, 0.55, -0.9), kb_w=0.9, hb=grab, hb_frame='deck', hb_w=1.0,
                       hf=(0.30, -0.20, 0.0), hf_w=0.7, look=lk, sw=-12, hy=-4, rail='heel', grab=True,
                       note='full pig dog: hips on the heels near the deck, back and shoulders laid into the curve'),
    }
    B['hold'] = {k: dict(v, adjust={'byClearance': 'blend open<->tight by ratio', 'bySpeed': 'too deep -> pump with the free arm; too fast -> drag free hand on the face (hf -> P+[-0.05,-0.30,-0.18])',
                                    'byLip': 'lip lower ahead -> add lean (spine y -0.08) before more compression'})
                 for k, v in B['lean'].items()}
    B['release'] = {
        'open': entry(0.6, -0.02, (0, -0.04), (0.16, -0.18, 0.95), 0.6, kb=(0.2, 0.7, -0.4), kb_w=0.5, hb=(-0.24, 0.14, 0.02), hb_w=0.5,
                      hf=(0.38, -0.1, 0.12), hf_w=0.5, look=lk, sw=-22, rail='heel'),
        'tight': entry(0.85, -0.03, (0, -0.06), (0.24, -0.3, 0.8), 0.75, kb=(0.28, 0.62, -0.6), kb_w=0.6, hb=(-0.2, 0.14, 0.0), hb_w=0.5,
                       hf=(0.36, -0.14, 0.06), hf_w=0.5, look=lk, sw=-20, rail='heel'),
    }
    B['extend'] = {
        'open': entry(0.4, 0.0, (0, -0.01), (0.08, -0.06, 1), 0.4, kb=(-0.1, 0.9, 0.1), kb_w=0.3, look=lk, sw=-28, rail='heel'),
        'tight': entry(0.5, 0.0, (0, -0.02), (0.1, -0.1, 1), 0.4, kb=(0.0, 0.85, 0.0), kb_w=0.3, look=lk, sw=-28, rail='heel'),
    }
    B['exit'] = {
        'open': entry(0.35, 0.0, (0, 0), (0.06, 0.0, 1), 0.0, look=(1, -0.1, 0.05), sw=-34, hy=-14),
        'tight': entry(0.35, 0.0, (0, 0), (0.06, 0.0, 1), 0.0, look=(1, -0.1, 0.05), sw=-34, hy=-14),
    }
    return B


def frontside():
    """Chest to the wave. Face side = toes = +y. Trailing hand drags on the face (optional), lead arm to the exit."""
    F = {}
    lk = (1, 0.1, 0.05)
    drag = (-0.12, 0.34, -0.26)          # v5 frontside drag (hip-relative)
    lead = (0.36, 0.1, 0.06)             # v5 lead hand (hip-relative)
    F['approach'] = {
        'open': entry(0.45, 0.0, (0, 0.01), (0.12, 0.10, 1), 0.3, hf=lead, hf_w=0.3, look=lk, sw=-18, hy=-6, rail='toe'),
        'tight': entry(0.55, 0.0, (0, 0.02), (0.16, 0.14, 1), 0.4, hf=lead, hf_w=0.4, look=lk, sw=-18, hy=-6, rail='toe'),
    }
    F['compress'] = {
        'open': entry(0.68, 0.0, (0, 0.02), (0.22, 0.2, 0.93), 0.55, kb=(0.2, 0.9, -0.1), kb_w=0.35, hf=lead, hf_w=0.5, look=lk, sw=-16, rail='toe'),
        'tight': entry(0.8, -0.01, (0, 0.03), (0.28, 0.28, 0.85), 0.6, kb=(0.3, 0.85, -0.2), kb_w=0.4, hf=(0.32, 0.08, 0.02), hf_w=0.6, look=lk, sw=-14, rail='toe'),
    }
    F['engage'] = {
        'open': entry(0.72, 0.0, (0, 0.03), (0.22, 0.24, 0.91), 0.65, kb=(0.25, 0.85, -0.15), kb_w=0.45, hf=lead, hf_w=0.6, look=lk, sw=-14, rail='toe'),
        'tight': entry(0.88, -0.01, (0, 0.04), (0.3, 0.34, 0.8), 0.7, kb=(0.32, 0.8, -0.25), kb_w=0.5, hf=(0.3, 0.06, 0.0), hf_w=0.7, look=lk, sw=-12, rail='toe'),
    }
    F['grab'] = {   # frontside has no rail grab: trailing hand readies to drag
        'open': entry(0.72, 0.0, (0, 0.03), (0.22, 0.26, 0.91), 0.7, kb=(0.25, 0.85, -0.15), kb_w=0.45, hb=(-0.16, 0.26, -0.12), hb_w=0.5,
                      hf=lead, hf_w=0.6, look=lk, sw=-12, rail='toe', note='no grab frontside; trailing hand drops toward the face'),
        'tight': entry(0.9, -0.01, (0, 0.04), (0.3, 0.36, 0.78), 0.75, kb=(0.32, 0.8, -0.25), kb_w=0.5, hb=(-0.14, 0.3, -0.18), hb_w=0.6,
                       hf=(0.3, 0.06, 0.0), hf_w=0.7, look=lk, sw=-10, rail='toe'),
    }
    F['lean'] = {
        'open': entry(0.76, -0.01, (0, 0.04), (0.24, 0.3, 0.88), 0.85, kb=(0.26, 0.85, -0.16), kb_w=0.5, hb=drag, hb_w=0.75,
                      hf=lead, hf_w=0.7, look=lk, sw=-10, rail='toe', drag=True,
                      note='knees compressed, torso stable, chest open to the face, trailing hand trailing in the face '
                           '(Jack 2026-12-10 barrel overhaul: frontside hand drag by default; QA 2026-12-11: open tubes still need a real crouch)'),
        'tight': entry(0.95, -0.015, (0, 0.06), (0.35, 0.45, 0.55), 0.95, kb=(0.35, 0.8, -0.3), kb_w=0.6, hb=drag, hb_w=0.9,
                       hf=(0.28, 0.05, -0.02), hf_w=0.8, look=lk, sw=-8, rail='toe', drag=True,
                       note='tight: folded at the waist toward the face, arms in, trailing hand on the face'),
    }
    F['hold'] = {k: dict(v, adjust={'byClearance': 'blend open<->tight by ratio', 'bySpeed': 'too fast -> handDrag on (hb -> drag point, weight 1); too deep -> hb off the face, pump',
                                    'byLip': 'lip lower ahead -> fold more at the waist toward the face'})
                 for k, v in F['lean'].items()}
    F['release'] = {
        'open': entry(0.55, 0.0, (0, 0.02), (0.16, 0.16, 0.96), 0.6, hb=(-0.24, 0.18, 0.02), hb_w=0.5, hf=lead, hf_w=0.5, look=lk, sw=-14, rail='toe'),
        'tight': entry(0.8, -0.01, (0, 0.03), (0.26, 0.28, 0.85), 0.7, hb=(-0.22, 0.2, 0.0), hb_w=0.5, hf=lead, hf_w=0.5, look=lk, sw=-12, rail='toe'),
    }
    F['extend'] = {
        'open': entry(0.4, 0.0, (0, 0.01), (0.08, 0.08, 1), 0.4, hf=lead, hf_w=0.3, look=lk, sw=-20, rail='toe'),
        'tight': entry(0.5, 0.0, (0, 0.01), (0.1, 0.1, 1), 0.4, hf=lead, hf_w=0.3, look=lk, sw=-20, rail='toe'),
    }
    F['exit'] = {
        'open': entry(0.35, 0.0, (0, 0), (0.06, 0.12, 1), 0.0, look=(1, 0.35, 0.05), sw=-20, hy=-8),
        'tight': entry(0.35, 0.0, (0, 0), (0.06, 0.12, 1), 0.0, look=(1, 0.35, 0.05), sw=-20, hy=-8),
    }
    return F


# Style offsets: body expression only. They never change the tight pose (no style fits a smaller barrel), and they
# only touch arms, gaze and how tall the open stance is. tubePosture from data/riding_styles.json (v5).
STYLE_POSTURE = {'fundamentals': 'compact', 'groundswell': 'tall', 'low_pro': 'compact', 'heavy_rail': 'drag',
                 'long_line': 'tall', 'fly_line': 'compact', 'drift': 'drag', 'heat_mode': 'compact', 'pit_rat': 'drag'}
POSTURE_OFFSETS = {
    'compact': {'note': 'default: arms close, centred'},
    'tall': {'open': {'comp': -0.06, 'spineAdd': [0, 0, 0.08], 'hfAdd': [0.04, 0, 0.06]},
             'note': 'stands taller when there is room (open only); same tight fit'},
    'drag': {'open': {'FS': {'handDrag': True, 'hbWeight': 0.8}, 'BS': {'hfAdd': [-0.05, -0.12, -0.12]}},
             'note': 'FS drags the trailing hand on the face even when open; BS trails the free hand toward the face'},
}


def validate(data):
    """Checks: tight fits lower than open; every style shares the tight headTop; BS leans into the face (-y),
    FS into the face (+y); BS grab hand on the toe rail."""
    errs = []
    for side, S in data['sides'].items():
        for ph in PHASES:
            o, t = S[ph]['open'], S[ph]['tight']
            if t['headTop'] > o['headTop'] + 1e-6:
                errs.append(f'{side}/{ph}: tight headTop {t["headTop"]} > open {o["headTop"]}')
            if ph in ('lean', 'hold'):
                y = t['spine'][1]
                if side == 'BS' and y >= 0:
                    errs.append(f'BS/{ph}: spine must lean to the face (-y)')
                if side == 'FS' and y <= 0:
                    errs.append(f'FS/{ph}: spine must lean to the face (+y)')
            if side == 'BS' and ph in ('grab', 'lean', 'hold'):
                for c in ('open', 'tight'):
                    if not S[ph][c].get('railGrab') or S[ph][c]['hb'][1] <= 0:
                        errs.append(f'BS/{ph}/{c}: trailing hand must hold the outside (toe, +y) rail')
    return errs


def diagram(data, path):
    """Cross-section looking down the line (y-z plane, toes to the right for FS... drawn as wave-relative):
    the wave face on the left, the lip arc over the rider, the body built from the entry for open and tight."""
    W, H = 760, 300
    im = Image.new('RGB', (W, H), (11, 36, 72))
    d = ImageDraw.Draw(im)
    s = 150
    for col, (side, label) in enumerate((('BS', 'Backside pig dog (rail grab, lean into the face)'), ('FS', 'Frontside (chest to the face)'))):
        for row, clr in enumerate(('open', 'tight')):
            e = data['sides'][side]['hold'][clr]
            ox = 30 + col * 380 + row * 180
            oy = H - 40
            # face side drawn to the LEFT in both: map body y to screen x with sign so the face is left
            sgn = 1 if side == 'BS' else -1     # BS face = -y -> left ; FS face = +y -> left
            def X(y):
                return ox + 90 + sgn * y * s
            def Y(z):
                return oy - z * s
            # wave: face curve + lip arc sized to the headTop (+ margin)
            ht = e['headTop']
            room = ht + 0.06
            pts = []
            for k in range(41):
                a = math.pi * (k / 40)
                pts.append((ox + 90 - 0.55 * s * math.cos(a) - 0.25 * s, oy - room * s * math.sin(a) * 1.0))
            d.line(pts, fill=(99, 214, 192), width=3)
            d.line([(ox, oy), (ox + 175, oy)], fill=(152, 220, 224), width=2)
            # body: hips, spine to head
            hz = base_hip_z(e['comp']) + e['hipDrop']
            hy = e['hipShift'][1]
            sp = e['spine']
            neck = (hy + sp[1] * 0.3, hz + sp[2] * 0.3)
            head = (neck[0] + sp[1] * 0.09, neck[1] + 0.1 + 0.0)
            d.line([(X(0.0), Y(FOOT_Z)), (X(hy), Y(hz))], fill=(242, 197, 138), width=5)
            d.line([(X(hy), Y(hz)), (X(neck[0]), Y(neck[1]))], fill=(255, 93, 122), width=7)
            d.ellipse([X(head[0]) - 11, Y(head[1]) - 11, X(head[0]) + 11, Y(head[1]) + 11], fill=(242, 197, 138))
            d.line([(X(-0.3), Y(ht)), (X(0.3), Y(ht))], fill=(252, 210, 101), width=1)
            if e.get('railGrab'):
                gx, gz = e['hb'][1], e['hb'][2]
                d.line([(X(neck[0]), Y(neck[1] - 0.05)), (X(gx), Y(gz))], fill=(242, 197, 138), width=3)
                d.ellipse([X(gx) - 4, Y(gz) - 4, X(gx) + 4, Y(gz) + 4], fill=(252, 210, 101))
            d.line([(X(-0.2), Y(0.0)), (X(0.2), Y(0.0))], fill=(247, 239, 226), width=4)
            d.text((ox, 8 + row * 0), f'{side} {clr}: head {ht:.2f} bh', fill=(255, 255, 255))
        d.text((30 + col * 380, H - 18), label, fill=(191, 243, 224))
    im.save(path)


def build():
    data = {
        'version': 2,
        'note': 'Barrel stance targets for the Swift rider (RigPose). ' + __doc__.split('\n\n')[0],
        'space': {'axes': 'x nose, y toes (side the rider faces), z up off the deck', 'units': 'body heights',
                  'stance': REGULAR_NOTE, 'boardAttitude': 'not authored (physics)'},
        'fields': {
            'comp': 'target compression 0..1 (v5: hipD = 0.44 - 0.27 * comp)',
            'hipDrop': 'extra hip height offset (z)', 'hipShift': 'hip offset [x, y]; y<0 = heel side',
            'spine': 'target spine direction (normalised); blend with spineWeight',
            'kb': 'rear-knee target (rig space) with kbWeight; pig dog = rear knee in toward the front foot and down to the deck',
            'kf': 'front-knee hint', 'hb': 'trailing-hand target; hbFrame deck = absolute deck point (rail grab), hip = relative to P',
            'hf': 'free/leading-hand target relative to P', 'look': 'gaze direction (toward the exit)',
            'swDeg': 'shoulder yaw', 'hyDeg': 'hip yaw', 'rail': 'which rail is engaged (heel/toe), a hint for the animator; physics sets roll',
            'handDrag': 'trailing hand dragging on the face', 'railGrab': 'trailing hand holding the outside rail',
            'headTop': 'top of the head above the deck in body heights for this entry (same formula as the clearance check)',
        },
        'blend': {'clearanceRatio': 'r = room under the lip / body height; w_tight = clamp((open.headTop + 0.05 - r) / '
                                     '(open.headTop - tight.headTop), 0, 1)',
                  'fit': 'if r < tight.headTop + 0.02 the rider cannot fit: lip contact (barrel_lip_hit) and wipeout risk; '
                         'never scale the rider or widen the tube',
                  'phases': 'ease between consecutive phase targets over ~0.12-0.2 s of real time as geometry advances'},
        'phases': PHASES, 'triggers': TRIGGERS,
        'sides': {'BS': backside(), 'FS': frontside()},
        'styles': {'posture': STYLE_POSTURE, 'offsets': POSTURE_OFFSETS,
                   'rule': 'styles change expression only; tight entries are identical for every style'},
        'minFit': {},
    }
    for side in ('BS', 'FS'):
        data['minFit'][side] = data['sides'][side]['hold']['tight']['headTop']
    errs = validate(data)
    if errs:
        raise SystemExit('barrel pose validation failed:\n' + '\n'.join(errs))
    os.makedirs(os.path.join(lib.OUT, 'anim'), exist_ok=True)
    json.dump(data, open(os.path.join(lib.OUT, 'anim', 'barrel_poses.json'), 'w'), indent=1)
    diagram(data, os.path.join(lib.OUT, 'anim', 'barrel_poses_section.png'))
    lib.register(id='anim/barrel_poses', kind='data', path='anim/barrel_poses.json',
                 use='Barrel stance targets (FS/BS x 9 phases x open/tight) for the Swift rider; see file "blend"')
    lib.register(id='anim/barrel_poses_section', kind='review', path='anim/barrel_poses_section.png',
                 use='Review diagram: hold pose cross-sections, open vs tight, BS vs FS')
    return data
