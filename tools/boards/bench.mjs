// Board-class tuning bench (reference only; the Swift build in game/SurfCore/BoardClasses.swift is production).
// Mirrors the Swift transform onto the JS free-carve rules and drives each class with the same bot pilots on
// three wave sizes, plus the catch model. Bots are mechanical validation, not proof of feel.
//   node tools/boards/bench.mjs
import { readFileSync } from 'node:fs';
import { loadContent, loadWave, readJson } from '../load-content.mjs';
import { createFree, stepFree, normAng, FREE_OUTCOMES } from '../../prototype/sim/free.js';
import { attempt, genWave, rngFrom, steadyTimeline } from '../wave-catching/sim.mjs';

const B = readJson('data/board_classes.json'), CC = readJson('data/wave_catching.json');
import { rdiv, keysAt } from '../../prototype/sim/fixed.js';
const q = (x, m) => rdiv(x * m, 1024);

export function applyBoard(free, b, waveMm) {
  const F = structuredClone(free), r = b.ride, fit = keysAt(b.fitByWaveMm, waveMm);
  F.turnRate = Math.max(1, q(F.turnRate, r.turnQ10));
  F.steer.gainQ10 = q(F.steer.gainQ10, r.steerQ10);
  F.dragK = Math.max(1, rdiv(F.dragK * 1024, r.glideQ10));
  F.vCapMmps = q(F.vCapMmps, r.topSpeedQ10);
  F.pushByFoamDistanceMm = F.pushByFoamDistanceMm.map(([d, v]) => [d, q(q(v, r.driveQ10), fit)]);
  F.flow.gainBySwing = F.flow.gainBySwing.map(([s, v]) => [s, q(v, r.pumpQ10)]);
  for (const a of F.animations.turn) {
    a.distanceMm = q(a.distanceMm, r.radiusQ10); a.reachMm = q(a.reachMm, r.radiusQ10);
    a.speedKeepQ10 = Math.min(1024, 1024 - q(1024 - a.speedKeepQ10, 2048 - r.railQ10)); a.boostMmps = q(a.boostMmps, r.railQ10);
  }
  F.air.vzQ10 = q(F.air.vzQ10, r.airQ10);
  F.lipFallQ10 += r.stabilityHQ10;
  return F;
}

export const thumb = (swipe, startH) => { let ph = 0; return (t, sim) => { const st = sim.st, a = normAng(st.ang), o = { steer: 0, thumb: 1 };
  if (st.mode !== 0) return o;
  if (ph === 0) { o.steer = 90; if (st.h < 300) ph = 1; } else { o.steer = -100; if (st.h > startH && a >= 60) { o.swipe = swipe; ph = 0; } }
  return o; }; };
export const pilots = { pump: () => t => ({ steer: Math.round(65 * Math.sin(2 * Math.PI * t / 66)), thumb: 1 }), turns: () => thumb(2, 640), airs: () => thumb(1, 900) };
const waves = { small: 'newport_rep', mid: 'tube_lab', big: 'big_wave_test' };

const base = loadContent();
function ride(b, waveName, pilot) {
  const wave = loadWave(waveName), content = { ...base, free: applyBoard(base.free, b, wave.heightMm) };
  const sim = createFree(content, wave), p = pilots[pilot]();
  let vSum = 0, n = 0, airs = 0, maxZ = 0, turnTicks = 0;
  for (let t = 0; t < 60 * 30 && sim.st.outcome === 0; t++) {
    for (const e of stepFree(sim, p(t, sim))) if (/air|spin|pop/.test(e.type)) airs++;
    vSum += sim.st.v; n++; maxZ = Math.max(maxZ, sim.st.z);
  }
  return { v: Math.round(vSum / n), score: sim.st.score, tricks: sim.st.nTricks, secs: +(n / 60).toFixed(1), out: FREE_OUTCOMES[sim.st.outcome], maxZ };
}
function catchRate(b, kind, ft) {
  const rng = rngFrom(5); let ok = 0, ms = 0, falls = 0; const N = 300;
  for (let i = 0; i < N; i++) {
    const w = genWave(CC, kind, ft, rng, rng() < 0.2), tl = { ...steadyTimeline(CC, { tapHz: 3, popDelayMs: 400 }), arriveMs: 1200 };
    const r = attempt(boardCatchCfg(CC, b), w, tl, 0); if (r.result === 'popped') { ok++; ms += r.ms; } if (r.result === 'falls') falls++;
  }
  return { catch: +(ok / N).toFixed(2), falls: +(falls / N).toFixed(2), ms: Math.round(ms / Math.max(1, ok)) };
}
export function boardCatchCfg(cfg, b) {
  const c = structuredClone(cfg), p = b.paddle;
  c.paddle.strokeGainPermille = q(c.paddle.strokeGainPermille, p.strokeQ10); c.paddle.vmaxPermille = q(c.paddle.vmaxPermille, p.vmaxQ10);
  c.catch.pickupPermille = q(c.catch.pickupPermille, p.pickupQ10); c.catch.lateMs = q(c.catch.lateMs, p.lateQ10);
  return c;
}

if (import.meta.url === `file://${process.argv[1]}`) {
  for (const b of B.classes) {
    console.log('\n' + b.id);
    for (const [wk, wn] of Object.entries(waves)) for (const p of Object.keys(pilots)) { const r = ride(b, wn, p); console.log(' ', wk.padEnd(6), p.padEnd(6), JSON.stringify(r)); }
    for (const [k, ft] of [['beach', 3], ['point', 6], ['reef', 8], ['reef', 15]]) console.log('  catch', k, ft + 'ft', JSON.stringify(catchRate(b, k, ft)));
  }
}
