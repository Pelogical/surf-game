// The barrel (owner decisions 2026-12-05, briefs/owner-direction-2026-12-05-barrel.md). Mechanical checks of the
// rules only: bots here are measurement, not proof of feel.
import test from 'node:test';
import assert from 'node:assert/strict';
import { content } from './helpers.mjs';
import { loadWave, readJson } from '../tools/load-content.mjs';
import { createFree, stepFree, derivedFree, tubeBandHalf, tubePot } from '../prototype/sim/free.js';
import { generateWave } from '../tools/wavegen/wavegen.mjs';
import { keysAt } from '../prototype/sim/fixed.js';
import { loadTrace, traceNames } from '../tools/traces.mjs';
import { holder, noSteer, rideBarrels } from '../tools/barrel-bots.mjs';

const F = content.free, T = F.tube, P = readJson('data/presentation.json').barrel;
const lab = () => loadWave('tube_lab');

// Runs until the rider is covered, steering to the sweet spot; returns the sim mid-barrel.
function covered(wave = lab()) {
  const sim = createFree(content, wave), bot = holder();
  while (!sim.st.inTube && sim.st.mode !== 4) stepFree(sim, bot(sim));
  assert.equal(sim.st.inTube, 1, 'the holder bot gets covered');
  return sim;
}
const steps = (sim, n, inp) => { const ev = []; for (let i = 0; i < n && sim.st.mode !== 4; i++) ev.push(...stepFree(sim, typeof inp === 'function' ? inp(sim) : inp)); return ev; };
const of = (ev, type) => ev.filter(e => e.type === type);

test('barrel: the sweet spot is 35 degrees round the barrel view curve at 1.7 m and 50 degrees at 2.6 m', () => {
  // invert the view's profile: degrees -> face height
  const hFor = deg => { const k = P.profileDegByHQ10; for (let i = 1; i < k.length; i++) if (deg <= k[i][1]) return k[i - 1][0] + (deg - k[i - 1][1]) * (k[i][0] - k[i - 1][0]) / (k[i][1] - k[i - 1][1]); return 1024; };
  assert.equal(P.sweetDeg.atMm, T.sweetAtMm);
  assert.ok(Math.abs(hFor(P.sweetDeg.deg) - T.sweetHQ10) <= 1, `35 deg -> ${hFor(P.sweetDeg.deg)}`);
  assert.ok(Math.abs(hFor(P.sweetDeg.maxDeg) - T.sweetMaxHQ10) <= 1, `50 deg -> ${hFor(P.sweetDeg.maxDeg)}`);
  const at = mm => createFree(content, Object.assign({}, lab(), { heightMm: mm })).tube.sweet;
  assert.equal(at(1700), T.sweetHQ10);
  assert.ok(Math.abs(at(2600) - T.sweetMaxHQ10) <= 1, 'reaches the cap at 2.6 m');
  assert.equal(at(4000), T.sweetMaxHQ10, 'capped above');
  assert.ok(at(2200) > at(1700) && at(2600) > at(2200), 'bigger waves, higher sweet spot');
});

test('barrel: the band is widest at the pull-in and narrows with time covered to a floor', () => {
  const sim = covered();
  const n = sim.tube.narrowTicks;
  assert.equal(tubeBandHalf(sim, 0), T.bandHalfStartHQ10);
  const mid = tubeBandHalf(sim, n >> 1);
  assert.ok(mid < T.bandHalfStartHQ10 && mid > T.bandHalfMinHQ10, `${mid}`);
  assert.equal(tubeBandHalf(sim, n), T.bandHalfMinHQ10);
  assert.equal(tubeBandHalf(sim, n * 10), T.bandHalfMinHQ10, 'never narrower than the floor');
  for (let t = 1; t < n; t++) assert.ok(tubeBandHalf(sim, t) <= tubeBandHalf(sim, t - 1));
});

test('barrel: the drift pushes up the face while covered', () => {
  const sim = covered();
  sim.st.ang = 0; sim.st.hF = sim.tube.sweet * 64; sim.st.tubeSide = 0;
  const h0 = sim.st.hF;
  stepFree(sim, { steer: 0, thumb: 1 });                         // heading stays 0: no climb of its own
  assert.equal(sim.st.ang, 0);
  assert.equal(sim.st.hF - h0, sim.tube.driftF);
  assert.ok(sim.tube.driftF > 0);
});

