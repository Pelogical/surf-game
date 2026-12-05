// Scripted riders over a few hundred generated Newport waves. They move a finger (ordinary inputs, through
// the same input class the game uses) and read the board's state to decide where to move it.
//   node tools/riders/riders.mjs [--waves=300] [--ahead=11000]
// Mechanical measurement only: the numbers say what these scripts got, not how the game feels. Waves are
// the held-out seeds, so nothing should be tuned against this output.
import { loadContent } from '../load-content.mjs';
import { generateWave } from '../wavegen/wavegen.mjs';
import { createFree, stepFree, FREE_OUTCOMES } from '../../prototype/sim/free.js';
import { FreeInput } from '../../prototype/app/input.js';
import { mmToUnits, unitsToMm } from '../../prototype/sim/fixed.js';
import { prngSeed, prngRange, prngInt } from '../../prototype/sim/prng.js';

export const FIRST_SEED = 900000;
const Y = 500, NEUTRAL = 200;
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const toward = (x, want, rate = 4) => x + clamp(want - x, -rate, rate);
const height = sim => Math.floor(sim.st.hF / 64);

// Each rider: (rng) => (tick, sim) => [x, y] while touching, or null with the thumb lifted.
export const RIDERS = {
  // Rests the thumb and nudges now and then to stay mid-face.
  coaster(rng) {
    let x = NEUTRAL, nudge = 0, until = 0;
    const slot = prngRange(rng, 420, 620);
    return (t, sim) => {
      if (t >= until) { until = t + prngRange(rng, 20, 60); const h = height(sim); nudge = (h < slot - 120 ? -prngRange(rng, 35, 60) : h > slot + 120 ? prngRange(rng, 35, 60) : prngRange(rng, -12, 12)); }
      x = toward(x, NEUTRAL + nudge);
      return [x, Y];
    };
  },
  // Goes back and forth, with its own width and tempo on each wave, leaning back toward mid-face.
  pumper(rng) {
    const amp = prngRange(rng, 35, 75), period = prngRange(rng, 24, 80), start = prngRange(rng, 10, 40);
    return (t, sim) => {
      if (t < start) return [NEUTRAL, Y];
      const lean = clamp(Math.trunc((height(sim) - 500) / 10), -30, 30);
      return [NEUTRAL + lean + Math.round(amp * Math.sin(2 * Math.PI * (t - start) / period)), Y];
    };
  },
  // Drops, climbs, flicks up near the lip, resets the thumb, repeats.
  airHunter(rng) {
    let x = NEUTRAL, ph = 'drop', k = 0, since = 0, down = 60, up = 80, flickAt = 800;
    const plan = t => { down = prngRange(rng, 55, 90); up = prngRange(rng, 65, 95); flickAt = prngRange(rng, 720, 880); since = t; };
    plan(0);
    return (t, sim) => {
      const h = height(sim), st = sim.st;
      if (ph === 'drop') { x = toward(x, NEUTRAL + down); if (h < 300 || t - since > 90) { ph = 'climb'; since = t; } return [x, Y]; }
      if (ph === 'climb') {
        x = toward(x, NEUTRAL - up);
        if (st.mode === 0 && h >= flickAt && st.ang > 0) { ph = 'flick'; k = 0; }
        else if (st.mode !== 0 || t - since > 150) { ph = 'rest'; since = t; }
        return [x, Y];
      }
      if (ph === 'flick') { k++; if (k > 5) { ph = 'rest'; since = t; return null; } return [x + 8 * k, Y - 34 * k]; }
      if (st.mode === 0 && t - since > 15 + prngInt(rng, 3)) { ph = 'drop'; x = NEUTRAL; plan(t); return [x, Y]; }
      return null;
    };
  },
};

export function rideWave(content, wave, makeRider, seed) {
  const sim = createFree(content, wave), inp = new FreeInput(content.free.input), rider = makeRider(prngSeed(seed));
  const limit = mmToUnits(content.free.limit.aheadMm);
  const m = { ticks: 0, vSum: 0, vPeak: 0, atLimit: 0, gaps: [], tricks: 0, airs: 0, floaters: 0, pumps: 0, outcome: 0, score: 0 };
  let down = false;
  while (sim.st.mode !== 4 && sim.st.tick < 6000) {
    const p = rider(sim.st.tick, sim);
    if (p && !down) { inp.pointerDown(1, p[0], p[1]); down = true; }
    else if (p) inp.pointerMove(1, p[0], p[1]);
    else if (down) { inp.pointerUp(1); down = false; }
    for (const e of stepFree(sim, inp.sample())) {
      if (e.type === 'trick_scored') { m.tricks++; if (e.name === 'floater') m.floaters++; }
      else if (e.type === 'air_landed') m.airs++;
      else if (e.type === 'flow') m.pumps++;
    }
    const gap = sim.st.s - sim.st.foam;
    m.ticks++; m.vSum += sim.st.v; m.vPeak = Math.max(m.vPeak, sim.st.v);
    if (gap >= limit) m.atLimit++;
    m.gaps.push(unitsToMm(gap));
  }
  m.outcome = FREE_OUTCOMES[sim.st.outcome]; m.score = sim.st.score;
  return m;
}

