#!/usr/bin/env python3
"""Founder playtest reports (SurfCore PlaytestReport, exported from the phone as surfexe-report-<id>.zip).

  python3 tools/founder-report/report.py summary  REPORT            # what happened, in words and numbers
  python3 tools/founder-report/report.py fixture  REPORT [options]  # keep it as a SurfCore regression test
  python3 tools/founder-report/report.py tape     REPORT            # film it natively (ios-capture workflow)

REPORT is the zip, its folder, or its report.json. Standard library only. See tools/founder-report/README.md.
"""
import argparse, io, json, os, struct, sys, zipfile

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
FIXTURES = os.path.join(REPO, 'game/SurfCore/Tests/SurfCoreTests/Reports')
TAPES = os.path.join(REPO, 'game/capture/tapes')
RULES_FILES = ['sim.json', 'section_types.json', 'free.json', 'trig_q10.json']   # PlaytestReport.rulesFiles


def load(path):
    """The report, and the pictures beside it (name -> bytes)."""
    pics = {}
    if path.endswith('.zip'):
        with zipfile.ZipFile(path) as z:
            names = z.namelist()
            rj = next(n for n in names if n.endswith('report.json'))
            report = json.loads(z.read(rj))
            for n in names:
                if n.endswith('.png'):
                    pics[os.path.basename(n)] = z.read(n)
        return report, pics
    if os.path.isdir(path):
        path = os.path.join(path, 'report.json')
    with open(path) as f:
        report = json.load(f)
    d = os.path.dirname(path)
    for p in report.get('pictures', []):
        fp = os.path.join(d, p)
        if os.path.exists(fp):
            pics[p] = open(fp, 'rb').read()
    return report, pics


# FNV-1a 32, as SurfCore Fixed.swift / PlaytestReport.rules
def fnv1a(data, h=0x811C9DC5):
    for b in data:
        h = ((h ^ b) * 16777619) & 0xFFFFFFFF
    return h


def hash_int(h, v):
    h = ((h ^ (1 if v < 0 else 0)) * 16777619) & 0xFFFFFFFF
    a = abs(v)
    for _ in range(8):
        h = ((h ^ (a % 256)) * 16777619) & 0xFFFFFFFF
        a //= 256
    return h


def repo_data_hash():
    files, h = {}, 0x811C9DC5
    for f in RULES_FILES:
        with open(os.path.join(REPO, 'data', f), 'rb') as fh:
            x = fnv1a(fh.read())
        files[f] = '%08x' % x
        h = hash_int(h, x)
    return files, '%08x' % h


def secs(tick):
    return '%5.2fs' % (tick / 60)


def summary(r, pics):
    b, ru, ride, end = r['build'], r['rules'], r['ride'], r['end']
    w = ride['wave']
    print(f"Report {r['id']}  ({r['createdAt']})")
    print(f"Note: {r.get('note') or '(none)'}")
    print(f"Build {b['version']} ({b['build']}) {b['configuration']}, commit {b['commit']}, {b['device']} {b['os']}")
    sw = {k: v for k, v in b.get('switches', {}).items() if not k.startswith('Apple') and not k.startswith('NS')}
    if sw:
        print('Switches: ' + ', '.join(f'{k}={v}' for k, v in sorted(sw.items())))
    files, here = repo_data_hash()
    same = here == ru['dataHash']
    print(f"Rules {ru['stamp']} data {ru['dataHash']} -> this checkout {here}: {'SAME data (exact replay)' if same else 'DIFFERENT data (re-ride on newer rules)'}")
    if not same:
        print('  changed: ' + ', '.join(f for f in RULES_FILES if files[f] != ru['files'].get(f)))
    opts = ride['options']
    print(f"Ride: {ride['mode']} {ride['waveSource']}, {ride['boardClass']}, {ride['stance']} {ride['direction']} ({ride['side']})")
    print(f"  options: " + ', '.join(f'{k}={v}' for k, v in sorted({**opts.get('flags', {}), **opts.get('ints', {})}.items()))
          + (f", surfer={opts['surfer']}" if opts.get('surfer') else '') + (f", turns={opts['turnLoadout']}" if opts.get('turnLoadout') else ''))
    design = w.get('design') or {}
    print(f"  wave {w['breakId']} {w['heightMm']} mm ({w['heightMm'] / 304.8:.1f} ft), {w['lengthMm'] / 1000:.0f} m, seed {w.get('seed')}, "
          f"{len(w['sections'])} sections {[s.get('design') or s['type'] for s in w['sections']]}" + (f", design {design}" if design else ''))
    print(f"End: {end['outcome']} at tick {end['ticks']} ({secs(end['ticks'])}), score {end['scoreMilli'] / 1000:.2f}, "
          f"{'finished' if end['finished'] else 'MID-RIDE'}, wipeout {end.get('wipeout') or '-'}")
    print(f"Inputs: {len(r['inputs'])} ticks; events {len(r['events'])}; telemetry {len(r['telemetry'])} samples; pictures {sorted(pics) or '-'}")
    print('\nTimeline (rules events):')
    quiet = {'flow'}
    for e in r['events']:
        if e['type'] in quiet:
            continue
        extra = ' '.join(x for x in [e.get('name') or '', e.get('text') or '',
                                       f"tier {e['tier']}" if e.get('tier') is not None else '',
                                       f"+{e['pointsMilli'] / 1000:.2f}" if e.get('pointsMilli') else ''] if x)
        print(f"  {secs(e['tick'])}  {e['type']:<16} {extra}")
    tel = r['telemetry']
    if tel:
        v = [s['vMmps'] for s in tel]
        mom = [s['mom'] for s in tel]
        ahead = [s['aheadOfFoamMm'] for s in tel]
        print(f"\nSpeed {min(v) / 1000:.1f}-{max(v) / 1000:.1f} m/s, momentum {min(mom)}-{max(mom)}, ahead of foam {min(ahead) / 1000:.1f}-{max(ahead) / 1000:.1f} m")
        print('Last 3 s (t, s m, h, ang, v m/s, mom, ahead m, tube, mode, maneuver, steer | camera x y z yaw pitch, barrel):')
        last = end['ticks'] - 180
        for s in tel:
            if s['tick'] < last:
                continue
            c = s.get('camera')
            cam = f"| {c['x']:.1f} {c['y']:.1f} {c['z']:.1f} {c['yaw']:.2f} {c['pitch']:.2f} {c['barrel']}" if c else ''
            print(f"  {secs(s['tick'])} {s['sMm'] / 1000:6.1f} {s['hQ10']:5d} {s['ang']:5d} {s['vMmps'] / 1000:5.1f} {s['mom']:6d} "
                  f"{s['aheadOfFoamMm'] / 1000:5.1f} {s['inTube']} {s['mode']:<5} {s['maneuver'] or '-':<12} {s.get('steer')} {cam}")
    if r.get('expect'):
        print(f"\nExpect: {r['expect']}")


