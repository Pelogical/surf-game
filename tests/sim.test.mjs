import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { content, newport, tubeLab, scripted, ride, segments, AIM } from './helpers.mjs';
import { makeBot } from '../prototype/bots/bots.js';
import { makeReplay, verifyReplay } from '../prototype/sim/replay.js';
import { createSim, step, speedToVel, MODE, checksum } from '../prototype/sim/sim.js';
import { validateAll } from '../tools/validate-data.mjs';
import { ROOT } from '../tools/load-content.mjs';

const none = () => ({ down: 0, aim: 0 });

test('timing windows are quantised to 60 Hz ticks as documented', () => {
  const sim = createSim(content, newport());
  assert.deepEqual([sim.cfg.wPerfect, sim.cfg.wGood, sim.cfg.wOk], [3, 7, 12]);   // 50, 116.7, 200 ms
});

test('01 identical inputs produce identical simulation results', () => {
  for (const wave of [newport(), tubeLab()]) {
    const a = ride(wave, makeBot('expert', 3)), b = ride(wave, makeBot('expert', 3));
    assert.equal(a.trace.length, b.trace.length);
    assert.deepEqual(a.trace.map(t => t.sum), b.trace.map(t => t.sum));
    assert.equal(a.sim.st.score, b.sim.st.score);
  }
});

test('02 replay reproduces the original final score and checksum', () => {
  const a = ride(tubeLab(), makeBot('expert', 11));
  const replay = JSON.parse(JSON.stringify(makeReplay(content, a.sim, a.inputs)));
  const v = verifyReplay(content, replay);
  assert.equal(v.ok, true);
  assert.equal(v.scoreMilli, a.sim.st.score);
  const tampered = JSON.parse(JSON.stringify(replay)); tampered.inputs[1][0] += 9;
  assert.equal(verifyReplay(content, tampered).ok, false);
  assert.equal(verifyReplay(content, { ...replay, dataHash: 'deadbeef' }).reason, 'dataHash mismatch');
  assert.equal(verifyReplay(content, { ...replay, simVersion: '9.9.9' }).reason, 'simVersion mismatch');
});

test('03 actual progress increases with travel speed', () => {
  const sim = createSim(content, newport());
  let last = -1;
  for (let sp = 0; sp <= 100; sp += 5) { const v = speedToVel(sim.cfg, sp * 256); assert.ok(v > last); last = v; }
  // speed 0 and 100 map to the documented velocities (3 and 13 m/s) within one unit per tick
  assert.ok(Math.abs(speedToVel(sim.cfg, 0) * 60 / 65536 - 3) < 0.001);
  assert.ok(Math.abs(speedToVel(sim.cfg, 25600) * 60 / 65536 - 13) < 0.001);
  // and through gameplay: pumping covers more distance than not pumping
  const pumps = segments([[10, 13], [34, 37], [58, 61], [82, 85]]);
  const a = ride(newport(), none), b = ride(newport(), pumps);
  assert.ok(b.trace[120].s > a.trace[120].s);
  // per-tick displacement while riding equals the velocity for that tick's speed
  for (let i = 1; i < 100; i++) assert.equal(a.trace[i + 1].s - a.trace[i].s, speedToVel(sim.cfg, a.trace[i].speedQ));
});

test('04 maneuvers enter and exit without teleportation', () => {
  const vMax = speedToVel(createSim(content, newport()).cfg, 25600);
  for (const [wave, bot] of [[newport(), 'perfect'], [newport(), 'novice'], [tubeLab(), 'perfect'], [tubeLab(), 'expert']]) {
    const r = ride(wave, makeBot(bot, 5));
    assert.ok(r.of('maneuver_released').length > 0);
    for (let i = 1; i < r.trace.length; i++) {
      const p = r.trace[i - 1], c = r.trace[i];
      assert.ok(Math.abs(c.s - p.s) <= vMax, `s jump at tick ${c.tick}`);
      assert.ok(Math.abs(c.h - p.h) <= 120, `h jump ${c.h - p.h} at tick ${c.tick}`);
      assert.ok(Math.abs(c.z - p.z) <= 65536 * 0.12, `z jump at tick ${c.tick}`);
    }
  }
});

