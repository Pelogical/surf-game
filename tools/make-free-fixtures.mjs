// Golden fixtures for the free-carve rules: recorded inputs plus the state checksum after every tick.
// A port (Swift, Godot, ...) replays the inputs and must reproduce every checksum.
//   node tools/make-free-fixtures.mjs
// Every ride in tests/traces also becomes a rules fixture here and a touch fixture in tests/fixtures/touch
// (what the input class makes of the recorded finger), which the app's ThumbInput must match.
import { writeFileSync, mkdirSync } from 'node:fs';
import { loadContent, readJson } from './load-content.mjs';
import { createFree, stepFree, checksumFree, normAng, FREE_OUTCOMES, tubeBandHalf } from '../prototype/sim/free.js';
import { prngSeed, prngInt, prngRange } from '../prototype/sim/prng.js';
import { loadTrace, traceNames, replayTouches } from './traces.mjs';
import { holder } from './barrel-bots.mjs';

const content = loadContent();
const out = new URL('../tests/fixtures/free/', import.meta.url).pathname;
mkdirSync(out, { recursive: true });

// drop to the bottom, carve up, fire `swipe` above `startH` while heading up
const thumb = (swipe, startH, hold = 0) => { let ph = 0; return (t, sim) => { const st = sim.st, a = normAng(st.ang), o = { steer: 0, hold };
  if (st.mode !== 0) return o;
  if (ph === 0) { o.steer = 90; if (st.h < 300) ph = 1; } else { o.steer = -100; if (st.h > startH && a >= 60) { o.swipe = swipe; ph = 0; } }
  return o; }; };
const leanPilot = (swipe, startH) => { let ph = 0; return (t, sim) => { const st = sim.st, a = normAng(st.ang), o = { lean: 0 };
  if (st.mode !== 0) return o;
  if (ph === 0) { o.lean = a > -130 ? 1 : 0; if (st.h < 300) ph = 1; } else { o.lean = a < 170 ? -1 : 0; if (st.h > startH && a >= 60) { o.swipe = swipe; ph = 0; } }
  return o; }; };
const fuzz = (seed, useLean) => { const r = prngSeed(seed); let steer = 0, lean = 0, until = 0, hold = 0; return t => {
  if (t >= until) { until = t + prngRange(r, 4, 50); steer = prngRange(r, -127, 127); lean = prngRange(r, -1, 1); hold = prngInt(r, 3) === 0 ? 1 : 0; }
  const roll = prngInt(r, 40), o = { hold, thumb: until % 3 === 0 ? 0 : 1, drag: prngInt(r, 60) === 0 ? 1 : 0, tap: prngInt(r, 9) === 0 ? 1 : 0, swipe: roll === 0 ? 1 : roll === 1 ? 2 : roll === 2 ? 4 : 0 };
  if (useLean) o.lean = lean; else o.steer = steer;
  return o; }; };

