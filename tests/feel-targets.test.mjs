// The owner's feedback from playing on his iPhone, as targets. Where his recorded finger (tests/traces)
// shows the motion he meant, that is what is replayed; the rest are synthetic paths. A pass says the rules
// still do what he asked for with these motions. It does not say the game feels right.
import test from 'node:test';
import assert from 'node:assert/strict';
import { loadTrace, traceNames, replayTouches } from '../tools/traces.mjs';
import { content, newport } from './helpers.mjs';
import { createFree, stepFree } from '../prototype/sim/free.js';
import { ride, wiggle, line, swipes, F } from './feel-helpers.mjs';

// His natural pump: owner-a ticks 137..335, replayed finger -> input -> rules from the start of the wave.
test('"my natural pump should gain speed" (recorded)', () => {
  const [rideA] = loadTrace('owner-a').rides;
  const run = withThumb => {
    const sim = createFree(content, newport());
    let strokes = 0, sum = 0, n = 0;
    replayTouches(rideA, F.input, (s, row) => {
      const tick = row ? row.tick : sim.st.tick + 1;
      if (tick > 335) return;
      for (const e of stepFree(sim, withThumb && row ? s : { steer: 0 })) if (e.type === 'flow') strokes++;
      if (tick >= 180) { sum += sim.st.v; n++; }
    });
    return { strokes, mean: sum / n, end: sim.st.v };
  };
  const pumped = run(true), still = run(false);
  assert.ok(pumped.strokes >= 8, `${pumped.strokes} strokes`);
  assert.ok(pumped.mean > still.mean + 1200, `average ${Math.round(pumped.mean)} pumping vs ${Math.round(still.mean)} not touching`);
  assert.ok(pumped.end > content.free.startMmps + 1500, `ends at ${pumped.end}`);
});

test('"a wide slow pump should gain more per second than a short fast one"', () => {
  const perSec = (amp, period) => ride(wiggle(amp, period), 630).of('flow').filter(e => e.tick >= 90).reduce((a, e) => a + e.gainMmps, 0) / 9;
  const short = perSec(35, 20);
  assert.ok(short > 0, 'short fast still counts');
  for (const [amp, period] of [[65, 60], [75, 72], [65, 90]]) assert.ok(perSec(amp, period) > short * 2, `${amp} pt / ${period} ticks: ${Math.round(perSec(amp, period))} vs ${Math.round(short)}`);
});

test('"a steering correction should never trigger a trick"', () => {
  // synthetic: lock to lock, a snap correction, wiggles of every size he might pump with
  const lock = t => (t < 20 ? 200 : t < 40 ? 105 : t < 50 ? 105 + (t - 39) * 19 : t < 70 ? 295 : t < 80 ? 295 - (t - 69) * 19 : 105);
  assert.deepEqual(swipes(ride(lock, 100)), []);
  assert.deepEqual(swipes(ride(t => (t < 20 ? 200 : Math.max(105, 200 - (t - 19) * 24)), 60)), []);
  for (const amp of [15, 30, 45, 55]) for (const period of [14, 20, 28, 60]) assert.deepEqual(swipes(ride(wiggle(amp, period), 200)), [], `wiggle ${amp}/${period}`);
});
test('"a steering correction should never trigger a trick" (recorded: no trick he did not flick for)', () => {
  // every flick today's input finds in his finger must be one the phone registered at the time, give or take
  for (const name of traceNames()) loadTrace(name).rides.forEach((r, k) => {
    const then = r.filter(x => x.swipe).map(x => x.tick), now = [];
    replayTouches(r, F.input, (s, row) => { if (row && s.swipe) now.push(row.tick); });
    for (const t of now) assert.ok(then.some(u => Math.abs(u - t) <= F.input.leftWaitTicks + 2), `${name} ride ${k}: new flick at tick ${t}`);
  });
});

test('"a smooth drop and carve should reach the lip with enough speed for an air"', () => {
  for (const [down, up] of [[50, 70], [70, 70], [70, 95], [95, 95]]) {
    const r = ride(line(down, up), 330), top = r.trace.find(x => x.h >= F.autoAir.minHQ10);
    assert.ok(top && top.v >= F.autoAir.minMmps, `down ${down} up ${up}: ${top ? top.v : 'never got there'}`);
    assert.ok(r.of('air_started').length > 0 && r.of('air_landed').length > 0, `down ${down} up ${up}: no air`);
  }
});

// A stretch of recorded finger, as offsets from where it began.
function gesture(name, rideNo, tick, before = 14, after = 8) {
  const rows = loadTrace(name).rides[rideNo].filter(r => r.tick >= tick - before && r.tick <= tick + after && r.x !== null);
  return rows.map(r => [r.x - rows[0].x, r.y - rows[0].y]);
}
// Climb smoothly, then at height H play that stretch of his finger.
function climbThen(moves, H) {
  const path = line(70, 70);
  let k = -1, x0 = 0;
  return (t, sim) => {
    const x = path(t, sim);
    if (k < 0 && t > 60 && sim.st.ang > 0 && sim.st.hF / 64 >= H) { k = 0; x0 = x; }
    if (k < 0) return x;
    const m = moves[Math.min(k++, moves.length - 1)];
    return [x0 + m[0], 500 + m[1]];
  };
}
test('"a left swipe ending in an up flick should give an air" (his three up-flicks)', () => {
  // owner-a: the three that were silently dropped under free-0.10.0
  for (const tick of [1195, 1349, 1513]) {
    const moves = gesture('owner-a', 0, tick);
    for (const H of [720, 800, 860]) {
      const r = ride(climbThen(moves, H), 330);
      // Started high, the held-left part of his gesture can reach the lip first: the same air, launched smoothly.
      assert.ok(r.of('air_started').some(e => H > 720 || !e.smooth), `flick from tick ${tick} at height ${H}: swipes ${swipes(r)}`);
      assert.equal(r.of('trick_started').length, 0);
    }
  }
});
test('"a left swipe ending in an up flick should give an air" (one fast gesture)', () => {
  const gestureFast = t => { const a = Math.max(0, Math.min(5, t - 20)) / 5, b = Math.max(0, Math.min(5, t - 25)) / 5; return [260 - 160 * a, 500 - 170 * b]; };
  assert.deepEqual(swipes(ride(gestureFast, 70)), [1]);
});