test('barrel: outside the band a grace timer runs, then a fall; back inside it resets', () => {
  const g = Math.max(1, Math.round(T.graceMs * 60 / 1000));
  const above = sim => { sim.st.ang = 0; sim.st.hF = (sim.tube.sweet + tubeBandHalf(sim, sim.st.tubeT + 1) + 5) * 64 - sim.tube.driftF; };
  // stays just above: falls after the grace
  let sim = covered(), ev = [], n = 0;
  while (sim.st.mode !== 4 && n < 200) { above(sim); ev.push(...stepFree(sim, { steer: 0, thumb: 1 })); n++; }
  assert.equal(of(ev, 'tube_band')[0].edge, 'high');
  assert.equal(of(ev, 'tube_band')[0].inside, 0);
  assert.equal(n, g, `fell after ${n} ticks, grace ${g}`);
  assert.equal(of(ev, 'tube_fall')[0].reason, 'high');
  assert.equal(sim.st.outcome, 5);
  // out for less than the grace, then back in: no fall, the timer resets
  sim = covered(); ev = [];
  for (let i = 0; i < g - 2; i++) { above(sim); ev.push(...stepFree(sim, { steer: 0, thumb: 1 })); }
  sim.st.hF = sim.tube.sweet * 64 - sim.tube.driftF;
  ev.push(...stepFree(sim, { steer: 0, thumb: 1 }));
  assert.equal(sim.st.mode !== 4, true);
  assert.equal(sim.st.tubeGrace, 0);
  assert.deepEqual(of(ev, 'tube_band').map(e => [e.edge, e.inside]), [['high', 0], ['high', 1]]);
});

test('barrel: each fall reason (high, low, foam) ends the ride and loses the pot', () => {
  // high: no steering, the drift carries the rider up the wall
  const a = covered(); steps(a, 60, { steer: 0, thumb: 1 });
  const ea = steps(a, 600, { steer: 0, thumb: 1 });
  assert.equal(of(ea, 'tube_fall')[0].reason, 'high');
  // low: steering hard down the face, the lip lands on you
  const b = covered(); const eb = steps(b, 600, { steer: 127, thumb: 1 });
  assert.equal(of(eb, 'tube_fall')[0].reason, 'low');
  // the lower limit is instant: past the band's bottom by the hard margin, no grace
  const c = covered(); steps(c, 30, holder());
  c.st.hF = (c.tube.sweet - tubeBandHalf(c, c.st.tubeT + 1) - T.hardMarginHQ10 - 4) * 64 - c.tube.driftF; c.st.ang = 0;
  const ec = steps(c, 1, { steer: 0, thumb: 1 });
  assert.equal(of(ec, 'tube_fall')[0].reason, 'low');
  // the upper limit (the lip hit) follows the top of the band and is instant too
  const u = covered(); steps(u, 30, holder());
  u.st.hF = (u.tube.sweet + tubeBandHalf(u, u.st.tubeT + 1) + T.hardMarginHQ10 + 4) * 64 - u.tube.driftF; u.st.ang = 0;
  assert.equal(of(steps(u, 1, { steer: 0, thumb: 1 }), 'tube_fall')[0].reason, 'high');
  // foam: dropping back into the foam ball
  const d = covered(); steps(d, 30, holder());
  const potBefore = tubePot(d);
  d.st.s = d.st.foam + 1000;
  const ed = steps(d, 1, holder());
  assert.equal(of(ed, 'tube_fall')[0].reason, 'foam');
  assert.ok(of(ed, 'tube_fall')[0].lostMilli >= potBefore && potBefore > 0, 'the pot is reported as lost');
  for (const sim of [a, b, c, u, d]) { assert.equal(sim.st.outcome, 5); assert.equal(sim.st.score, 0, 'a fall inside pays nothing'); }
});

test('barrel: a second finger and flicks do nothing while covered', () => {
  const a = covered(), b = covered();
  for (let i = 0; i < 90; i++) { const inp = holder()(a); stepFree(a, inp); stepFree(b, Object.assign({}, inp, { drag: 1, swipe: i % 20 === 5 ? 2 : 0 })); }
  assert.deepEqual([a.st.s, a.st.hF, a.st.v, a.st.mode, a.st.tubeAcc], [b.st.s, b.st.hF, b.st.v, b.st.mode, b.st.tubeAcc]);
});

test('barrel: the pot pays about 20 big hacks for a clean 3 s barrel at depth 0.7 on a 2.0 m wave', () => {
  const sizeQ = keysAt(T.sizeQ10ByWaveMm, 2000), depthQ = Math.round(0.7 * 1024);
  let acc = 0;
  for (let t = 0; t < 180; t++) acc += Math.trunc(Math.trunc(Math.trunc(T.potMilliPerSecond * depthQ / 1024) * sizeQ / 1024) * 1024 / 1024);
  const pot = Math.trunc(acc / 60), hack = F.tricks.turn.baseMilli[2];
  assert.equal(F.tricks.turn.names[2], 'big hack');
  const ratio = pot / hack;
  console.log(`# clean 3 s barrel, depth 0.7, 2.0 m: ${pot} milli = ${ratio.toFixed(2)} x big hack (${hack})`);
  assert.ok(ratio > 19 && ratio < 21, `${ratio}`);
});

test('barrel: the pot counts up every tick inside and banks only on a clean exit', () => {
  const sim = createFree(content, lab()), bot = holder(), ev = [];
  while (sim.st.mode !== 4) ev.push(...stepFree(sim, bot(sim)));
  const pots = of(ev, 'tube_pot'), exit = of(ev, 'tube_exited')[0];
  assert.ok(pots.length > 60);
  for (let i = 1; i < pots.length; i++) assert.ok(pots[i].potMilli >= pots[i - 1].potMilli);
  assert.equal(exit.pointsMilli, pots.at(-1).potMilli);
  const scoreBefore = ev.filter(e => e.type === 'trick_scored' && e.tick < exit.tick).reduce((a, e) => a + e.pointsMilli, 0);
  const exitTick = exit.tick;
  // the score does not move while inside
  assert.ok(ev.filter(e => e.type === 'trick_scored' && e.tick > of(ev, 'tube_entered')[0].tick && e.tick < exitTick).length === 0);
  assert.ok(sim.st.score >= scoreBefore + exit.pointsMilli);
});

