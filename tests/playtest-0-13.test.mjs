// Owner playtest after 0.12.0: usable steering after a flick, a top turn that is one swing, a regather
// and a boost, and a floater.
import test from 'node:test';
import assert from 'node:assert/strict';
import { content, newport } from './helpers.mjs';
import { createFree, stepFree, normAng } from '../prototype/sim/free.js';
import { FreeInput } from '../prototype/app/input.js';

const input = () => new FreeInput(content.free.input);
const settle = (inp, x, y, n = 1) => { let o; for (let i = 0; i < n; i++) { inp.pointerMove(1, x, y); o = inp.sample(); } return o; };
const drag = (inp, from, to, y) => { let o, x = from; while (x !== to) { x += Math.sign(to - x) * Math.min(5, Math.abs(to - x)); o = settle(inp, x, y); } return o; };
/** Thumb lands at 200, flicks right to 360 and stays down. */
function flickRight() {
  const inp = input(); inp.pointerDown(1, 200, 400); inp.sample();
  let swipes = [];
  for (let i = 1; i <= 5; i++) { const o = settle(inp, 200 + 32 * i, 400); if (o.swipe) swipes.push(o.swipe); }
  for (let i = 0; i < 20; i++) { const o = settle(inp, 360, 400); if (o.swipe) swipes.push(o.swipe); }
  assert.deepEqual(swipes, [2]);
  return inp;
}

test('after a flick with the thumb still down, steering works both ways from where the thumb is', () => {
  const rest = settle(flickRight(), 360, 400).steer;
  assert.ok(Math.abs(rest) < 20, `resting after the flick is near centre, got ${rest}`);
  const inp = flickRight();
  const back = drag(inp, 360, 260, 400).steer;
  assert.ok(back < -10, `pulling back steers the other way at once, got ${back}`);
  const again = drag(inp, 260, 380, 400).steer;
  assert.ok(again > 60, `and the room toward the flick side has come back, got ${again}`);
  assert.equal(drag(inp, 380, 100, 400).steer, -127, 'full lock the other way is reachable');
  assert.equal(drag(inp, 100, 295, 400).steer, 127, 'and full lock back, inside the same touch');
});
test('after pulling all the way back, the neutral is where the thumb first landed and stays there', () => {
  const inp = flickRight();
  drag(inp, 360, 40, 400); drag(inp, 40, 360, 400);
  assert.equal(drag(inp, 360, 200, 400).steer, 0);
});
test('a left drag that flicks up leaves room on the left too', () => {
  const inp = input(); inp.pointerDown(1, 250, 500); inp.sample();
  for (let i = 1; i <= 5; i++) settle(inp, 250 - 32 * i, 500);
  for (let i = 1; i <= 5; i++) settle(inp, 90, 500 - 34 * i);
  settle(inp, 90, 330, 20);
  assert.ok(drag(inp, 90, 230, 330).steer > 40, 'moving back toward the start steers down at once');
  assert.ok(drag(inp, 230, 90, 330).steer < -60, 'and there is room to the left again');
});