def fixture(r, args):
    os.makedirs(FIXTURES, exist_ok=True)
    name = args.name or ('report-' + r['id'])
    keep = dict(r)
    if not args.keep_telemetry:
        keep['telemetry'] = []           # for people, not for the replay; keeps the fixture small
    keep['pictures'] = []
    e = dict(r.get('expect') or {})
    for k, v in [('outcome', args.outcome), ('minTicks', args.min_ticks), ('maxTicks', args.max_ticks),
                 ('minScoreMilli', args.min_score_milli)]:
        if v is not None:
            e[k] = v
    if args.outcome_not:
        e['outcomeNot'] = args.outcome_not
    if args.event:
        e['events'] = args.event
    if args.no_event:
        e['noEvents'] = args.no_event
    if args.same_as_reported:
        e['sameAsReported'] = True
    e['why'] = args.why or e.get('why') or (r.get('note') or 'founder report')
    keep['expect'] = e
    out = os.path.join(FIXTURES, name + '.json')
    with open(out, 'w') as f:
        json.dump(keep, f, sort_keys=True, separators=(',', ':'))
        f.write('\n')
    print(f'wrote {os.path.relpath(out, REPO)} with expect {e}')
    print('run: swift test --package-path game/SurfCore --filter PlaytestReportTests/testReportFixtures')


def tape(r, args):
    ride, end = r['ride'], r['end']
    name = args.name or ('report-' + r['id'])
    t = {
        'format': 1, 'name': name, 'note': f"Founder report {r['id']}: {r.get('note') or ''}".strip(),
        'source': 'tools/founder-report (founder report)', 'rulesVersion': r['rules']['rulesVersion'],
        'gameRules': r['rules']['stamp'], 'stance': ride['stance'], 'direction': ride['direction'],
        'surfer': ride['options'].get('surfer'), 'turnLoadout': ride['options'].get('turnLoadout'),
        'tailSeconds': 2.0, 'inputs': r['inputs'], 'waveRecord': ride['wave'], 'rideOptions': ride['options'],
        'pumping': None if ride['options'].get('flags', {}).get('rhythmPump', True) else 'flow',
    }
    if end['finished']:
        t['expect'] = {'ticks': end['ticks'], 'outcome': end['outcome'], 'scoreMilli': end['scoreMilli']}
    out = os.path.join(TAPES, name + '.json')
    with open(out, 'w') as f:
        json.dump(t, f, separators=(',', ':'))
        f.write('\n')
    print(f'wrote {os.path.relpath(out, REPO)}')
    print(f'film it: push a branch and dispatch ios-capture with tapes="{name}" (game/ci/README.md); the tape warns if it no longer rides as reported')


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest='cmd', required=True)
    s = sub.add_parser('summary'); s.add_argument('report'); s.add_argument('--pictures', help='folder to write the PNGs to')
    f = sub.add_parser('fixture'); f.add_argument('report'); f.add_argument('--name')
    f.add_argument('--why'); f.add_argument('--outcome'); f.add_argument('--outcome-not', nargs='+')
    f.add_argument('--min-ticks', type=int); f.add_argument('--max-ticks', type=int); f.add_argument('--min-score-milli', type=int)
    f.add_argument('--event', nargs='+'); f.add_argument('--no-event', nargs='+')
    f.add_argument('--same-as-reported', action='store_true', help='must end exactly as reported (only while the rules data is unchanged)')
    f.add_argument('--keep-telemetry', action='store_true')
    t = sub.add_parser('tape'); t.add_argument('report'); t.add_argument('--name')
    a = ap.parse_args()
    r, pics = load(a.report)
    if r.get('kind') != 'surfexe.ride-report':
        sys.exit(f"not a SURF.EXE ride report (kind {r.get('kind')})")
    if a.cmd == 'summary':
        summary(r, pics)
        if a.pictures:
            os.makedirs(a.pictures, exist_ok=True)
            for n, d in pics.items():
                open(os.path.join(a.pictures, n), 'wb').write(d)
    elif a.cmd == 'fixture':
        fixture(r, a)
    else:
        tape(r, a)


if __name__ == '__main__':
    main()
