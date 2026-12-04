// Feel fixes from the first session on a real phone. Thumb paths go through the real input class and
// rules. The paths are synthetic: they stand in for a thumb, they are not recordings of one.
import test from 'node:test';
import assert from 'node:assert/strict';
import { content, newport } from './helpers.mjs';
import { createFree, stepFree, normAng } from '../prototype/sim/free.js';
import { FreeInput } from '../prototype/app/input.js';

const F = content.free;

// thumb(t, sim) -> x (or [x, y]) while touching, null when lifted. Each new touch is its own neutral.
function ride(thumb, ticks, wave = newport()) {
  const sim = createFree(content, wave), inp = new FreeInput(F.input), events = [], trace = [], samples = [];
  let down = false;
  while (sim.st.mode !== 4 && sim.st.tick < ticks) {
    let p = thumb(sim.st.tick, sim);
    if (typeof p === 'number') p = [p, 500];
    if (p && !down) { inp.pointerDown(1, p[0], p[1]); down = true; }
    else if (p) inp.pointerMove(1, p[0], p[1]);
    else if (down) { inp.pointerUp(1); down = false; }
    const i = inp.sample(); samples.push(i);
    events.push(...stepFree(sim, i));
    trace.push({ ang: normAng(sim.st.ang), h: Math.floor(sim.st.hF / 64), v: sim.st.v, mode: sim.st.mode });
  }
  return { sim, events, trace, samples, of: t => events.filter(e => e.type === t) };
}
const wiggle = (amp, period, from = 30) => t => 200 + (t < from ? 0 : Math.round(amp * Math.sin(2 * Math.PI * (t - from) / period)));
// A smooth drop then a smooth climb: the thumb moves 4 points a tick at most, so nothing is a flick.
function line(down, up, release = () => false) {
  let x = 200, ph = 0, gone = false;
  return (t, sim) => {
    const h = sim.st.hF / 64;
    if (t < 20) return x;
    if (ph === 0 && (h < 300 || t > 150)) ph = 1;
    if (ph === 1 && release(h)) gone = true;
    if (gone) return null;
    x += Math.max(-4, Math.min(4, 200 + (ph === 0 ? down : -up) - x));
    return x;
  };
}
const swipes = r => r.samples.filter(s => s.swipe).map(s => s.swipe);

test('flicks: steering corrections and pumping never fire a trick', () => {
  // full lock to full lock over 10 ticks, and a quick correction from neutral to full lock
  const lock = t => (t < 20 ? 200 : t < 40 ? 105 : t < 50 ? 105 + (t - 39) * 19 : t < 70 ? 295 : t < 80 ? 295 - (t - 69) * 19 : 105);
  assert.deepEqual(swipes(ride(lock, 100)), []);
  assert.deepEqual(swipes(ride(t => (t < 20 ? 200 : Math.max(105, 200 - (t - 19) * 24)), 60)), []);
  for (const amp of [15, 30, 45, 55]) for (const period of [14, 20, 28]) assert.deepEqual(swipes(ride(wiggle(amp, period), 200)), [], `wiggle ${amp} pt / ${period} ticks`);
});
test('flicks: a large fast swipe fires, whether the thumb stays down or lifts', () => {
  const swipe = (dx, dy, lift) => t => {
    const k = Math.max(0, Math.min(5, t - 20));
    return lift && t > 25 ? null : [200 + dx * k / 5, 500 + dy * k / 5];
  };
  const far = F.input.flickPt + 20;
  for (const lift of [false, true]) {
    assert.deepEqual(swipes(ride(swipe(far, 0, lift), 60)), [2], 'right, lift=' + lift);
    assert.deepEqual(swipes(ride(swipe(-far, 0, lift), 60)), [4], 'left, lift=' + lift);
    assert.deepEqual(swipes(ride(swipe(0, -far, lift), 60)), [1], 'up, lift=' + lift);
    assert.deepEqual(swipes(ride(swipe(F.input.flickPt - 20, 0, lift), 60)), [], 'too short, lift=' + lift);
  }
});

test('pumping: a small quick wiggle counts strokes and builds speed', () => {
  const mean = r => r.trace.slice(120).reduce((a, x) => a + x.v, 0) / (r.trace.length - 120);
  const still = mean(ride(() => 200, 480));
  for (const amp of [25, 35, 50]) for (const period of [20, 28]) {
    const r = ride(wiggle(amp, period), 480), n = r.of('flow').length, label = `${amp} pt / ${period} ticks`;
    assert.ok(n >= Math.floor(450 / period), `${label}: ${n} strokes`);
    assert.ok(mean(r) > still + 300, `${label}: average ${Math.round(mean(r))} vs still ${Math.round(still)}`);
  }
});
test('pumping: holding still, one slow turn or one correction count nothing', () => {
  const none = (thumb, ticks, label) => assert.equal(ride(thumb, ticks).of('flow').length, 0, label);
  for (const off of [-95, -60, -30, 0, 30, 60, 95]) none(t => (t < 10 ? 200 : Math.max(105, Math.min(295, 200 + off))), 600, 'held at ' + off);
  none(t => (t < 20 ? 200 : Math.max(120, 200 - (t - 20))), 400, 'one slow turn');
  none(t => (t < 20 ? 200 : t < 60 ? 150 : 215), 300, 'one turn and one correction');
  none(wiggle(45, F.flow.windowTicks * 4), 600, 'a slow S');
  none(t => (Math.floor(t / 25) % 2 ? null : 260), 600, 'tapping and lifting');
  none(t => (t < 10 ? 200 : 260 + (t % 4 < 2 ? 3 : -3)), 400, 'a trembling thumb');
});

