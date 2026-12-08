// Golden fixtures for board classes: each class rides the same bot inputs, and the Swift port
// (game/SurfCore/BoardClasses.swift) must reproduce every tick's checksum, plus each class's catch outcome.
// Regenerate after a change to data/board_classes.json: node tools/boards/make-fixtures.mjs
import { writeFileSync, mkdirSync } from 'node:fs';
import { loadContent, loadWave, readJson } from '../load-content.mjs';
import { createFree, stepFree, checksumFree } from '../../prototype/sim/free.js';
import { attempt, steadyTimeline } from '../wave-catching/sim.mjs';
import { applyBoard, boardCatchCfg, pilots } from './bench.mjs';

const B = readJson('data/board_classes.json'), CC = readJson('data/wave_catching.json'), base = loadContent();
const out = new URL('../../tests/fixtures/boards/', import.meta.url).pathname; mkdirSync(out, { recursive: true });
const rides = [['newport_rep', 'turns'], ['newport_rep', 'pump'], ['big_wave_test', 'airs']];
const index = [];
for (const b of B.classes) for (const [waveId, pilot] of rides) {
  const wave = loadWave(waveId), content = { ...base, free: applyBoard(base.free, b, wave.heightMm) };
  const sim = createFree(content, wave), p = pilots[pilot](), inputs = [], checksums = [], events = [];
  while (sim.st.mode !== 4 && sim.st.tick < 1800) {
    const i = p(sim.st.tick, sim);
    const rec = [i.lean | 0, i.steer === undefined ? null : i.steer | 0, i.tap | 0, i.swipe | 0, i.drag | 0, i.hold | 0, i.thumb | 0];
    inputs.push(rec);
    const inp = { lean: rec[0], tap: rec[2], swipe: rec[3], drag: rec[4], hold: rec[5], thumb: rec[6] }; if (rec[1] !== null) inp.steer = rec[1];
    for (const e of stepFree(sim, inp)) events.push([e.tick, e.type, e.pointsMilli === undefined ? -1 : e.pointsMilli]);
    checksums.push(checksumFree(sim));
  }
  const name = `${b.id}_${waveId}_${pilot}`; index.push(name);
  const F = content.free;
  writeFileSync(out + name + '.json', JSON.stringify({ name, board: b.id, boardsVersion: B.version, rulesVersion: base.free.rulesVersion,
    wave: `data/waves/${waveId}.json`, opts: {}, applied: { turnRate: F.turnRate, steerGainQ10: F.steer.gainQ10, dragK: F.dragK, vCapMmps: F.vCapMmps,
      push: F.pushByFoamDistanceMm, pump: F.flow.gainBySwing, airVzQ10: F.air.vzQ10, lipFallQ10: F.lipFallQ10,
      turn: F.animations.turn.map(a => [a.distanceMm, a.reachMm, a.speedKeepQ10, a.boostMmps]) },
    inputs, checksums, events, final: { score: sim.st.score, outcome: sim.st.outcome, tick: sim.st.tick } }) + '\n');
  console.log(name.padEnd(36), 'ticks', sim.st.tick, 'score', sim.st.score, 'outcome', sim.st.outcome);
}
// one catch per class on the same wave and inputs (lazy 2 taps/s on an ordinary point wave, slow pop on a hollow reef)
const wave = { kind: 'point', set: false, ft: 6, steep: 1, reach: 1, taper: 0.7, peel: 1, rideMs: 18000, closeout: false, power: 0.95, hollow: 0.95 };
const reef = { ...wave, kind: 'reef', ft: 8, power: 1.2, hollow: 1.4 };
const catches = [];
for (const b of B.classes) for (const [wn, w, tl] of [['lazy', wave, { ...steadyTimeline(CC, { tapHz: 2, maxTaps: 24 }), arriveMs: 1200 }],
  ['hollowSlowPop', reef, { ...steadyTimeline(CC, { tapHz: 4, maxTaps: 24, popDelayMs: 650 }), arriveMs: 1200 }]]) {
  catches.push({ board: b.id, case: wn, wave: w, timeline: tl, expect: attempt(boardCatchCfg(CC, b), w, tl, 0) });
}
writeFileSync(out + 'index.json', JSON.stringify({ boardsVersion: B.version, rulesVersion: base.free.rulesVersion, cases: index, catches }) + '\n');
for (const c of catches) console.log(c.board.padEnd(11), c.case.padEnd(14), c.expect.result, c.expect.ms);
