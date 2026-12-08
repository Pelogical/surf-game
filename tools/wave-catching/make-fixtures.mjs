// Golden fixtures for the wave-catching timing rules: (wave record, input timeline, stoke) -> expected outcome.
// The Swift port must reproduce result, taps, catchMs and popMs exactly (ms are tick-aligned at 60 Hz).
// Regenerate after a deliberate tuning change: node tools/wave-catching/make-fixtures.mjs
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { attempt, steadyTimeline } from './sim.mjs';

const ROOT = new URL('../../', import.meta.url);
const cfg = JSON.parse(readFileSync(new URL('data/wave_catching.json', ROOT)));
const wave = (o) => ({ kind: 'point', set: false, ft: 6, steep: 1, reach: 1, taper: 0.7, peel: 1, rideMs: 18000, closeout: false, ...o,
  power: o.power ?? 1, hollow: o.hollow ?? 1 });
const steady = (hz, extra = {}) => ({ ...steadyTimeline(cfg, { tapHz: hz, maxTaps: 24 }), arriveMs: 1200, ...extra });

export const CASES = [
  ['no_paddle', wave({}), { taps: [], holdMs: null, arriveMs: 1200 }, 0],
  ['ordinary_r0_4hz', wave({}), steady(4), 0],
  ['ordinary_r10_4hz', wave({}), steady(4), 10],
  ['ordinary_r0_2hz', wave({}), steady(2), 0],
  ['weak_r0_3hz', wave({ power: 0.9, hollow: 0.85 }), steady(3), 0],
  ['weak_r10_3hz', wave({ power: 0.9, hollow: 0.85 }), steady(3), 10],
  ['taps_before_turn_ignored', wave({}), { taps: [100, 200, 300, ...steady(4).taps], holdMs: null, arriveMs: 1200 }, 0],
  ['early_hold_in_grace', wave({}), { ...steady(4), holdMs: 2650 }, 0],
  ['early_hold_too_soon', wave({}), { ...steady(4), holdMs: 2300 }, 0],
  ['hollow_slow_pop_r0', wave({ kind: 'reef', power: 1.2, hollow: 1.4 }), { ...steady(4), popDelayMs: 900 }, 0],
  ['hollow_slow_pop_r10', wave({ kind: 'reef', power: 1.2, hollow: 1.4 }), { ...steady(4), popDelayMs: 900 }, 10],
  ['soft_slow_pop_late_drop', wave({ power: 1.0, hollow: 0.9 }), { ...steady(4), popDelayMs: 1600 }, 0],
  ['late_commit', wave({}), { ...steady(4), arriveMs: 500 }, 0],
];

if (import.meta.url === `file://${process.argv[1]}`) {
  const dir = new URL('tests/fixtures/wave-catching/', ROOT); mkdirSync(dir, { recursive: true });
  for (const [name, w, tl, stoke] of CASES) {
    const r = attempt(cfg, w, tl, stoke);
    writeFileSync(new URL(name + '.json', dir), JSON.stringify({ name, config: 'data/wave_catching.json', configVersion: cfg.version, wave: w, timeline: tl, stoke, expect: r }) + '\n');
    console.log(name.padEnd(26), r.result, 'taps', r.taps, 'catch', r.catchMs ?? '-', 'pop', r.popMs ?? '-', 'end', r.ms);
  }
}