test('release: the heading is held for a moment, then returns to neutral', () => {
  let at = -1;
  const r = ride((t, sim) => { if (t < 10) return 200; if (t < 22) return 140; if (at < 0) at = t; return null; }, 140);
  const held = r.trace[at - 1].ang;
  assert.ok(held > 40 && r.trace[at - 1].h < F.release.returnAboveHQ10, `heading ${held}, height ${r.trace[at - 1].h}`);
  for (let i = at; i < at + F.release.holdTicks; i++) assert.equal(r.trace[i].ang, held, 'tick ' + (i - at));
  assert.ok(Math.abs(r.trace[at + F.release.holdTicks + 30].ang) < 20, 'then trims');
});
test('release: near the lip the board comes back down instead of parking there', () => {
  for (const H of [840, 900]) {
    let at = -1;
    const path = line(70, 95, h => h > H);
    const r = ride((t, sim) => { const x = path(t, sim); if (x === null && at < 0) at = t; return x; }, 400);
    assert.ok(at > 0, 'reached ' + H);
    assert.ok(r.trace[at + 90].h < F.release.returnAboveHQ10, `released at ${H}: height ${r.trace[at + 90].h} after 1.5 s`);
  }
});

test('speed: a smooth drop and climb reaches the lip fast enough for an air', () => {
  for (const [down, up] of [[50, 70], [70, 70], [70, 95], [95, 95]]) {
    const r = ride(line(down, up), 330);
    const top = r.trace.find(x => x.h >= F.autoAir.minHQ10);
    assert.ok(top, `down ${down} up ${up}: never reached the lip`);
    assert.ok(top.v >= F.autoAir.minMmps, `down ${down} up ${up}: ${top.v} mm/s at the lip`);
  }
});
test('smooth air: arriving fast while steering up launches without a flick', () => {
  const r = ride(line(70, 80), 330), air = r.of('air_started');
  assert.deepEqual(swipes(r), []);
  assert.ok(air.length >= 1, 'launched');
  assert.equal(air[0].smooth, 1);
  assert.ok(r.of('air_landed').length >= 1);
});
test('smooth air: not without speed, a firm push up, or a thumb on the screen', () => {
  assert.equal(ride(t => (t < 5 ? 200 : 105), 200).of('air_started').length, 0, 'straight up from trim');
  assert.equal(ride(line(70, 40), 330).of('air_started').length, 0, 'barely steering up');
  assert.equal(ride(line(70, 95, h => h > 760), 330).of('air_started').length, 0, 'thumb lifted before the lip');
});

test('combos: a flick near the end of a trick starts the next one', () => {
  const C = F.combo;
  const run = lead => {
    const sim = createFree(content, newport()), events = [];
    let sent = false;
    for (let t = 0; t < 300 && sim.st.mode !== 4; t++) {
      const inp = { steer: 0 };
      if (t === 20) inp.swipe = 4;                                     // first trick: a carve
      if (sim.st.mode === 1 && !sent && sim.st.trDur - sim.st.trT === lead) { inp.swipe = 4; sent = true; }
      events.push(...stepFree(sim, inp));
    }
    return { sent, starts: events.filter(e => e.type === 'trick_started'), scores: events.filter(e => e.type === 'trick_scored') };
  };
  const late = run(C.bufferTicks - 2);
  assert.ok(late.sent);
  assert.equal(late.starts.length, 2);
  assert.ok(late.starts[1].tick - late.scores[0].tick <= 2, 'starts straight after the first finishes');
  assert.equal(run(C.bufferTicks + 6).starts.length, 1, 'too early is ignored');
});