test('05 no-input Newport ride finishes attached with no score', () => {
  const r = ride(newport(), none);
  assert.ok(['completed', 'closeout'].includes(r.d.outcome));
  assert.equal(r.sim.st.score, 0);
  for (const t of r.trace.slice(0, -120)) assert.ok(t.s - t.foam > 4 * 65536, 'stays clear of the foam before the closeout');
});

test('06 short taps generate speed; spam is worth less than rhythm', () => {
  const rhythm = ride(newport(), segments([[10, 13], [34, 37], [58, 61]]));
  const gains = rhythm.of('pump').map(e => e.gainQ8);
  assert.equal(gains.length, 3);
  assert.ok(gains.every(g => g > 0));
  assert.ok(rhythm.trace[62].speedQ > ride(newport(), none).trace[62].speedQ);
  const spam = ride(newport(), segments([[10, 12], [14, 16], [18, 20], [22, 24], [26, 28], [30, 32], [34, 36], [38, 40], [42, 44], [46, 48], [50, 52], [54, 56], [58, 60]]));
  const sum = r => r.of('pump').filter(e => e.tick > 13 && e.tick <= 61).reduce((a, e) => a + e.gainQ8, 0);
  assert.ok(sum(spam) < sum(rhythm) * 0.6, `spam ${sum(spam)} vs rhythm ${sum(rhythm)}`);
});

test('07 holding loads a move', () => {
  const r = ride(newport(), segments([[20, 90]]));
  const started = r.of('load_started')[0];
  assert.equal(started.tick, 30);                       // tap threshold (10 ticks) after the press
  assert.equal(r.trace[20 + 48 + 1].load, 1024);        // full after the 0.8 s interval
  assert.ok(r.trace[20 + 24 + 1].load > 400 && r.trace[20 + 24 + 1].load < 600);
  assert.ok(r.trace[85].h < r.trace[20].h - 200, 'surfer drops into a bottom turn while loading');
  assert.equal(r.of('maneuver_released').filter(e => e.tick < 90).length, 0, 'nothing executes until release');
  assert.equal(r.of('maneuver_released')[0].tick, 90);
});

test('08 changing aim changes the trajectory', () => {
  const peak = aim => { const r = ride(newport(), segments([[20, 80, aim]])); return { move: r.of('maneuver_released')[0].move, top: Math.max(...r.trace.slice(80, 140).map(t => t.h)) }; };
  const hi = peak(127), midHi = peak(60), mid = peak(0), low = peak(-127);
  assert.equal(hi.move, 'snap'); assert.equal(midHi.move, 'snap'); assert.equal(mid.move, 'carve'); assert.equal(low.move, 'drive');
  assert.ok(hi.top > midHi.top && midHi.top > mid.top && mid.top > low.top, JSON.stringify([hi, midHi, mid, low]));
});

test('09 incorrect timing produces weaker results', () => {
  const run = offset => { const r = ride(newport(), scripted([{ sec: 1, aim: AIM.high, offset }])); return { grade: r.of('maneuver_grade')[0].grade, pts: r.of('maneuver_landed')[0].pointsMilli, ret: r.events.find(e => e.type === 'speed_changed' && e.reason === 'release_return')?.deltaQ8 || 0 }; };
  const perfect = run(0), good = run(5), ok = run(10), off = run(18);
  assert.deepEqual([perfect.grade, good.grade, ok.grade, off.grade], ['perfect', 'good', 'ok', 'off']);
  assert.ok(perfect.pts > good.pts && good.pts > ok.pts && ok.pts > off.pts);
  assert.ok(perfect.ret > good.ret && good.ret > ok.ret && ok.ret > off.ret);
  assert.equal(off.pts, 0);
  const early = run(-10);
  assert.equal(early.grade, 'ok');
  // a mistimed turn bogs; it never ends the ride
  const r = ride(newport(), scripted([{ sec: 1, aim: AIM.high, offset: 18 }]));
  assert.ok(['completed', 'closeout'].includes(r.d.outcome));
});

test('10 successful release creates acceleration', () => {
  const r = ride(newport(), scripted([{ sec: 1, aim: AIM.high }]));
  const rel = r.of('maneuver_released')[0], grade = r.of('maneuver_grade')[0];
  const before = r.trace[rel.tick].speedQ, after = r.trace[grade.tick + 1].speedQ;
  assert.ok(after > before + 1024, `speed ${before} -> ${after}`);
  // and it shows up as displacement, not just a number
  const stepBefore = r.trace[rel.tick].s - r.trace[rel.tick - 1].s;
  const land = r.of('maneuver_landed')[0].tick;
  const stepAfter = r.trace[land + 3].s - r.trace[land + 2].s;
  assert.ok(stepAfter > stepBefore);
});

