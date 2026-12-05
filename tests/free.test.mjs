// Free-carve control experiment (lean + swipe). Automated checks of mechanics only.
import test from 'node:test';
import assert from 'node:assert/strict';
import { content, newport } from './helpers.mjs';
import { loadWave } from '../tools/load-content.mjs';
import { createFree, stepFree, derivedFree, checksumFree, normAng } from '../prototype/sim/free.js';
import { FreeInput } from '../prototype/app/input.js';
import { readJson } from '../tools/load-content.mjs';

function run(fn, wave = newport(), max = 8000, surfer) { return runOpts(fn, wave, max, { surfer }); }
function runOpts(fn, wave, max, opts) {
  const sim = createFree(content, wave, opts), events = [], trace = [];
  while (sim.st.mode !== 4 && sim.st.tick < max) {
    trace.push({ s: sim.st.s, hF: sim.st.hF, v: sim.st.v, ang: sim.st.ang, z: sim.st.z, mode: sim.st.mode, foam: sim.st.foam });
    events.push(...stepFree(sim, fn(sim.st.tick, sim) || {}));
  }
  return { sim, events, trace, d: derivedFree(sim), of: t => events.filter(e => e.type === t) };
}
// bottom turn, climb, fire `swipe` once the board is above startH and heading up; optional quick taps
const pilot = (swipe, pump, startH = swipe === 1 ? 900 : 640) => { let phase = 0; return (t, sim) => { const st = sim.st, a = normAng(st.ang), o = { lean: 0, tap: pump && t % 8 === 0 ? 1 : 0, swipe: 0 };
  if (st.mode !== 0) return o;
  if (phase === 0) { o.lean = a > -130 ? 1 : 0; if (st.h < 300) phase = 1; } else { o.lean = a < 170 ? -1 : 0; if (st.h > startH && a >= 60) { o.swipe = swipe; phase = 0; } }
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
test('free: riding freely you stay on the wave — the top edge is soft; losing the slot still costs you', () => {
  const up = run(() => ({ lean: -1 }), newport(), 240);
  assert.ok(Math.max(...up.trace.map(t => t.hF / 64)) <= content.free.slot.softTopLimitHQ10, 'leaning up never carries you over the lip');
  assert.notEqual(up.d.outcome, 'fall_lip');
  for (let i = 1; i < up.trace.length; i++) assert.ok(Math.abs(up.trace[i].hF - up.trace[i - 1].hF) < 65536 * 0.05, 'and the edge is smooth, not a wall');
  assert.equal(run(() => ({ drag: 1 })).d.outcome, 'foam');
});
test('free: pumping is removed', () => {
  const taps = run(t => ({ tap: t % 8 === 0 ? 1 : 0 }), newport(), 120), none = run(() => ({}), newport(), 120);
  assert.equal(taps.sim.st.v, none.sim.st.v); assert.equal(taps.of('pump').length, 0);
});
test('free: you stay in the slot, and a finished turn puts you back in it', () => {
  const idle = run(() => ({}), newport(), 1200);
  const gaps = idle.trace.slice(200).map(t => (t.s - t.foam) / 65536);
  assert.ok(Math.max(...gaps) < 12 && Math.min(...gaps) > 5, `idle gap ${Math.min(...gaps).toFixed(1)}..${Math.max(...gaps).toFixed(1)} m`);
  const f = firstTurn(670), end = f.sc.tick + 1;
  const after = f.r.trace[Math.min(f.r.trace.length - 1, end + 70)];
  assert.ok(Math.abs(after.hF / 64 - content.free.slot.hQ10) < 140, 'height returns to the slot line with no input: ' + Math.round(after.hF / 64));
  assert.ok(Math.abs(normAng(after.ang)) < 80, 'pointing down the line');
  for (let i = end + 1; i < end + 70; i++) assert.ok(Math.abs(normAng(f.r.trace[i].ang - f.r.trace[i - 1].ang)) <= 16, 'the return is a smooth arc');
});
const firstTurn = (h, surfer, hold = 0, wave = newport(), loadout = { turn: ['snap', 'snap', 'snap'] }) => { let fired = 0; const p = pilot(2, true, h);
  const sim0 = { surfer, loadout };
  const r = runOpts((t, sim) => { const o = p(t, sim); if (fired) { o.swipe = 0; o.lean = 0; } if (o.swipe) fired = 1; o.hold = fired ? hold : 0; return o; }, wave, 420, sim0);
  const st = r.of('trick_started')[0], sc = r.of('trick_scored')[0], back = sc ? r.trace.findIndex((x, i) => i > sc.tick + (hold ? 5 : 0) && r.trace[i].mode === 0) : -1;
  return { r, st, sc, out: r.d.outcome, fell: r.of('fell')[0], end: back > 0 ? r.trace[back] : null, travel: sc ? (r.trace[st.tick + st.ticks].s - r.trace[st.tick].s) / 65536 : 0 }; };

test('free: top turn — start two thirds up, it peaks at the lip and hands control back at the top', () => {
  const early = firstTurn(450), right = firstTurn(670), late = firstTurn(820);
  assert.ok(early.sc.peakHQ10 < right.sc.peakHQ10 && early.sc.pointsMilli < right.sc.pointsMilli, 'too early turns under the lip for fewer points');
  assert.ok(right.sc.peakHQ10 > 940 && right.sc.peakHQ10 < 1085, 'peak ' + right.sc.peakHQ10);
  assert.ok(right.end.hF / 64 > 850, 'control returns near the top, not at the bottom');
  assert.ok(normAng(right.end.ang) < -80 && normAng(right.end.ang) > -200, 'redirected down the face, ready to boost down');
  assert.equal(late.out, 'fall_lip'); assert.match(late.fell.why, /too late/);
  assert.equal(right.sc.tick - right.st.tick, Math.round(420 * 60 / 1000) - 1, 'the trick lands when the swing ends, before the regather');
});
test('free: turns stay in one spot, and tighter with more skill', () => {
  const s1 = firstTurn(670, { skill: 1 }), s5 = firstTurn(670), s10 = firstTurn(670, { skill: 10 });
  assert.ok(s5.travel < 2.6, `default turn covers ${s5.travel.toFixed(1)} m`);
  assert.ok(s1.travel > s5.travel && s5.travel > s10.travel);
  assert.ok(Math.abs(s1.sc.peakHQ10 - s10.sc.peakHQ10) < 15, 'skill tightens the turn without changing how high it reaches');
});
test('free: style widens the window; speed adds drive', () => {
  assert.equal(firstTurn(790, { style: 1 }).out, 'fall_lip');
  assert.ok(firstTurn(790, { style: 10 }).sc, 'the same late start survives with more style');
  assert.ok(firstTurn(600, { style: 10 }).sc.pointsMilli > firstTurn(600, { style: 1 }).sc.pointsMilli, 'an early start is forgiven more');
  const trim = sp => run(t => ({ tap: t % 8 === 0 ? 1 : 0 }), newport(), 40, { speed: sp }).sim.st.v;
  assert.ok(trim(10) > trim(5) && trim(5) > trim(1));
});
test('free: holding the second tap drags the turn out, down and around', () => {
  const tap = firstTurn(670, undefined, 0), held = firstTurn(670, undefined, 1);
  assert.equal(held.r.of('trick_extended').length, 1); assert.equal(tap.r.of('trick_extended').length, 0);
  assert.ok(held.end.hF / 64 < 600 && held.end.hF < tap.end.hF - 65536 * 0.25, 'ends well down the face, set up for the bottom turn: ' + Math.round(held.end.hF / 64));
  assert.ok(normAng(held.end.ang) < -60, 'heading down the face');
  assert.ok(held.r.sim.st.score > tap.r.sim.st.score, 'worth more');
  const gap = f => { const i = f.end ? f.r.trace.indexOf(f.end) : 0; return i; };
  assert.ok(gap(held) > gap(tap), 'and takes longer, so it needs the room');
});
test('free: every animation has its own completion time and distance, and delivers exactly those', () => {
  const A = content.free.animations.turn;
  for (let i = 1; i < A.length; i++) assert.ok(A[i].durationMs > A[i - 1].durationMs && A[i].distanceMm > A[i - 1].distanceMm && A[i].reachMm > A[i - 1].reachMm);
  for (const a of A.filter(x => x.minWaveHeightMm === 0)) {
    const f = firstTurn(520, undefined, 0, newport(), { turn: [a.id, a.id, a.id] });
    assert.equal(f.st.animation, a.id);
    assert.equal(f.st.ticks, Math.round(a.durationMs * 60 / 1000) + Math.round(a.regatherMs * 60 / 1000), a.id + ' swing plus regather');
    assert.ok(Math.abs(f.travel - a.distanceMm / 1000) < 0.05, `${a.id} covered ${f.travel.toFixed(2)} m, catalogue says ${a.distanceMm / 1000}`);
    const rise = (f.sc.peakHQ10 - f.st.hQ10) / 1024 * f.r.sim.faceLen / 65536;
    assert.ok(Math.abs(rise - a.reachMm / 1000) < 0.08, `${a.id} reached ${rise.toFixed(2)} m up the face`);
  }
});
test('free: the loadout picks the animation for each speed tier', () => {
  const a = firstTurn(600, undefined, 0, newport(), { turn: ['check', 'check', 'check'] }), b = firstTurn(600, undefined, 0, newport(), { turn: ['hack', 'hack', 'hack'] });
  assert.equal(a.st.name, 'check turn'); assert.equal(b.st.name, 'layback hack');
  assert.ok(b.st.ticks > a.st.ticks && b.travel > a.travel);
  assert.throws(() => createFree(content, newport(), { loadout: { turn: ['nope', 'snap', 'hack'] } }));
});
test('free: massive turns need a big wave', () => {
  const big = { turn: ['massive', 'massive', 'massive'] };
  const small = firstTurn(520, undefined, 0, newport(), big);
  assert.equal(small.r.of('animation_too_big').length, 1);
  assert.notEqual(small.st.animation, 'massive', 'a 4.6 ft Newport wave falls back to the biggest turn that fits');
  const hawaii = firstTurn(700, undefined, 0, loadWave('big_wave_test'), big);
  assert.equal(hawaii.r.of('animation_too_big').length, 0);
  assert.equal(hawaii.st.animation, 'massive'); assert.equal(hawaii.st.ticks, 85);
  assert.ok(Math.abs(hawaii.travel - 6) < 0.05); assert.ok(hawaii.sc.pointsMilli > 3000);
});
test('free: airs are timed off the lip; an up double-tap lower down does nothing', () => {
  const air = run(pilot(1, true, 960), newport(), 400), rip = run(pilot(2, true), newport(), 400);
  assert.ok(air.of('air_started').length >= 1 && air.of('air_started').every(e => e.hQ10 >= content.free.air.minHQ10));
  assert.ok(rip.of('trick_started').length >= 1 && rip.of('air_started').length === 0);
  assert.ok(Math.max(...air.trace.map(t => t.z)) > 65536 * 0.3);
  const low = run(t => ({ swipe: t === 20 ? 1 : 0 }), newport(), 60);
  assert.equal(low.of('air_started').length, 0);
  const L = content.free.air.scoreByLaunchH;
  assert.ok(L[0][1] < L[1][1] && L[0][0] === content.free.air.minHQ10, 'launching right off the lip scores more than launching at the bottom of the window');
});
test('free: right trick is a top turn when climbing and a cutback when trimming high; low and flat it does nothing', () => {
  assert.equal(run(pilot(2, true, 640), newport(), 200).of('trick_started')[0].trick, 'turn');
  const cut = run(t => ({ swipe: t === 20 ? 2 : 0 }), newport(), 80);       // start height is 56% up, heading down the line
  assert.equal(cut.of('trick_started')[0].trick, 'cutback');
  assert.ok(Math.abs(normAng(cut.trace[cut.of('trick_scored')[0].tick + 1].ang)) > 380, 'the cutback ends heading back toward the pocket');
  const low = run((t, sim) => ({ lean: t < 20 ? 1 : 0, swipe: sim.st.h < 380 && normAng(sim.st.ang) < 20 && !sim.st.nTricks ? 2 : 0 }), newport(), 60);
  assert.ok(low.of('swipe_missed').length >= 1); assert.equal(low.of('trick_started').length, 0);
});
test('free: no room, no roundhouse — carving all the way back around from the slot ends in the white water', () => {
  let ph = 0;
  const r = run((t, sim) => { const st = sim.st, a = normAng(st.ang), o = { lean: 0, swipe: 0 }; if (st.mode !== 0) return o;
    if (ph === 0) { o.lean = a > -130 ? 1 : 0; if (st.h < 300) ph = 1; }
    else if (ph === 1) { o.lean = a < 150 ? -1 : 0; if (st.h > 600 && a >= 60) { o.swipe = 2; ph = 2; } }
    else o.lean = 1;
    return o; }, newport(), 400);
  assert.equal(r.d.outcome, 'foam');
});
test('free: double-tap left carves back up the face; holding down hand-drags and slows', () => {
  const c = run(t => ({ swipe: t === 20 ? 4 : 0 }), newport(), 60);
  assert.equal(c.of('trick_started')[0].trick, 'carve'); assert.ok(c.trace[50].hF > c.trace[20].hF);
  const drag = run(t => ({ drag: t > 20 ? 1 : 0 }), newport(), 80), none = run(() => ({}), newport(), 80);
  assert.ok(drag.sim.st.v < none.sim.st.v * 0.6); assert.equal(drag.sim.st.dragging, 1);
});
test('free: carried speed decides the trick tier', () => {
  // no drop and no bottom turn: straight up from trim carries the least speed
  const slow = run((t, sim) => ({ steer: -100, swipe: sim.st.h >= 900 && sim.st.mode === 0 ? 1 : 0 }), newport(), 200).of('air_started')[0];
  assert.ok(slow, 'reaches the lip');
  const all = run(pilot(1, true)).of('air_started');
  assert.equal(slow.tier, 0);
  assert.ok(all.some(e => e.tier === 2), 'max speed unlocks the top tier');
  const tiers = new Set(run(pilot(2, true)).of('trick_started').map(e => e.name));
  assert.ok(tiers.has('layback hack'));
});
test('free: movement is continuous through turns, airs and landings', () => {
  for (const sw of [1, 2]) { const r = run(pilot(sw, true));
    for (let i = 1; i < r.trace.length; i++) { const p = r.trace[i - 1], c = r.trace[i];
      assert.ok(Math.abs(c.s - p.s) <= 65536 * 0.25, 's jump'); assert.ok(Math.abs(c.hF - p.hF) <= 65536 * 0.06, 'h jump'); assert.ok(Math.abs(c.ang - p.ang) <= 60, 'heading jump ' + (c.ang - p.ang)); } }
});
test('free input (mocked): one thumb — touch point is neutral, drag steers on a curve, flicks are tricks', () => {
  const inp = new FreeInput(content.free.input);
  inp.pointerDown(1, 300, 200);
  assert.deepEqual(inp.sample(), { lean: 0, steer: 0, tap: 0, swipe: 0, drag: 0, hold: 0, thumb: 1 }, 'wherever the thumb lands is neutral');
  let cur = 300;
  const at = x => { let o; while (cur !== x) { cur += Math.sign(x - cur) * Math.min(8, Math.abs(x - cur)); inp.pointerMove(1, cur, 200); o = inp.sample(); } for (let i = 0; i < 8; i++) o = inp.sample(); return o; };   // slow drag, then held
  const small = at(300 - 24), mid = at(300 - 48), full = at(300 - 200);
  assert.ok(small.steer < 0 && mid.steer < small.steer && full.steer === -127, 'left of the start heads up the wave');
  assert.ok(Math.abs(mid.steer) > Math.abs(small.steer) * 2.5, 'further out turns disproportionately harder');
  assert.equal(small.swipe + mid.swipe, 0, 'slow drags are never tricks');
  assert.ok(at(300 + 48).steer > 0, 'right of the start heads back down');
  // a fast flick right commits a turn and re-centres the thumb there
  inp.sample(); cur = 300 + 48 + 150; inp.pointerMove(1, cur, 200);
  let got = 0; for (let i = 0; i < 3; i++) { const o = inp.sample(); if (o.swipe) got = o.swipe; }
  assert.equal(got, 2);
  assert.equal(inp.sample().steer, 0, 'the end of the flick is the new neutral');
  for (let i = 0; i < 20; i++) inp.sample();
  inp.pointerMove(1, 498, 200 - 150); got = 0; for (let i = 0; i < 3; i++) { const o = inp.sample(); if (o.swipe) got = o.swipe; }
  assert.equal(got, 1, 'flick up = air');
  inp.pointerDown(2, 600, 200); assert.equal(inp.sample().drag, 1, 'second finger = hand drag');
  inp.pointerCancel(2); inp.pointerCancel(1);
  assert.deepEqual(inp.sample(), { lean: 0, steer: 0, tap: 0, swipe: 0, drag: 0, hold: 0, thumb: 0 }, 'lifting the thumb trims');
});
test('free input (mocked): Left/Right/Up double-taps are tricks, Down held drags', () => {
  const k = new FreeInput(content.free.input); const tapKey = c => { k.key(c, true); k.key(c, false); };
  tapKey('ArrowUp'); assert.equal(k.sample().swipe, 0);
  for (let i = 0; i < 5; i++) k.sample();
  tapKey('ArrowUp'); assert.equal(k.sample().swipe, 1, 'second quick Up = air attempt');
  k.key('ArrowDown', true); k.key('ArrowDown', false); k.key('ArrowDown', true); assert.equal(k.sample().swipe, 0, 'double-tap Down is not a trick'); k.key('ArrowDown', false);
  for (const [code, sw] of [['ArrowRight', 2], ['ArrowLeft', 4]]) {
    for (let i = 0; i < 40; i++) k.sample();
    tapKey(code); assert.equal(k.sample().swipe, 0, code + ' single tap is not a trick');
    for (let i = 0; i < 6; i++) k.sample();
    tapKey(code); assert.equal(k.sample().swipe, sw);
    for (let i = 0; i < 40; i++) k.sample();
    tapKey(code); for (let i = 0; i < 30; i++) k.sample(); tapKey(code); assert.equal(k.sample().swipe, 0, code + ' two slow taps are not a double-tap');
  }
  for (let i = 0; i < 40; i++) k.sample();
  k.key('ArrowLeft', true); assert.equal(k.sample().steer, -127); k.key('ArrowLeft', false);
  k.key('ArrowRight', true); k.key('ArrowRight', false); k.key('ArrowRight', true);          // double-tap right, then keep holding
  { const o = k.sample(); assert.deepEqual([o.steer, o.swipe, o.hold], [127, 2, 1], 'second tap still down = hold'); }
  assert.equal(k.sample().hold, 1); k.key('ArrowRight', false); assert.equal(k.sample().hold, 0);
  k.key('ArrowDown', true); assert.equal(k.sample().drag, 1); k.key('ArrowDown', false); assert.equal(k.sample().drag, 0);
});

test('free: assist keeps the surfer connected to the wave', () => {
  const gapMax = fn => { const sim = createFree(content, newport()); let m = 0; while (sim.st.mode !== 4 && sim.st.tick < 1200) { stepFree(sim, fn(sim.st.tick)); if (sim.st.tick > 200) m = Math.max(m, (sim.st.s - sim.st.foam) / 65536); } return m; };
  assert.ok(gapMax(() => ({})) < 16, 'hands off, the board settles within 16 m of the foam');
  assert.ok(gapMax(t => ({ tap: t % 8 === 0 ? 1 : 0 })) < 20, 'even pumping flat out it cannot run away down the line');
  // it acts on speed, never on position: displacement per tick stays bounded and continuous
  const r = run(t => ({ tap: t % 8 === 0 ? 1 : 0 }), newport(), 600);
  for (let i = 1; i < r.trace.length; i++) assert.ok(Math.abs((r.trace[i].s - r.trace[i - 1].s) - (r.trace[Math.max(1, i - 1)].s - r.trace[Math.max(0, i - 2)].s)) < 65536 * 0.02);
});

test('free: one-thumb steering sets a heading, and letting go trims', () => {
  const r = run(t => ({ steer: t < 60 ? -60 : 0 }), newport(), 140);
  const target = Math.trunc(60 * content.free.steer.maxAng / 127);
  assert.ok(normAng(r.trace[30].ang) >= target - 10 && Math.max(...r.trace.slice(0, 60).map(x => normAng(x.ang))) <= target + 1, 'a held offset settles on one heading instead of spinning');
  assert.ok(Math.abs(normAng(r.trace[139].ang)) <= 3, 'neutral returns to trim');
  const maxStep = content.free.turnRate + content.free.slot.softTopTurnRate;   // steering plus the push back from the lip
  for (let i = 1; i < r.trace.length; i++) assert.ok(Math.abs(r.trace[i].ang - r.trace[i - 1].ang) <= maxStep, 'heading never snaps');
  const small = run(() => ({ steer: -20 }), newport(), 30), big = run(() => ({ steer: -110 }), newport(), 30);
  assert.ok(big.trace[29].hF > small.trace[29].hF && small.trace[29].hF > run(() => ({ steer: 0 }), newport(), 30).trace[29].hF);
});
test('free: speed makes sense — gained dropping in, charged through the bottom turn, spent on the climb', () => {
  let ph = 0; const marks = {};
  const r = run((t, sim) => { const st = sim.st; if (ph === 0) { if (st.h < 280) { ph = 1; marks.bottom = st.v; marks.tb = t; } return { steer: 90 }; }
    if (ph === 1) { if (normAng(st.ang) >= 60) { ph = 2; marks.turned = st.v; } return { steer: -90 }; }
    if (ph === 2 && st.h > 800) { ph = 3; marks.top = st.v; marks.carry = st.carry; } return { steer: -90 }; }, newport(), 200);
  const start = content.free.startMmps;
  assert.ok(marks.bottom > start + 600, `dropping in gains speed: ${start} -> ${marks.bottom}`);
  assert.ok(marks.turned > marks.bottom + 600, `the bottom turn charges it further: ${marks.bottom} -> ${marks.turned}`);
  assert.ok(marks.top < marks.turned - 1000, `climbing spends it: ${marks.turned} -> ${marks.top}`);
  assert.ok(marks.carry > marks.top, 'the meter keeps what you carried into the top');
});

test('free: pumping back and forth builds speed, and linked strokes build a chain', () => {
  const FL = content.free.flow;
  const trim = run(() => ({ steer: 0 }), newport(), 600);
  const pump = run(t => ({ steer: Math.floor(t / 28) % 2 ? -75 : 60, thumb: 1 }), newport(), 600);
  const vmax = r => Math.max(...r.trace.map(x => x.v));
  assert.ok(vmax(pump) > vmax(trim) + 1000, `pumping ${vmax(pump)} vs trimming ${vmax(trim)}`);
  const strokes = pump.of('flow');
  assert.ok(strokes.length > 10 && Math.max(...strokes.map(e => e.links)) === FL.maxLinks, 'the chain reaches its cap');
  assert.ok(strokes[3].gainMmps > strokes[0].gainMmps, 'a longer chain is worth more per stroke');
  const slow = run(t => ({ steer: Math.floor(t / (FL.windowTicks + 60)) % 2 ? -75 : 60, thumb: 1 }), newport(), 800).of('flow');
  assert.equal(slow.length, 0, 'swings too far apart are not pumping');
  assert.equal(trim.of('flow').length, 0);
});
test('free: in the flats you lose speed fast unless you pump', () => {
  const coast = run(() => ({ steer: 90 }), newport(), 400);
  assert.equal(coast.d.outcome, 'foam', 'dropping to the flats and coasting gets you caught');
  const pump = run((t, sim) => ({ steer: sim.st.h < 120 ? (Math.floor(t / 16) % 2 ? -70 : 70) : 90, thumb: 1 }), newport(), 400);
  assert.equal(pump.d.outcome, 'riding', 'pumping keeps you alive out there');
});
test('free: you cannot outrun the wave past the forward limit', () => {
  const lim = content.free.limit.aheadMm / 1000 + 0.01;
  for (const surfer of [undefined, { skill: 5, speed: 10, style: 5 }]) {
    const r = run(t => ({ steer: Math.floor(t / 22) % 2 ? -80 : 70 }), newport(), 1500, surfer);
    const worst = Math.max(...r.trace.map(x => (x.s - x.foam) / 65536));
    assert.ok(worst <= lim, `furthest ahead ${worst.toFixed(1)} m`);
  }
  // the limit itself: an impossible speed still stops at it
  const sim = createFree(content, newport()); sim.F = Object.assign({}, sim.F, { vCapMmps: 60000 }); sim.st.v = 50000;
  for (let i = 0; i < 120; i++) { sim.st.v = 50000; stepFree(sim, { steer: 0 }); assert.ok((sim.st.s - sim.st.foam) / 65536 <= lim); }
});