// Drag left to climb, then finish with a flick up (drifting right, as a thumb arcs), without lifting.
function climbThenFlick(H, { up = 70, dx = 100, dy = 330, ticks = 10 } = {}) {
  const path = line(70, up);
  let k = -1, x0 = 0;
  return (t, sim) => {
    const x = path(t, sim);
    if (k < 0 && t > 60 && sim.st.ang > 0 && sim.st.hF / 64 >= H) { k = 0; x0 = x; }
    if (k < 0) return x;
    k++;
    const f = Math.min(1, k / ticks);
    return [x0 + dx * f, 500 - dy * f];
  };
}
test('flick air: drag left to climb, flick up, one continuous gesture', () => {
  for (const H of [720, 790, 830, 875]) {
    const r = ride(climbThenFlick(H), 330), air = r.of('air_started');
    assert.deepEqual(swipes(r), [1], `swipes at ${H}`);
    assert.ok(air.length >= 1, `flick at height ${H}: no air`);
    assert.equal(air[0].smooth, 0);
    assert.ok(air[0].hQ10 >= F.air.minHQ10, 'still launches off the lip');
    assert.equal(r.of('trick_started').length, 0);
  }
});
test('flick air: too low on the face is a miss, and says so', () => {
  const r = ride(climbThenFlick(F.air.flickFromHQ10 - 250), 200);
  assert.deepEqual(swipes(r), [1]);
  assert.equal(r.of('air_started').length, 0);
  assert.ok(r.of('swipe_missed').some(e => e.swipe === 1));
});
test('flick air: the follow-through of an up flick does not steer', () => {
  const r = ride(climbThenFlick(830), 330), at = r.samples.findIndex(s => s.swipe === 1);
  assert.ok(at > 0);
  for (let i = at; i < at + 8; i++) assert.equal(r.samples[i].steer, 0, 'tick ' + (i - at));
});
// a left swipe fast enough to be a carve on its own, from t = 20
const leftThen = (upPt, lift) => t => {
  const a = Math.max(0, Math.min(5, t - 20)) / 5, b = Math.max(0, Math.min(5, t - 25)) / 5;
  return lift && t > 25 + (upPt ? 5 : 0) ? null : [260 - 160 * a, 500 - upPt * b];
};
test('flick air: a fast left swipe that turns upward is an air, not a carve', () => {
  assert.deepEqual(swipes(ride(leftThen(170, false), 70)), [1]);
  assert.deepEqual(swipes(ride(leftThen(170, true), 70)), [1], 'lifting at the end');
});
test('flick air: waiting on a carve does not move the neutral point', () => {
  // swipe left past the threshold and keep travelling: afterwards the extra travel still steers up the face
  const r = ride(t => 300 - Math.max(0, Math.min(200, (t - 20) * 32)), 70), at = r.samples.findIndex(s => s.swipe === 4);
  assert.ok(r.samples[at + 2].steer < -20, 'steer ' + r.samples[at + 2].steer);
});
test('flick air: a left swipe on its own is still a carve', () => {
  const held = ride(leftThen(0, false), 70), at = held.samples.findIndex(s => s.swipe);
  assert.deepEqual(swipes(held), [4]);
  assert.ok(at <= 25 + F.input.leftWaitTicks, 'no later than the wait: ' + at);
  const lifted = ride(leftThen(0, true), 70), up = lifted.samples.findIndex(s => s.swipe);
  assert.deepEqual(swipes(lifted), [4]);
  assert.ok(up <= 27, 'lifting ends the wait: ' + up);
});

// boost per second from strokes alone, once the chain is going
function boost(amp, period) {
  const r = ride(wiggle(amp, period), 630), ev = r.of('flow').filter(e => e.tick >= 90);
  return { perSec: ev.reduce((a, e) => a + e.gainMmps, 0) / 9, perStroke: ev.reduce((a, e) => a + e.gainMmps, 0) / ev.length, links: Math.max(0, ...ev.map(e => e.links)), n: ev.length };
}
test('pumping: a wide slow pattern clearly out-earns short quick wiggles', () => {
  const short = boost(35, 20), medium = boost(50, 40), wide = boost(65, 60), wider = boost(75, 72);
  assert.ok(short.n > 0 && short.perSec > 0, 'short wiggles still count');
  assert.ok(medium.perSec > short.perSec * 1.2, `medium ${medium.perSec} vs short ${short.perSec}`);
  assert.ok(wide.perSec > short.perSec * 2, `wide ${wide.perSec} vs short ${short.perSec}`);
  assert.ok(wider.perSec > short.perSec * 2, `wider ${wider.perSec} vs short ${short.perSec}`);
  assert.ok(wide.perStroke > short.perStroke * 5);
});
test('pumping: slow wide strokes still link into a chain', () => {
  for (const period of [90, 110]) {
    const r = boost(65, period);
    assert.equal(r.links, F.flow.maxLinks, `full cycle of ${period} ticks: ${r.links} links`);
  }
});
test('pumping: one drop, climb and turn back down is a line, not pumping', () => {
  for (const up of [70, 95]) {
    // drop, climb, then steer back down once near the top
    let x = 200, ph = 0;
    const r = ride((t, sim) => {
      const h = sim.st.hF / 64;
      if (t < 20) return x;
      if (ph === 0 && (h < 300 || t > 150)) ph = 1;
      if (ph === 1 && h > 800) ph = 2;
      x += Math.max(-4, Math.min(4, 200 + (ph === 0 ? 70 : ph === 1 ? -up : 40) - x));
      return x;
    }, 200);
    assert.equal(r.of('flow').length, 0, 'up ' + up);
  }
});