const cases = [
  ['idle', 'newport_rep', {}, () => ({})],
  ['thumb_turns', 'newport_rep', {}, thumb(2, 640)],
  ['thumb_turns_held', 'newport_rep', {}, thumb(2, 640, 1)],
  ['thumb_late_turn', 'newport_rep', {}, thumb(2, 990)],
  ['thumb_airs', 'newport_rep', {}, thumb(1, 900)],
  ['lean_turns', 'newport_rep', {}, leanPilot(2, 640)],
  ['lean_airs', 'newport_rep', {}, leanPilot(1, 900)],
  ['cutback_carve', 'newport_rep', {}, (t, sim) => ({ steer: sim.st.h > 600 ? 20 : -60, swipe: t % 97 === 40 ? 2 : t % 131 === 70 ? 4 : 0, drag: t % 300 > 280 ? 1 : 0 })],
  ['hand_drag_into_foam', 'newport_rep', {}, () => ({ steer: 0, drag: 1 })],
  ['pump_back_and_forth', 'newport_rep', {}, t => ({ steer: Math.floor(t / 26) % 2 ? -75 : 60, thumb: 1 })],
  ['pump_small_wiggle', 'newport_rep', {}, t => ({ steer: [0, 8, 15, 20, 21, 20, 15, 8, 0, -8, -15, -20, -21, -20, -15, -8][t % 16], thumb: 1 })],
  ['pump_slow_no_chain', 'newport_rep', { surfer: { skill: 5, speed: 9, style: 5 } }, t => ({ steer: Math.floor(t / 150) % 2 ? -75 : 60, thumb: 1 })],
  ['flats_coast', 'newport_rep', {}, () => ({ steer: 90 })],
  ['flats_pump', 'newport_rep', {}, (t, sim) => ({ steer: sim.st.h < 120 ? (Math.floor(t / 16) % 2 ? -70 : 70) : 90, thumb: 1 })],
  ['climb_only', 'newport_rep', {}, () => ({ lean: -1 })],
  ['smooth_line_air', 'newport_rep', {}, (t, sim) => ({ steer: t < 20 ? 0 : sim.st.low ? -95 : sim.st.tick < 200 ? 80 : -95, thumb: 1 })],
  ['release_low_and_high', 'newport_rep', {}, (t, sim) => (t % 90 < 45 ? { steer: sim.st.h > 600 ? 40 : -80, thumb: 1 } : { steer: 0 })],
  ['pump_wide_slow', 'newport_rep', {}, t => ({ steer: Math.round(65 * Math.sin(2 * Math.PI * t / 66)), thumb: 1 })],
  ['flick_air_early', 'newport_rep', {}, (t, sim) => ({ steer: t < 20 ? 0 : sim.st.low ? -95 : sim.st.tick < 200 ? 80 : -75, thumb: 1, swipe: sim.st.low && sim.st.mode === 0 && sim.st.h >= 780 && normAng(sim.st.ang) >= 40 && sim.st.airWait === 0 ? 1 : 0 })],
  ['flick_air_expires', 'newport_rep', {}, t => ({ steer: t < 20 ? 0 : -60, thumb: 1, swipe: t === 30 || t === 60 ? 1 : 0 })],
  ['combo_buffer', 'newport_rep', {}, (t, sim) => ({ steer: 0, thumb: 1, swipe: t === 20 || (sim.st.mode === 1 && sim.st.trDur - sim.st.trT === 8) ? 4 : sim.st.mode === 2 && sim.st.airTicks - sim.st.airT === 6 ? 2 : 0 })],
  ['floater_gentle', 'newport_rep', {}, () => ({ steer: -30, thumb: 1 })],
  ['floater_early_exit', 'newport_rep', {}, (t, sim) => ({ steer: sim.st.floatT > 6 ? 90 : -30, thumb: 1 })],
  ['floater_flick_air', 'newport_rep', {}, (t, sim) => ({ steer: -30, thumb: 1, swipe: sim.st.floatT === 6 ? 1 : 0 })],
  ['floater_flick_carve', 'newport_rep', {}, (t, sim) => ({ steer: -60, thumb: 1, swipe: sim.st.floatT === 8 ? 4 : 0 })],
  ['turn_then_takeover', 'newport_rep', {}, (t, sim) => ({ steer: sim.st.driveT > 0 && sim.st.driveT < 15 ? -90 : t < 40 ? 60 : -80, thumb: 1, swipe: sim.st.mode === 0 && sim.st.driveT === 0 && t > 40 && sim.st.h >= 620 && normAng(sim.st.ang) >= 60 ? 2 : 0 })],
  ['tube_low_line', 'tube_lab', {}, (t, sim) => ({ steer: sim.st.h > 420 ? 60 : sim.st.h < 300 ? -40 : 0, drag: sim.st.s - sim.st.foam > 65536 * 5 ? 1 : 0 })],
  // the barrel (rules 0.15.0): a clean ride through, each fall reason, and a second finger and flicks inside
  ['barrel_clean', 'tube_lab', {}, (() => { const b = holder(); return (t, sim) => b(sim); })()],
  ['barrel_newport', 'generated/newport-s34', {}, (() => { const b = holder(); return (t, sim) => b(sim); })()],
  ['barrel_fall_high', 'tube_lab', {}, (() => { const b = holder(); return (t, sim) => (sim.st.inTube ? { steer: 0, thumb: 1 } : b(sim)); })()],
  ['barrel_fall_low', 'tube_lab', {}, (() => { const b = holder(); return (t, sim) => (sim.st.inTube && sim.st.tubeT > 40 ? { steer: 127, thumb: 1 } : b(sim)); })()],
  ['barrel_fall_foam', 'tube_lab', {}, (() => { const b = holder(sim => (sim.st.inTube ? Math.round(tubeBandHalf(sim, sim.st.tubeT + 20) * 0.85) : 0)); return (t, sim) => b(sim); })()],
  ['barrel_drag_flicks', 'tube_lab', {}, (() => { const b = holder(); return (t, sim) => Object.assign(b(sim), { drag: sim.st.inTube ? 1 : 0, swipe: sim.st.inTube && t % 37 === 0 ? (t % 3 ? 2 : 1) : 0, hold: t % 2 }); })()],
  ['big_wave_gouges', 'big_wave_test', { surfer: { skill: 9, speed: 8, style: 2 }, loadout: { turn: ['hack', 'gouge', 'massive'] } }, thumb(2, 640, 1)],
  ['small_wave_big_loadout', 'newport_rep', { surfer: { skill: 1, speed: 10, style: 10 }, loadout: { turn: ['gouge', 'massive', 'massive'] } }, thumb(2, 640)],
  ['fuzz_thumb_a', 'generated/newport-s1002', {}, fuzz(11, false)],
  ['fuzz_thumb_b', 'tube_lab', { surfer: { skill: 8, speed: 3, style: 7 } }, fuzz(12, false)],
  ['fuzz_lean', 'generated/newport-s1003', { surfer: { skill: 2, speed: 9, style: 4 } }, fuzz(13, true)],
  ['fuzz_big', 'big_wave_test', { loadout: { turn: ['snap', 'gouge', 'massive'] } }, fuzz(14, false)],
];