test('11 wrong-section and off-section maneuvers remain responsive', () => {
  // a carve (prefers open wall / bowl) on the crumble section still executes and scores, at reduced affinity
  const wrong = ride(newport(), scripted([{ sec: 3, aim: AIM.mid }]));
  const right = ride(newport(), scripted([{ sec: 3, aim: AIM.high }]));
  assert.equal(wrong.of('maneuver_released')[0].move, 'carve');
  assert.ok(wrong.of('maneuver_landed')[0].pointsMilli > 0);
  assert.ok(wrong.of('maneuver_landed')[0].pointsMilli < right.of('maneuver_landed')[0].pointsMilli);
  // released nowhere near a sweet spot: still a full trajectory, small score, speed returned
  const free = ride(newport(), segments([[20, 80, 0]]));
  assert.equal(free.of('maneuver_grade')[0].grade, 'free');
  assert.ok(free.of('maneuver_landed')[0].pointsMilli > 0);
  assert.ok(Math.max(...free.trace.slice(80, 140).map(t => t.h)) > 600);
  // high aim with no ramp in reach falls back to a snap rather than doing nothing
  assert.equal(ride(newport(), segments([[20, 80, 127]])).of('maneuver_released')[0].move, 'snap');
});

test('12 air rotation and landing inputs work', () => {
  const air = hold => ride(newport(), scripted([{ sec: 2, aim: AIM.high, air: hold }]));
  const straight = air(0), spin = air(30), held = air(999), partial = air(14);
  assert.equal(straight.of('air_started').length, 1);
  assert.deepEqual([straight.of('air_landed')[0].quality, straight.of('air_landed')[0].spins], ['clean', 0]);
  assert.deepEqual([spin.of('air_landed')[0].quality, spin.of('air_landed')[0].spins], ['clean', 1]);
  assert.ok(spin.of('air_landed')[0].pointsMilli > straight.of('air_landed')[0].pointsMilli);
  assert.notEqual(held.of('air_landed')[0].quality, 'clean', 'never letting go is not a clean landing');
  assert.equal(partial.of('air_landed')[0].quality, 'fall', 'a half rotation is a serious landing mistake');
  assert.equal(partial.d.outcome, 'fall_air');
  assert.ok(Math.max(...straight.trace.map(t => t.z)) > 65536 * 0.5, 'actually leaves the water');
});

const inTube = after => ride(tubeLab(), scripted([{ sec: 1, aim: AIM.low }], after));

test('13 tube pumping changes visible pocket position', () => {
  const neutral = inTube(none);
  const entered = neutral.of('tube_entered')[0];
  assert.ok(entered && entered.via === 'entry_move');
  const t0 = entered.tick + 5;
  const pumping = inTube(t => ({ down: t >= t0 && t < t0 + 90 && (t - t0) % 15 < 3 ? 1 : 0, aim: 0 }));
  assert.ok(pumping.of('tube_pumped').length >= 5);
  const depth = (r, t) => r.trace[t].foam - r.trace[t].s;   // larger = further behind the mouth
  assert.ok(depth(pumping, t0 + 90) < depth(neutral, t0 + 90) - 65536 * 0.5, 'pumps move the surfer toward the mouth');
});

test('14 holding in the tube produces a stall', () => {
  const neutral = inTube(none);
  const t0 = neutral.of('tube_entered')[0].tick + 5;
  const holding = inTube(t => ({ down: t >= t0 && t < t0 + 90 ? 1 : 0, aim: 0 }));
  assert.ok(holding.trace[t0 + 90].speedQ < neutral.trace[t0 + 90].speedQ);
  assert.ok(holding.trace[t0 + 90].s < neutral.trace[t0 + 90].s - 65536 * 0.5, 'the pocket deepens around a stalling surfer');
  // holding for good gets clipped by the foam ball
  const clipped = inTube(t => ({ down: t >= t0 ? 1 : 0, aim: 0 }));
  assert.equal(clipped.of('tube_exited')[0].clean, 0);
  assert.equal(clipped.d.outcome, 'fall_tube');
  // doing nothing drifts out cleanly
  assert.equal(neutral.of('tube_exited')[0].clean, 1);
});

