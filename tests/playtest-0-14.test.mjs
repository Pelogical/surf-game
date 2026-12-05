// Owner playtest after 0.13.0: the top turn's rhythm (one swing, a short hold, a boost) on every turn,
// a wrap that carries on instead of starting from rest, and a floater up on the lip itself.
import test from 'node:test';
import assert from 'node:assert/strict';
import { content, newport } from './helpers.mjs';
import { createFree, stepFree, normAng } from '../prototype/sim/free.js';

const snapshot = sim => ({ ang: sim.st.ang, v: sim.st.v, h: sim.st.hF, mode: sim.st.mode });
/** Runs `inp(t, sim)` and keeps every tick. */
function record(sim, ticks, inp) {
  const trace = [snapshot(sim)], events = [];
  for (let t = 0; t < ticks; t++) {
    events.push(...stepFree(sim, inp(t, sim)).map(e => ({ ...e, t })));
    trace.push(snapshot(sim));
  }
  return { trace, events, rate: trace.slice(1).map((p, i) => p.ang - trace[i].ang) };
}
function climbed() {
  const sim = createFree(content, newport());
  for (let t = 0; t < 600; t++) {
    stepFree(sim, { steer: t < 40 ? 60 : -80, thumb: 1 });
    if (t > 40 && sim.st.hF / 64 >= 620 && normAng(sim.st.ang) >= 60) return sim;
  }
  throw new Error('never climbed');
}
const flick = (swipe, hold = 0) => t => ({ steer: hold ? 80 : 0, swipe: t === 0 ? swipe : 0, hold, thumb: 1 });
function trimming(before = []) {
  const sim = createFree(content, newport());
  for (let t = 0; t < 20; t++) stepFree(sim, { steer: 0, thumb: 1 });
  for (const i of before) stepFree(sim, i);
  return sim;
}

/** Swing up to `landed`, then the hold, then the boost. `sign` is the way the board rotates. */
function rhythm({ trace, events, rate }, landed, sign, what) {
  const swing = rate.slice(0, landed.t + 1).map(r => r * sign);
  const peak = swing.indexOf(Math.max(...swing));
  for (let i = peak + 1; i < swing.length; i++) assert.ok(swing[i] <= swing[i - 1] + 2, `${what}: no second push after the whip: ${swing}`);
  for (let i = 1; i < swing.length - 3; i++) assert.ok(swing[i] > 0, `${what}: never stops rotating mid-swing: ${swing}`);
  const end = trace.findIndex((p, i) => i > landed.t + 1 && p.mode === 0);
  const hold = trace.slice(landed.t + 1, end);
  assert.ok(hold.length >= 6 && hold.length <= 20, `${what}: a short hold, got ${hold.length} ticks`);
  assert.equal(new Set(hold.map(p => p.ang)).size, 1, `${what}: the line is held`);
  assert.equal(new Set(hold.map(p => p.h)).size, 1, `${what}: and the height`);
  const drive = trace.slice(end, end + 16);
  assert.ok(drive.at(-1).v > drive[0].v + 300, `${what}: then drives: ${drive[0].v} -> ${drive.at(-1).v}`);
}
const landedOf = (r, name) => { const e = r.events.find(x => x.type === 'trick_scored' && x.name.includes(name)); assert.ok(e, `${name} lands: ${r.events.map(x => x.type + ':' + x.name)}`); return e; };

test('carve: one swing carried on from the board, a hold, a drive', () => {
  for (const before of [[], Array(5).fill({ steer: -90, thumb: 1 })]) {
    const sim = trimming(before), turning = sim.st.dA;
    const r = record(sim, 90, flick(4));
    rhythm(r, landedOf(r, 'carve'), 1, 'carve');
    assert.ok(r.rate[0] >= turning - 1, `no restart from rest: was turning ${turning}, then ${r.rate[0]}`);
  }
});
test('cutback: one swing carried on from the board, a hold, a drive', () => {
  const r = record(trimming(), 110, flick(2));
  assert.equal(r.events.find(e => e.type === 'trick_started').trick, 'cutback');
  rhythm(r, landedOf(r, 'cutback'), -1, 'cutback');
});
test('wrap: holding carries the same swing on and round, with no stop where the turn would have ended', () => {
  const r = record(climbed(), 150, flick(2, 1));
  const wrap = landedOf(r, 'wrap');
  assert.equal(r.events.filter(e => e.type === 'trick_extended').length, 1);
  assert.equal(r.events.filter(e => e.type === 'trick_scored').length, 2, 'the turn and the wrap both score');
  rhythm(r, wrap, -1, 'wrap');
  const from = r.events.find(e => e.type === 'trick_extended').t;
  assert.ok(Math.abs(r.rate[from + 1] - r.rate[from]) <= 3, `rotation carries across: ${r.rate.slice(from - 3, from + 5)}`);
});
test('the top turn itself is unchanged by any of this', () => {
  const r = record(climbed(), 80, flick(2));
  const landed = landedOf(r, 'turn');
  assert.equal(landed.t, 20, 'a check turn: 21 ticks of swing');
  assert.equal(r.trace.findIndex((p, i) => i > 1 && p.mode === 0), 29, 'and 8 of regather');
});
test('the floater rides on the lip itself', () => {
  const sim = createFree(content, newport()), h = [];
  let from = -1;
  for (let t = 0; t < 420; t++) {
    stepFree(sim, { steer: -30, thumb: 1 });
    if (from < 0 && sim.st.floatT > 0) from = t;
    h.push(Math.floor(sim.st.hF / 64));
  }
  const ride = h.slice(from + 10, from + 30);
  assert.ok(ride.every(v => v >= 990 && v <= 1040), `up on the lip: ${ride}`);
});
test('after a wrap or a cutback the drive comes back down the line, and does not run you into the white water', () => {
  for (const [what, sim, inp] of [
    ['wrap', climbed(), flick(2, 1)],
    ['cutback', trimming(), flick(2)],
  ]) {
    const r = record(sim, 200, (t, s) => (t < 40 ? inp(t, s) : { steer: 0, thumb: 1 }));
    assert.ok(!r.events.some(e => e.type === 'wave_finished'), `${what}: still riding`);
    const landed = r.events.findLast(e => e.type === 'trick_scored');
    const control = r.trace.findIndex((p, i) => i > landed.t + 1 && p.mode === 0);
    const after = r.trace[control + 20];
    assert.ok(Math.abs(normAng(after.ang)) < 200, `${what}: heading forward again, got ${normAng(after.ang)}`);
    assert.ok(Math.min(...r.trace.map(p => p.h / 64)) > 0, `${what}: stays on the face`);
  }
});
test('a carve that finishes facing back also drives forward again, still climbing', () => {
  const sim = climbed();
  const r = record(sim, 90, flick(4));
  const landed = landedOf(r, 'carve');
  assert.ok(Math.abs(normAng(r.trace[landed.t + 1].ang)) > 280, 'it did finish facing back');
  const control = r.trace.findIndex((p, i) => i > landed.t + 1 && p.mode === 0);
  const a = normAng(r.trace[control + 12].ang);
  assert.ok(a > 30 && a < 256, `forward and up the face, got ${a}`);
});