export function runRiders(content, waves = 300) {
  const set = [];
  for (let i = 0; i < waves; i++) set.push(generateWave(content, 'newport', FIRST_SEED + i));
  return Object.entries(RIDERS).map(([name, make]) => {
    const rides = set.map((w, i) => rideWave(content, w, make, 7000 + i));
    const sum = f => rides.reduce((a, r) => a + f(r), 0);
    const ticks = sum(r => r.ticks), gaps = rides.flatMap(r => r.gaps).sort((a, b) => a - b);
    const q = p => gaps[Math.min(gaps.length - 1, Math.floor(p * gaps.length))] / 1000;
    const share = o => 100 * rides.filter(r => o.includes(r.outcome)).length / rides.length;
    return {
      rider: name, waves: rides.length,
      speedMean: sum(r => r.vSum) / ticks / 1000, speedPeak: sum(r => r.vPeak) / rides.length / 1000,
      finishedPct: share(['completed', 'closeout']), fellPct: share(['fall_lip', 'fall_tube']), caughtPct: share(['foam']),
      secondsPerRide: ticks / rides.length / 60,
      tricksPerRide: sum(r => r.tricks) / rides.length, airsPerRide: sum(r => r.airs) / rides.length, floatersPerRide: sum(r => r.floaters) / rides.length, pumpsPerRide: sum(r => r.pumps) / rides.length,
      atLimitPct: 100 * sum(r => r.atLimit) / ticks, ridesTouchingLimitPct: 100 * rides.filter(r => r.atLimit).length / rides.length,
      aheadP10: q(0.1), aheadMedian: q(0.5), aheadP90: q(0.9),
      scoreMean: sum(r => r.score) / rides.length / 1000,
    };
  });
}

export function report(rows, content) {
  const cols = [
    ['speed m/s (mean)', r => r.speedMean.toFixed(1)], ['speed m/s (peak, per ride)', r => r.speedPeak.toFixed(1)],
    ['seconds per ride', r => r.secondsPerRide.toFixed(1)], ['finished the wave %', r => r.finishedPct.toFixed(0)],
    ['fell %', r => r.fellPct.toFixed(0)], ['caught by white water %', r => r.caughtPct.toFixed(0)],
    ['tricks landed per ride', r => r.tricksPerRide.toFixed(1)], ['of which airs', r => r.airsPerRide.toFixed(1)], ['of which floaters', r => r.floatersPerRide.toFixed(1)],
    ['pump strokes per ride', r => r.pumpsPerRide.toFixed(0)], ['score per ride', r => r.scoreMean.toFixed(1)],
    ['time at forward limit %', r => r.atLimitPct.toFixed(1)], ['rides that touch it %', r => r.ridesTouchingLimitPct.toFixed(0)],
    ['m ahead of foam, 10th pct', r => r.aheadP10.toFixed(1)], ['m ahead of foam, median', r => r.aheadMedian.toFixed(1)], ['m ahead of foam, 90th pct', r => r.aheadP90.toFixed(1)],
  ];
  const lines = [`rules ${content.free.rulesVersion}, forward limit ${content.free.limit.aheadMm / 1000} m, ${rows[0].waves} held-out Newport waves (seeds ${FIRST_SEED}+)`,
    ''.padEnd(30) + rows.map(r => r.rider.padStart(12)).join('')];
  for (const [label, f] of cols) lines.push(label.padEnd(30) + rows.map(r => f(r).padStart(12)).join(''));
  lines.push('Peak speed usually comes in the closing section, where the white water runs up behind the board.');
  return lines.join('\n');
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const arg = k => { const a = process.argv.find(x => x.startsWith(`--${k}=`)); return a ? Number(a.split('=')[1]) : undefined; };
  const content = loadContent();
  if (arg('ahead')) content.free.limit.aheadMm = arg('ahead');
  console.log(report(runRiders(content, arg('waves') || 300), content));
}