test('15 the foam can overtake a slow surfer', () => {
  const r = ride(newport(), segments([[30, 100000]]));
  assert.equal(r.d.outcome, 'foam');
  assert.ok(r.of('stall_started').length === 1);
});

test('16 input buffering and links work', () => {
  // find the first move's exit tick, then press during it and release inside the final 0.2 s
  const base = ride(newport(), scripted([{ sec: 1, aim: AIM.high }]));
  const rel = base.of('maneuver_released')[0].tick, exit = base.of('maneuver_landed')[0].tick;
  const first = base.inputs.filter(i => i[0] <= rel);
  const prefix = tick => { let cur = { down: 0, aim: 0 }; for (const i of first) if (i[0] <= tick) cur = { down: i[1], aim: i[2] }; return cur; };
  const linked = ride(newport(), t => t <= rel ? prefix(t) : (t >= exit - 30 && t < exit - 5 ? { down: 1, aim: 0 } : { down: 0, aim: 0 }));
  assert.equal(linked.of('release_buffered').length, 1);
  const second = linked.of('maneuver_released')[1];
  assert.equal(second.linked, 1);
  assert.equal(second.tick, exit, 'buffered release executes on the exit tick');
  assert.ok(second.load > 400, 'load accumulated during the previous move is kept');
  assert.ok(linked.events.some(e => e.type === 'speed_changed' && e.reason === 'link'));
  // released too early in the move: not ignored, converted to a reduced pump
  const early = ride(newport(), t => t <= rel ? prefix(t) : (t >= rel + 3 && t < rel + 16 ? { down: 1, aim: 0 } : { down: 0, aim: 0 }));
  assert.equal(early.of('release_early').length, 1);
  assert.equal(early.of('maneuver_released').length, 1);
  // holding through the exit keeps loading and releases normally afterwards
  const through = ride(newport(), t => t <= rel ? prefix(t) : (t >= exit - 20 && t < exit + 20 ? { down: 1, aim: 0 } : { down: 0, aim: 0 }));
  assert.equal(through.of('maneuver_released')[1].tick, exit + 20);
  assert.equal(through.of('maneuver_released')[1].linked, 0);
});

test('18 camera and effects cannot change simulation outcomes', () => {
  // behavioural: consuming events and reading derived state every tick changes nothing
  const a = ride(newport(), makeBot('expert', 9));
  const sim = createSim(content, newport()); const bot = makeBot('expert', 9);
  while (sim.st.mode !== MODE.DONE) step(sim, bot(sim.st.tick, sim));
  assert.equal(checksum(sim), checksum(a.sim));
  // structural: presentation code never assigns into simulation state, and the sim never imports it
  for (const f of ['prototype/app/render.js', 'prototype/app/input.js']) {
    const src = readFileSync(ROOT + '/' + f, 'utf8');
    assert.equal(/\b(st|sim\.st|sim\.cfg|cfg)\.[A-Za-z]+\s*(=(?!=)|\+=|-=|\+\+|--)/.test(src), false, f + ' writes simulation state');
  }
  for (const f of ['sim.js', 'fixed.js', 'prng.js', 'hash.js', 'replay.js']) {
    const src = readFileSync(ROOT + '/prototype/sim/' + f, 'utf8');
    assert.equal(/Math\.random|Date\.|performance\.|\.\.\/app\//.test(src), false, f + ' uses a non-deterministic or presentation dependency');
  }
});

test('19 repeated maneuvers receive the variety penalty', () => {
  const second = firstAim => ride(newport(), scripted([{ sec: 0, aim: firstAim }, { sec: 1, aim: AIM.high }])).of('maneuver_landed');
  const varied = second(AIM.mid), repeated = second(AIM.high);
  assert.deepEqual(varied.map(e => e.move), ['carve', 'snap']);
  assert.deepEqual(repeated.map(e => e.move), ['snap', 'snap']);
  assert.deepEqual([varied[1].grade, repeated[1].grade], ['perfect', 'perfect']);
  const ratio = repeated[1].pointsMilli / varied[1].pointsMilli;
  assert.ok(ratio > 0.5 && ratio < 0.7, `repeat is worth ${ratio.toFixed(2)} of a fresh move (table says 0.60)`);
});

test('20 wave and move data references are valid', () => {
  assert.deepEqual(validateAll(), []);
});
