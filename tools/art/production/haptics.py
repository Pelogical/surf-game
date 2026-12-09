"""Core Haptics patterns (.ahap) for SURF.EXE.

Rules from the owner's decisions: turn haptics fire at the END of a turn (the release), harder for bigger tricks, with
a small camera kick; the barrel gets very strong haptics; feel = whip, pause, drive. Patterns are short and
self-contained; the app scales intensity by a per-event power value through a dynamic HapticIntensityControl
parameter (see haptics.json "scaling"), so one file serves every tier.
"""
import json
import os

import lib

OUT = os.path.join(lib.OUT, 'haptics')


def tr(t, i, s):
    return {'Event': {'Time': round(t, 4), 'EventType': 'HapticTransient',
                      'EventParameters': [{'ParameterID': 'HapticIntensity', 'ParameterValue': round(i, 3)},
                                          {'ParameterID': 'HapticSharpness', 'ParameterValue': round(s, 3)}]}}


def cont(t, d, i, s, attack=0.0, release=0.0, decay=None, sustained=True):
    p = [{'ParameterID': 'HapticIntensity', 'ParameterValue': round(i, 3)},
         {'ParameterID': 'HapticSharpness', 'ParameterValue': round(s, 3)}]
    if attack:
        p.append({'ParameterID': 'AttackTime', 'ParameterValue': attack})
    if release:
        p.append({'ParameterID': 'ReleaseTime', 'ParameterValue': release})
    if decay is not None:
        p.append({'ParameterID': 'DecayTime', 'ParameterValue': decay})
    p.append({'ParameterID': 'Sustained', 'ParameterValue': 1.0 if sustained else 0.0})
    return {'Event': {'Time': round(t, 4), 'EventType': 'HapticContinuous', 'EventDuration': round(d, 4), 'EventParameters': p}}


def curve(pid, t, pts):
    return {'ParameterCurve': {'ParameterID': pid, 'Time': t,
                               'ParameterCurveControlPoints': [{'Time': round(a, 4), 'ParameterValue': round(b, 3)} for a, b in pts]}}


def pattern(events, meta):
    return {'Version': 1.0, 'Metadata': {'Project': 'SURF.EXE', 'Created': '2026-12-08', 'Description': meta}, 'Pattern': events}