// the phone traces: recorded inputs into the rules, recorded finger into the input class
const touchOut = new URL('../tests/fixtures/touch/', import.meta.url).pathname;
mkdirSync(touchOut, { recursive: true });
const touchIndex = [];
for (const trace of traceNames()) loadTrace(trace).rides.forEach((ride, k) => {
  if (ride.length < 60) return;
  const name = `${trace.replace('-', '_')}_ride${k}`, first = ride[0].tick, hold = content.free.input.holdSteer;
  cases.push([name, 'newport_rep', {}, t => {
    if (t < first - 1) return { steer: 0 };
    const r = ride[t - first + 1];
    return r ? { steer: r.steer, swipe: r.swipe, thumb: r.thumb, hold: r.thumb && r.steer >= hold ? 1 : 0 } : null;
  }]);
  const expected = [];
  replayTouches(ride, content.free.input, s => expected.push([s.steer, s.swipe, s.thumb, s.hold]));
  writeFileSync(`${touchOut}${name}.json`, JSON.stringify({ name, pad: first - 1, touches: ride.map(r => (r.x === null ? null : [r.x, r.y, r.lx, r.ly])), expected }));
  touchIndex.push(name);
});
writeFileSync(`${touchOut}index.json`, JSON.stringify({ cases: touchIndex }));

const index = [];
for (const [name, waveId, opts, pilot] of cases) {
  const wavePath = `data/waves/${waveId}.json`, wave = readJson(wavePath);
  const sim = createFree(content, wave, opts), inputs = [], checksums = [], events = [];
  while (sim.st.mode !== 4 && sim.st.tick < 6000) {
    const i = pilot(sim.st.tick, sim);
    if (i === null) break;                         // a recording ran out
    const rec = [i.lean | 0, i.steer === undefined ? null : i.steer | 0, i.tap | 0, i.swipe | 0, i.drag | 0, i.hold | 0, i.thumb | 0];
    inputs.push(rec);
    const inp = { lean: rec[0], tap: rec[2], swipe: rec[3], drag: rec[4], hold: rec[5], thumb: rec[6] }; if (rec[1] !== null) inp.steer = rec[1];
    for (const e of stepFree(sim, inp)) events.push([e.tick, e.type, e.pointsMilli === undefined ? -1 : e.pointsMilli]);
    checksums.push(checksumFree(sim));
  }
  const st = sim.st;
  writeFileSync(`${out}${name}.json`, JSON.stringify({ name, rulesVersion: content.free.rulesVersion, wave: wavePath, opts, inputs, checksums, events,
    final: { tick: st.tick, outcome: FREE_OUTCOMES[st.outcome], score: st.score, nTricks: st.nTricks, s: st.s, hF: st.hF, v: st.v, ang: st.ang } }));
  index.push(name);
  console.log(name.padEnd(24), String(st.tick).padStart(5), FREE_OUTCOMES[st.outcome].padEnd(10), 'score', st.score, 'tricks', st.nTricks, [...new Set(events.map(e => e[1]))].join(','));
}
writeFileSync(`${out}index.json`, JSON.stringify({ rulesVersion: content.free.rulesVersion, cases: index }));