test('barrel: a sweet-spot bot exits most barrels and a bot that does not steer falls (held-out tube_lab seeds)', () => {
  const waves = [lab(), ...Array.from({ length: 30 }, (_, i) => generateWave(content, 'tube_lab', 3001 + i))];
  const h = rideBarrels(content, waves, holder), n = rideBarrels(content, waves, noSteer);
  console.log(`# holder: ${h.entered} barrels, ${h.clean} clean exits, ${h.falls} falls ${JSON.stringify(h.reasons)}, mean ${h.meanSec.toFixed(2)} s, mean pot ${Math.round(h.meanPot)} milli`);
  console.log(`# no steer: ${n.entered} barrels, ${n.clean} clean exits, ${n.falls} falls ${JSON.stringify(n.reasons)}, ${n.ridesPast} rode past without a barrel`);
  assert.ok(h.entered >= waves.length, 'the holder gets covered on every wave');
  assert.ok(h.clean / h.entered > 0.5, 'the holder exits most barrels');
  assert.ok(n.entered > 0 && n.clean === 0, 'not steering never comes out clean');
  assert.equal(n.falls, n.entered, 'not steering falls in every barrel it gets');
});

test('barrel: Newport throws barrels on its largest waves only', () => {
  const G = content.breaks.find(b => b.id === 'newport').generator;
  let big = 0, hollow = 0;
  for (let seed = 1; seed <= 300; seed++) {
    const w = generateWave(content, 'newport', seed), has = w.sections.some(s => s.type === 'hollow');
    if (w.heightMm < G.hollowMinHeightMm) assert.ok(!has, `seed ${seed}: ${w.heightMm} mm with a barrel`);
    else { big++; if (has) hollow++; }
    for (const s of w.sections) if (s.type === 'hollow') assert.ok(s.barrelMm >= G.barrelMm[0] && s.barrelMm <= G.barrelMm[1]);
  }
  console.log(`# newport seeds 1-300: ${big} waves at ${G.hollowMinHeightMm} mm or more, ${hollow} with a barrel`);
  assert.ok(hollow > 0 && hollow < big, 'a small share of the big waves');
  const tl = content.breaks.find(b => b.id === 'tube_lab').generator;
  assert.ok(tl.typeWeights.hollow > G.typeWeights.hollow && tl.barrelMm[0] > G.barrelMm[1], 'the bigger break throws more and longer barrels');
  // the stored Newport barrel wave can be ridden through its barrel
  const r = rideBarrels(content, [loadWave('generated/newport-s34')], holder);
  assert.equal(r.clean, 1);
});

test('barrel balance: the same seconds on turns versus in a clean barrel (recorded rides)', () => {
  // points per second of turning in the owner's recorded rides on newport_rep
  let turnTicks = 0, turnPts = 0;
  for (const name of traceNames()) for (const ride of loadTrace(name).rides) {
    if (ride.length < 60) continue;
    const sim = createFree(content, loadWave('newport_rep')), first = ride[0].tick;
    for (let t = 0; sim.st.mode !== 4; t++) {
      const r = t < first - 1 ? { steer: 0 } : ride[t - first + 1];
      if (!r) break;
      if (sim.st.mode === 1 || sim.st.mode === 2) turnTicks++;
      for (const e of stepFree(sim, { steer: r.steer, swipe: r.swipe, thumb: r.thumb, hold: r.thumb && r.steer >= F.input.holdSteer ? 1 : 0 })) if (e.type === 'trick_scored') turnPts += e.pointsMilli;
    }
  }
  const lab = rideBarrels(content, [loadWave('tube_lab')], holder), np = rideBarrels(content, [loadWave('generated/newport-s34')], holder);
  const turnRate = turnPts / (turnTicks / 60);
  console.log(`# recorded rides: ${(turnTicks / 60).toFixed(1)} s in turns and airs for ${turnPts} milli = ${Math.round(turnRate)} milli/s`);
  console.log(`# clean barrel, tube_lab: ${lab.meanSec.toFixed(2)} s for ${Math.round(lab.meanPot)} milli = ${Math.round(lab.meanPot / lab.meanSec)} milli/s`);
  console.log(`# clean barrel, newport-s34: ${np.meanSec.toFixed(2)} s for ${Math.round(np.meanPot)} milli = ${Math.round(np.meanPot / np.meanSec)} milli/s`);
  assert.ok(turnTicks > 0 && lab.clean === 1 && np.clean === 1);
  assert.ok(lab.meanPot / lab.meanSec > turnRate, 'a second in a clean barrel is worth more than a second of turning');
});