def library():
    P = {}
    # ---- ride: turns (release = end of the turn). Tier 0..3: same shape, more weight and a longer drive tail.
    for tier, (i, s, tail) in enumerate(((0.45, 0.55, 0.06), (0.62, 0.5, 0.10), (0.8, 0.42, 0.16), (1.0, 0.35, 0.24))):
        ev = [tr(0, i, s), cont(0.01, tail, i * 0.55, s * 0.6, release=tail * 0.8, sustained=False)]
        if tier >= 2:
            ev.append(tr(0.06, i * 0.6, 0.25))
        P[f'turn_end_t{tier}'] = pattern(ev, f'Turn release, tier {tier}: the whip lands, then the drive')
    P['snap_hit'] = pattern([tr(0, 1.0, 0.85), cont(0.008, 0.09, 0.55, 0.7, release=0.08, sustained=False)],
                            'Snap / top turn: sharp crack at the lip')
    P['power_carve'] = pattern([cont(0, 0.32, 0.55, 0.25, attack=0.08, release=0.12), tr(0.3, 0.85, 0.35)],
                               'Power carve: rail load building, then release')
    P['pump'] = pattern([tr(0, 0.28, 0.2)], 'One pump (light, low)')
    # game feel pass (WS04): the hierarchy's quiet rungs
    P['rail_engage'] = pattern([cont(0, 0.1, 0.35, 0.15, attack=0.04, release=0.05, sustained=False)],
                               'A strong turn loads the rail (soft, low; only for powerful turns)')
    P['pump_on'] = pattern([tr(0, 0.35, 0.3), tr(0.09, 0.45, 0.35)], 'Pumping rhythm recognised (two soft beats)')
    P['momentum_up'] = pattern([cont(0, 0.18, 0.4, 0.45, attack=0.12, release=0.05, sustained=False), tr(0.17, 0.45, 0.6)],
                               'Momentum reserve passes a milestone (rising swell)')
    P['kick_out'] = pattern([tr(0, 0.4, 0.5), cont(0.02, 0.12, 0.25, 0.3, release=0.1, sustained=False)], 'Clean kick-out')
    P['popup'] = pattern([tr(0, 0.55, 0.4), tr(0.09, 0.8, 0.55)], 'Pop-up: hands then feet hit the deck')
    P['paddle_stroke'] = pattern([cont(0, 0.12, 0.22, 0.15, attack=0.03, release=0.08, sustained=False)], 'Tap to paddle')
    P['wave_catch'] = pattern([cont(0, 0.6, 0.6, 0.2, attack=0.35, release=0.2),
                               curve('HapticIntensityControl', 0, [(0, 0.3), (0.4, 1.0), (0.6, 0.5)])],
                              'The wave picks the board up (rising lift)')
    P['air_takeoff'] = pattern([tr(0, 0.7, 0.6), cont(0.01, 0.12, 0.3, 0.8, release=0.1, sustained=False)],
                               'Leaving the lip')
    P['air_land_clean'] = pattern([tr(0, 1.0, 0.3), cont(0.01, 0.18, 0.6, 0.2, release=0.15, sustained=False)],
                                  'Clean landing: heavy and short')
    P['air_land_sketchy'] = pattern([tr(0, 0.9, 0.5), tr(0.07, 0.5, 0.8), tr(0.15, 0.35, 0.8)],
                                    'Sketchy landing: chatter')
    P['floater'] = pattern([cont(0, 0.4, 0.35, 0.7, attack=0.05, release=0.1), tr(0.4, 0.75, 0.4)],
                           'Floater: slide over the lip, drop')
    # ---- barrel: very strong
    P['barrel_pull_in'] = pattern([tr(0, 1.0, 0.25), cont(0, 0.45, 0.9, 0.15, attack=0.02, release=0.3),
                                   tr(0.12, 0.9, 0.2)], 'Pulling in: the lip lands over the rider (very strong)')
    P['barrel_texture_loop'] = pattern([cont(0, 2.0, 0.7, 0.12),
                                        curve('HapticIntensityControl', 0, [(0, .85), (0.5, 1.0), (1.0, .8), (1.5, 1.0), (2.0, .85)]),
                                        curve('HapticSharpnessControl', 0, [(0, 0.0), (1.0, 0.15), (2.0, 0.0)])] +
                                       [tr(0.25 * k + 0.1, 0.35, 0.6) for k in range(8)],
                                       'Inside the tube: constant deep rumble with spray ticks. Loop every 2.0 s; scale '
                                       'intensity by depth and toward 1.0 near the band edges')
    P['barrel_lip_hit'] = pattern([tr(0, 1.0, 0.9), tr(0.05, 0.8, 0.5), cont(0.05, 0.3, 0.7, 0.3, release=0.25, sustained=False)],
                                  'Lip clips the rider (fit failure warning or fall)')
    P['barrel_exit_spit'] = pattern([cont(0, 0.35, 1.0, 0.6, attack=0.0, release=0.3), tr(0, 1.0, 0.7), tr(0.15, 0.8, 0.5),
                                     tr(0.5, 0.6, 0.3)], 'Exit with the spit: strongest event in the game')
    P['wipeout_over_top'] = pattern([tr(0, 0.9, 0.5), cont(0.3, 0.8, 1.0, 0.1, attack=0.05, release=0.6),
                                     tr(0.32, 1.0, 0.3)], 'Over the falls: hang, then the impact and tumble')
    P['wipeout_whitewater'] = pattern([tr(0, 1.0, 0.4), cont(0.02, 1.0, 0.8, 0.05, release=0.8),
                                       curve('HapticIntensityControl', 0.02, [(0, 1.0), (0.3, 0.6), (0.6, 0.9), (1.0, 0.0)])],
                                      'Whitewater hits and rolls the rider')
    P['streak_up'] = pattern([tr(0, 0.5, 0.8), tr(0.08, 0.7, 0.9)], 'Streak grows')
    P['streak_break'] = pattern([tr(0, 0.6, 0.2), tr(0.12, 0.4, 0.1)], 'Streak reset')
    # ---- UI
    P['ui_tap'] = pattern([tr(0, 0.35, 0.7)], 'Button tap')
    P['ui_confirm'] = pattern([tr(0, 0.45, 0.75), tr(0.07, 0.6, 0.85)], 'Confirm / equip')
    P['ui_error'] = pattern([tr(0, 0.6, 0.3), tr(0.1, 0.6, 0.3), tr(0.2, 0.6, 0.3)], 'Not allowed')
    P['coin'] = pattern([tr(0, 0.4, 1.0)], 'Coin tick (rate limit 15/s)')
    P['level_up'] = pattern([tr(0.08 * k, 0.4 + 0.12 * k, 0.6 + 0.08 * k) for k in range(5)] +
                            [cont(0.4, 0.4, 0.6, 0.5, release=0.35, sustained=False)], 'Level up')
    P['pack_shake'] = pattern([tr(0.06 * k, 0.3, 0.9) for k in range(8)], 'Pack shakes before opening')
    P['pack_tear'] = pattern([cont(0, 0.25, 0.6, 1.0, attack=0.02, release=0.05), tr(0.25, 0.8, 0.8)], 'Pack tears open')
    for k, r in enumerate(('common', 'uncommon', 'rare', 'epic', 'legendary')):
        ev = [tr(0, 0.5 + 0.1 * k, 0.6)]
        if k >= 2:
            ev.append(tr(0.1, 0.6 + 0.1 * k, 0.8))
        if k >= 3:
            ev.append(cont(0.18, 0.4 + 0.2 * (k - 3), 0.6 + 0.2 * (k - 3), 0.5, release=0.3, sustained=False))
        if k == 4:
            ev += [tr(0.3 + 0.1 * j, 0.9, 0.9) for j in range(4)]
        P[f'reveal_{r}'] = pattern(ev, f'Pack reveal, {r}')
    P['medal'] = pattern([tr(0, 0.7, 0.9), tr(0.12, 0.9, 0.9)], 'Medal / challenge complete')
    P['trophy'] = pattern([tr(0.11 * k, 0.6 + 0.08 * k, 0.7) for k in range(5)] + [cont(0.55, 0.5, 0.8, 0.4, release=0.4, sustained=False)],
                          'Contest podium')
    return P