/** Drop, climb, then a right flick at about two thirds up; returns the sim just before the flick. */
function climbing() {
  const sim = createFree(content, newport());
  for (let t = 0; t < 600; t++) {
    stepFree(sim, { steer: t < 40 ? 60 : -80, thumb: 1 });
    if (t > 40 && sim.st.hF / 64 >= 620 && normAng(sim.st.ang) >= 60) return sim;
  }
  throw new Error('never climbed');
}
function topTurn(before = []) {
  const sim = climbing();
  for (const i of before) stepFree(sim, i);
  const trace = [{ ang: sim.st.ang, v: sim.st.v, h: sim.st.hF, mode: sim.st.mode }];
  const events = [];
  for (let t = 0; t < 120; t++) {
    events.push(...stepFree(sim, { steer: 0, swipe: t === 0 ? 2 : 0, thumb: 1 }).map(e => ({ ...e, t })));
    trace.push({ ang: sim.st.ang, v: sim.st.v, h: sim.st.hF, mode: sim.st.mode });
  }
  return { sim, trace, events };
}
test('a top turn is one uninterrupted swing, then a regather, then a boost down the face', () => {
  for (const before of [[], Array(5).fill({ steer: 90, thumb: 1 })]) {   // from a climb, and mid-way through the flick's own steering
    const { trace, events } = topTurn(before);
    const scored = events.find(e => e.type === 'trick_scored');
    assert.ok(scored, 'the turn lands');
    const rate = trace.slice(1).map((p, i) => trace[i].ang - p.ang);      // positive = swinging down and around
    const swing = rate.slice(0, scored.t + 1);
    const peak = swing.indexOf(Math.max(...swing));
    for (let i = 1; i <= peak; i++) assert.ok(swing[i] >= swing[i - 1] - 1, `no dip on the way into the whip: ${swing}`);
    for (let i = peak + 1; i < swing.length; i++) assert.ok(swing[i] <= swing[i - 1] + 1, `no second push after it: ${swing}`);
    for (let i = 2; i < swing.length - 3; i++) assert.ok(swing[i] > 0, `the board never stops rotating mid-swing: ${swing}`);
    const end = trace.findIndex((p, i) => i > scored.t + 1 && p.mode === 0);
    const regather = trace.slice(scored.t + 1, end);
    assert.ok(regather.length >= 8 && regather.length <= 25, `a brief regather, got ${regather.length} ticks`);
    assert.equal(new Set(regather.map(p => p.ang)).size, 1, 'the board holds its new line');
    assert.equal(new Set(regather.map(p => p.h)).size, 1, 'and its height');
    const after = trace.slice(end, end + 20);
    assert.ok(after.at(-1).v > after[0].v + 800, `speeds up down the face: ${after[0].v} -> ${after.at(-1).v}`);
    assert.ok(after.at(-1).h < after[0].h, 'going down');
    assert.ok(normAng(after[10].ang) < -60, 'pointed down the face while it does');
  }
});
test('the thumb takes the board back during the boost by steering firmly', () => {
  const { sim } = (() => { const s = climbing(); for (let t = 0; t < 200; t++) { stepFree(s, { steer: 0, swipe: t === 0 ? 2 : 0, thumb: 1 }); if (t > 5 && s.st.mode === 0) break; } return { sim: s }; })();
  const a0 = sim.st.ang;
  for (let i = 0; i < 8; i++) stepFree(sim, { steer: -90, thumb: 1 });
  assert.ok(sim.st.ang > a0 + 30, 'turned back up');
});

/** Ride up gently from mid-face and keep pushing. */
function floatRide(steerAt, ticks = 420) {
  const sim = createFree(content, newport()), events = [], h = [];
  for (let t = 0; t < ticks; t++) {
    const i = steerAt(t, sim);
    events.push(...stepFree(sim, i).map(e => ({ ...e, t })));
    h.push(Math.floor(sim.st.hF / 64));
  }
  return { sim, events, h };
}
const gentle = () => ({ steer: -30, thumb: 1 });
test('steering up into the top becomes a floater: ride the lip briefly, score a little, come back down', () => {
  const { events, h } = floatRide(gentle);
  const start = events.find(e => e.type === 'trick_started' && e.name === 'floater');
  const land = events.find(e => e.type === 'trick_scored' && e.name === 'floater');
  assert.ok(start && land, 'floater starts and lands');
  const secs = (land.t - start.t) / 60;
  assert.ok(secs > 0.5 && secs < 1.2, `brief, got ${secs}`);
  assert.ok(h.slice(start.t + 5, start.t + 28).every(v => v >= 850), 'along the top');
  assert.ok(h[land.t + 20] < 760, `back down afterwards even though the thumb still pushes up, got ${h[land.t + 20]}`);
  assert.ok(land.pointsMilli > 0 && land.pointsMilli < 600, `a few points, got ${land.pointsMilli}`);
  assert.equal(events.filter(e => e.type === 'trick_started' && e.name === 'floater').length, 1, 'once until you drop again');
  assert.ok(!events.some(e => e.type === 'fell'));
});
test('floater: easy at any push strength, and steering down ends the ride along the top early', () => {
  for (const s of [-20, -35, -60, -100]) {
    const { events } = floatRide(() => ({ steer: s, thumb: 1 }));
    assert.ok(events.some(e => e.name === 'floater') && !events.some(e => e.type === 'fell'), `push ${s}`);
  }
  let from = 0;
  const { events } = floatRide((t, sim) => { if (!from && sim.st.floatT > 0) from = t; return { steer: from && t > from + 5 ? 90 : -30, thumb: 1 }; });
  const land = events.find(e => e.type === 'trick_scored' && e.name === 'floater');
  assert.ok(land.t - from < 30, 'ended early');
});
test('a flick during the floater takes over from it', () => {
  let from = 0;
  const { events } = floatRide((t, sim) => { if (!from && sim.st.floatT > 0) from = t; return { steer: -30, thumb: 1, swipe: from && t === from + 6 ? 1 : 0 }; });
  assert.ok(events.some(e => e.type === 'air_started'), 'up flick = air off the floater');
  assert.ok(!events.some(e => e.type === 'trick_scored' && e.name === 'floater'));
});
