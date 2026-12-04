// Validation bots. They return ordinary inputs ({down, aim}) and never write sim state.
//
// Knowledge (identical for all three): the full WaveRecord section list (type and sweet
// spot of every section, as a player who has learned the wave would know), the public
// read-only sim state, and releaseError() — the same predictor the timing ring draws.
// They differ only in the seeded error model below.
import { MODE, releaseError, planRelease } from '../sim/sim.js';
import { prngSeed, prngInt, prngRange } from '../sim/prng.js';

export const BOT_PROFILES = {
  // timingK: release error = sum of three uniform ints in [-k, k] ticks (+ bias).
  // readPct: chance of choosing the intended aim zone for a section.
  // skipPct: chance of ignoring a section. loadTicks: [min, max] hold before release.
  perfect: { timingK: 0, bias: 0, readPct: 100, skipPct: 0, loadTicks: [50, 50], pump: 'rhythm', spin: 1, tubeTarget: 650, tubeBand: 80, tubeNoise: 0 },
  expert: { timingK: 2, bias: 0, readPct: 96, skipPct: 3, loadTicks: [44, 52], pump: 'rhythm', spin: 1, tubeTarget: 520, tubeBand: 120, tubeNoise: 10 },
  novice: { timingK: 7, bias: 2, readPct: 70, skipPct: 25, loadTicks: [18, 50], pump: 'random', spin: 0, tubeTarget: 350, tubeBand: 220, tubeNoise: 35 },
};

const AIM = { high: 110, mid: 0, low: -110 };
const PREF = { open_wall: ['carve', 'drive'], bowl: ['snap', 'carve'], crumble: ['snap'], ramp: ['air', 'snap'], closeout: ['air', 'snap'], hollow: ['tube_entry'] };

export function makeBot(kind, seed) {
  const P = BOT_PROFILES[kind];
  const rng = prngSeed(seed);
  const b = { sec: -1, move: null, aim: 0, offset: 0, hold: 0, pressAt: -1, holding: 0, tapUntil: -1, nextPump: 30,
    skip: {}, last: null, airPlan: -1, airHold: 0, tubeHold: 0 };
  const err3 = () => P.timingK === 0 ? 0 : prngRange(rng, -P.timingK, P.timingK) + prngRange(rng, -P.timingK, P.timingK) + prngRange(rng, -P.timingK, P.timingK) + P.bias;

  function choose(sim) {
    const { cfg, st } = sim;
    for (let i = 0; i < cfg.sections.length; i++) {
      if (st.used[i] || b.skip[i]) continue;
      const sec = cfg.sections[i];
      if (sec.sweet < st.s) continue;
      if (prngInt(rng, 100) < P.skipPct) { b.skip[i] = 1; continue; }
      const prefs = PREF[sec.typeId];
      let id = prefs[0];
      if (id === b.last && prefs.length > 1) id = prefs[1];
      let move = cfg.moves.find(m => m.id === id);
      let zone = move.zone;
      if (prngInt(rng, 100) >= P.readPct) zone = ['high', 'mid', 'low'][prngInt(rng, 3)];
      b.sec = i; b.move = move; b.aim = AIM[zone]; b.offset = err3();
      b.hold = prngRange(rng, P.loadTicks[0], P.loadTicks[1]);
      return;
    }
    b.sec = -1;
  }

  return function bot(tick, sim) {
    const { cfg, st } = sim;
    if (st.mode === MODE.AIR) {
      if (b.airPlan !== st.mvStart) {
        b.airPlan = st.mvStart;
        const airTicks = Math.floor(2 * st.vz / cfg.gravity);
        const spinTicks = Math.ceil(3600 / cfg.S.air.rotRateDdeg);
        b.airHold = P.spin && airTicks >= spinTicks + cfg.S.air.prepTicks + 3 ? spinTicks : 0;
        if (kind === 'novice' && prngInt(rng, 100) < 30) b.airHold = prngRange(rng, 4, 26);
      }
      b.holding = 0; b.sec = -1;
      if (b.airHold > 0) { b.airHold--; return { down: 1, aim: 0 }; }
      return { down: 0, aim: 0 };
    }
    if (st.mode === MODE.TUBE) {
      b.holding = 0; b.sec = -1;
      const barrel = st.foam + 0;   // depth is read from positions only
      const sec = cfg.sections[st.fSec];
      const p = Math.trunc((st.foam - sec.start) * 1024 / sec.len);
      const ramp = p < 150 ? p / 150 : p > 800 ? (1024 - p) / 224 : 1;
      const len = Math.max(1, sec.barrel * Math.max(0.05, ramp));
      const depthQ = Math.trunc((barrel + len - st.s) * 1024 / len);
      const tgt = (p > 740 && kind !== 'novice' ? 150 : P.tubeTarget) + (P.tubeNoise ? prngRange(rng, -P.tubeNoise, P.tubeNoise) * 4 : 0);
      if (b.tapUntil >= tick) return { down: 1, aim: 0 };
      if (depthQ > tgt + P.tubeBand) { b.tapUntil = tick + 2; b.tubeHold = 0; return { down: 0, aim: 0 }; }
      if (depthQ < tgt - P.tubeBand) return { down: 1, aim: 0 };
      return { down: 0, aim: 0 };
    }
    if (b.sec >= 0) {
      const pl = planRelease(sim, 1024, b.aim);
      if (pl && pl.move.zone === b.move.zone) b.move = pl.move;
    }
    if (b.holding) {
      const e = releaseError(sim, b.move.idx, b.sec);
      const exitTick = st.mode === MODE.MOVE ? st.mvStart + cfg.moves[st.mv].dur : st.lockUntil;
      const canRelease = tick >= exitTick || exitTick - tick <= cfg.S.link.windowTicks;
      if (e >= b.offset && canRelease && tick - b.pressAt >= cfg.S.gesture.tapMaxTicks) {
        b.holding = 0; b.last = b.move.id; b.skip[b.sec] = 1; b.sec = -1; b.nextPump = tick + 30;
        return { down: 0, aim: b.aim };
      }
      return { down: 1, aim: b.aim };
    }
    if (b.tapUntil >= tick) return { down: 1, aim: 0 };
    if (b.sec < 0 || st.used[b.sec]) choose(sim);
    if (b.sec >= 0) {
      const hollowNext = cfg.sections[b.sec].typeId === 'hollow';
      const e = releaseError(sim, b.move.idx, b.sec);
      if (e > cfg.wOk + b.offset) { b.skip[b.sec] = 1; b.sec = -1; return { down: 0, aim: 0 }; }
      if (-e + b.offset <= b.hold) { b.holding = 1; b.pressAt = tick; return { down: 1, aim: b.aim }; }
      if (st.mode === MODE.RIDE && -e > b.hold + 20 && tick >= b.nextPump) {
        const want = hollowNext ? false : P.pump === 'rhythm' ? (st.speedQ >> 8) < 58 && st.s - st.foam < 13 * 65536 : prngInt(rng, 100) < 50;
        b.nextPump = tick + (P.pump === 'rhythm' ? cfg.S.pump.fullTicks : prngRange(rng, 8, 50));
        if (want) { b.tapUntil = tick + 2; return { down: 1, aim: 0 }; }
      }
    }
    return { down: 0, aim: 0 };
  };
}