SCALING = {
    'note': 'Play with CHHapticPatternPlayer; before start, send HapticIntensityControl = power (0.4...1.0) for ride '
            'events. Turn tiers map to turn_end_t0..t3 (tier from the trick event). Barrel loop: restart every 2.0 s while '
            'covered, intensity control = 0.7 + 0.3 * depth, sharpness control up near the band edges. Fallback without '
            'Core Haptics: UIImpactFeedbackGenerator heavy for barrel/wipeout/landing, medium for turns tier>=2, light otherwise.',
    'events': {
        'trick_scored(turn)': 'turn_end_t{tier}', 'trick_scored(snap)': 'snap_hit', 'trick_scored(carve)': 'power_carve',
        'trick_started(air)': 'air_takeoff', 'trick_scored(air)': 'air_land_clean', 'air_land_bad': 'air_land_sketchy',
        'pump': 'pump', 'pump_on': 'pump_on', 'momentum_milestone': 'momentum_up', 'rail_engage': 'rail_engage',
        'kick_out': 'kick_out', 'popup': 'popup', 'paddle_tap': 'paddle_stroke', 'wave_caught': 'wave_catch',
        'floater': 'floater', 'barrel_enter': 'barrel_pull_in', 'barrel_covered': 'barrel_texture_loop',
        'barrel_lip_contact': 'barrel_lip_hit', 'barrel_exit': 'barrel_exit_spit',
        'wipeout_over_top': 'wipeout_over_top', 'wipeout_whitewater': 'wipeout_whitewater',
    },
}


def build():
    os.makedirs(OUT, exist_ok=True)
    pats = library()
    for name, p in pats.items():
        json.dump(p, open(os.path.join(OUT, name + '.ahap'), 'w'), indent=1)
        lib.register(id=f'haptics/{name}', kind='ahap', path=f'haptics/{name}.ahap', use=p['Metadata']['Description'])
    json.dump({'patterns': sorted(pats), **SCALING}, open(os.path.join(OUT, 'haptics.json'), 'w'), indent=1)
    lib.register(id='haptics/haptics.json', kind='data', path='haptics/haptics.json', use='Haptic event map and scaling rules')
    return pats
