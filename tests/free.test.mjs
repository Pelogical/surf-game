// Free-carve control experiment (lean + swipe). Automated checks of mechanics only.
import test from 'node:test';
import assert from 'node:assert/strict';
import { content, newport } from './helpers.mjs';
import { createFree, stepFree, derivedFree, checksumFree } from '../prototype/sim/free.js';
import { FreeInput } from '../prototype/app/input.js';
import { readJson } from '../tools/load-content.mjs';

function run(fn, wave = newport(), max = 8000) {
  const sim = createFree(content, wave), events = [], trace = [];
  while (sim.st.mode !== 4 && sim.st.tick < max) {
    trace.push({ s: sim.st.s, hF: sim.st.hF, v: sim.st.v, ang: sim.st.ang, z: sim.st.z });
    events.push(...stepFree(sim, fn(sim.st.tick, sim) || {}));
  }
  return { sim, events, trace, d: derivedFree(sim), of: t => events.filter(e => e.type === t) };
}
// bottom turn, climb, swipe at the top; optional quick taps
const pilot = (swipe, pump) => { let phase = 0; return (t, sim) => { const st = sim.st, o = { lean: 0, tap: pump && t % 8 === 0 ? 1 : 0, swipe: 0 };
  if (st.mode !== 0) return o;
  if (phase === 0) { o.lean = st.ang > -130 ? 1 : 0; if (st.h < 300) phase = 1; } else { o.lean = -1; if (st.h > 820 && st.ang >= 60) { o.swipe = swipe; phase = 0; } }
  return o; }; };

test('free: data is integer-only and the trig table is exact', () => {
  const chk = v => { if (typeof v === 'number') assert.ok(Number.isInteger(v)); else if (v && typeof v === 'object') Object.values(v).forEach(chk); };
  chk(readJson('data/free.json'));
  const sin = readJson('data/trig_q10.json').sin;
  assert.equal(sin.length, 1024); assert.deepEqual([sin[0], sin[256], sin[512], sin[768]], [0, 1024, 0, -1024]);
});
test('free: identical inputs give identical results', () => {
  const a = run(pilot(2, true)), b = run(pilot(2, true));
  assert.equal(checksumFree(a.sim), checksumFree(b.sim)); assert.equal(a.sim.st.score, b.sim.st.score);
});
test('free: hands off, the board trims and finishes with no score', () => {
  const r = run(() => ({})); assert.ok(['completed', 'closeout'].includes(r.d.outcome)); assert.equal(r.sim.st.score, 0);
});
test('free: lean left climbs and spends speed, lean right drops and gains it', () => {
  const up = run(() => ({ lean: -1 }), newport(), 25), down = run(() => ({ lean: 1 }), newport(), 25), flat = run(() => ({}), newport(), 25);
  assert.ok(up.sim.st.hF > flat.sim.st.hF && down.sim.st.hF < flat.sim.st.hF);
  assert.ok(down.sim.st.v > flat.sim.st.v && up.sim.st.v < flat.sim.st.v);
});
test('free: you can fall — over the top with no trick, or by losing the wave', () => {
  assert.equal(run(() => ({ lean: -1 })).d.outcome, 'fall_lip');
  assert.equal(run(() => ({ lean: 1 })).d.outcome, 'foam');
});
test('free: swipe up at the top is an air, swipe down is a turn, and low on the face neither fires', () => {
  const air = run(pilot(1, false), newport(), 400), rip = run(pilot(2, false), newport(), 400);
  assert.ok(air.of('air_started').length >= 1 && air.of('trick_started').length === 0);
  assert.ok(rip.of('trick_started').length >= 1 && rip.of('air_started').length === 0);
  assert.ok(Math.max(...air.trace.map(t => t.z)) > 65536 * 0.3);
  const low = run(t => ({ swipe: t === 20 ? 1 : t === 40 ? 2 : 0 }), newport(), 80);
  assert.equal(low.of('swipe_missed').length, 2); assert.equal(low.sim.st.nTricks, 0);
});
test('free: carried speed decides the trick tier', () => {
  const slow = run(pilot(1, false), newport(), 200).of('air_started')[0];
  const all = run(pilot(1, true)).of('air_started');
  assert.equal(slow.tier, 0);
  assert.ok(all.some(e => e.tier === 2), 'max speed unlocks the top tier');
  const tiers = new Set(run(pilot(2, true)).of('trick_started').map(e => e.name));
  assert.ok(tiers.has('big hack'));
});
test('free: quick taps pump; slow taps are worth much less', () => {
  const quick = run(t => ({ tap: t % 8 === 0 ? 1 : 0 }), newport(), 60), slow = run(t => ({ tap: t % 40 === 0 ? 1 : 0 }), newport(), 60), none = run(() => ({}), newport(), 60);
  assert.ok(quick.sim.st.v > none.sim.st.v + 500);
  assert.ok(quick.of('pump').slice(1).every(e => e.quick === 1) && slow.of('pump').every(e => e.quick === 0));
});
test('free: movement is continuous through turns, airs and landings', () => {
  for (const sw of [1, 2]) { const r = run(pilot(sw, true));
    for (let i = 1; i < r.trace.length; i++) { const p = r.trace[i - 1], c = r.trace[i];
      assert.ok(Math.abs(c.s - p.s) <= 65536 * 0.25, 's jump'); assert.ok(Math.abs(c.hF - p.hF) <= 65536 * 0.06, 'h jump'); assert.ok(Math.abs(c.ang - p.ang) <= 80, 'heading jump ' + (c.ang - p.ang)); } }
});
test('free input (mocked): sides lean, swipes and taps are separate, cancel releases', () => {
  const inp = new FreeInput(); inp.width = 800;
  inp.pointerDown(1, 100, 200); for (let i = 0; i < 6; i++) inp.sample();
  assert.equal(inp.sample().lean, -1);
  inp.pointerDown(2, 600, 150); inp.pointerMove(2, 605, 80);          // second finger swipes up while the first leans
  assert.deepEqual(inp.sample(), { lean: -1, tap: 0, swipe: 1 });
  inp.pointerUp(2); assert.equal(inp.sample().tap, 0, 'a swipe is not also a tap');
  inp.pointerCancel(1); assert.equal(inp.sample().lean, 0);
  inp.pointerDown(3, 700, 200); inp.sample(); inp.pointerUp(3);
  assert.deepEqual(inp.sample(), { lean: 0, tap: 1, swipe: 0 }, 'a quick touch is a pump, not a lean');
  inp.pointerDown(4, 700, 200); for (let i = 0; i < 30; i++) inp.sample(); assert.equal(inp.sample().lean, 1);
  inp.pointerMove(4, 700, 300); assert.equal(inp.sample().swipe, 0, 'a slow drag after a long hold is not a swipe') ;
  inp.releaseAll(); assert.deepEqual(inp.sample(), { lean: 0, tap: 0, swipe: 0 });
});
