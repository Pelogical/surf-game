// Free-carve rules (experiment). Same integer / 60 Hz discipline as sim.js, different
// control model: the player steers the board's heading, physics decides speed, and the
// speed carried into a swipe decides which tier of trick comes out.
//
// input: { lean: -1 | 0 | 1, tap: 0 | 1, swipe: 0 | 1 (up) | 2 (down) }
//   lean -1 (hold left)  turns the nose up the face; lean +1 (hold right) turns it down.
// heading `ang`: 1024 units per circle, 0 = straight down the line, +256 = straight up the face.
import { Q10, UNIT, idiv, clampi, keysAt, smoothQ, mmToUnits, unitsToMm } from './fixed.js';
import { hashInit, hashInt } from './hash.js';
import { createSim, advanceFoam, sectionAt, barrelLen, MODE } from './sim.js';

export const FREE_OUTCOMES = ['riding', 'completed', 'closeout', 'foam', 'fall_lip', 'fall_tube'];

export function createFree(content, wave) {
  const base = createSim(content, wave);          // reuses section compilation and foam state
  const F = content.free, trig = content.trig;
  const st = {
    tick: 0, s: base.st.s, hF: 36000, h: 562, z: 0, vz: 0, rot: 0, ang: 0, v: F.startMmps,
    foam: base.st.foam, fSec: 0, peelMmps: base.st.peelMmps,
    mode: MODE.RIDE, outcome: 0, lastTap: -1000,
    trT: 0, trDur: 0, trFrom: 0, trTier: 0, airVs: 0, airRotRate: 0, airAng0: 0, airTicks: 0, airT: 0,
    carry: F.startMmps, armed: 1, lastTrick: -1, inTube: 0, tubeAcc: 0, score: 0, nTricks: 0, nPumps: 0,
    // fields the shared renderer reads
    load: 0, down: 0, aim: 0, used: base.cfg.sections.map(() => 1), speedQ: 0, chain: 0, events: [],
  };
  return { kind: 'free', cfg: base.cfg, F, trig, st, wave, faceLen: mmToUnits(idiv(wave.heightMm * F.faceLenQ10, Q10)) };
}

const sinQ = (sim, a) => sim.trig[((a % 1024) + 1024) % 1024];
const cosQ = (sim, a) => sinQ(sim, a + 256);
const perTick = (sim, mmps) => idiv(mmps * UNIT, 1000 * sim.cfg.hz);

export function tierFor(F, v) { let t = 0; for (let i = 0; i < F.tierSpeedMmps.length; i++) if (v >= F.tierSpeedMmps[i]) t = i; return t; }

export function derivedFree(sim) {
  const { st, cfg, F } = sim;
  const barrel = barrelLen(cfg, st.foam, st.fSec);
  return {
    tick: st.tick, mode: st.mode, outcome: FREE_OUTCOMES[st.outcome], sMm: unitsToMm(st.s), foamMm: unitsToMm(st.foam),
    hQ10: st.h, zMm: unitsToMm(st.z), rotDdeg: st.rot, speed: idiv(st.v * 100, F.vCapMmps), trackMmps: st.v, peelMmps: st.peelMmps,
    barrelMm: unitsToMm(barrel), mouthMm: unitsToMm(st.foam + barrel), tubeDepthMm: st.inTube ? unitsToMm(st.foam + barrel - st.s) : 0, tubeDepthQ10: 0,
    load: 0, aim: 0, score: st.score, chain: 0, section: sectionAt(cfg, st.s, st.fSec), move: null,
    ang: st.ang, carryMmps: st.carry, tier: tierFor(F, st.carry), tierSpeeds: F.tierSpeedMmps, vCap: F.vCapMmps,
  };
}

export function checksumFree(sim) {
  const st = sim.st; let h = hashInit();
  for (const v of [st.tick, st.s, st.hF, st.z, st.vz, st.rot, st.ang, st.v, st.carry, st.foam, st.mode, st.outcome, st.score, st.nTricks, st.nPumps, st.tubeAcc]) h = hashInt(h, v);
  return h;
}

function finish(st, ev, outcome) { st.mode = MODE.DONE; st.outcome = outcome; ev.push({ type: 'wave_finished', tick: st.tick, reason: FREE_OUTCOMES[outcome], scoreMilli: st.score }); }

function award(sim, ev, kind, tier, base, name) {
  const { st, F, cfg } = sim;
  let pts = base;
  pts = idiv(pts * keysAt(cfg.S.scoreFactors.pocketByFoamDistanceMm, unitsToMm(st.s - st.foam)), Q10);
  if (!st.armed) pts = idiv(pts * F.unarmedQ10, Q10);          // no bottom turn since the last trick
  if (st.lastTrick === kind * 10 + tier) pts = idiv(pts * F.repeatQ10, Q10);
  st.lastTrick = kind * 10 + tier; st.armed = 0; st.score += pts; st.nTricks++;
  ev.push({ type: 'trick_scored', tick: st.tick, name, tier, pointsMilli: pts });
}

function physics(sim, lean) {
  const { st, F, cfg } = sim;
  if (lean) st.ang -= lean * F.turnRate;
  else if (st.ang > 0) st.ang -= Math.min(F.centerRate, st.ang);
  else if (st.ang < 0) st.ang += Math.min(F.centerRate, -st.ang);
  const onFace = st.hF >= 0;
  if (!onFace) st.ang += F.flatsTurnBack;                       // the flats curve you back toward the wave
  st.ang = clampi(st.ang, F.angMin, F.angMax);
  const sn = sinQ(sim, st.ang), cs = cosQ(sim, st.ang);
  let dv = 0;
  if (onFace) {
    dv -= idiv(F.gravityFaceMmps2 * sn, Q10 * cfg.hz);          // dropping gains speed, climbing spends it
    dv += idiv(keysAt(F.pushByFoamDistanceMm, unitsToMm(st.s - st.foam)) * (410 + idiv((cs > 0 ? cs : 0) * 614, Q10)), Q10 * cfg.hz);   // the wave drives you along the line and lifts you up the face
  } else dv -= idiv(st.v * F.flatsDragQ10, Q10);
  dv -= idiv(st.v * st.v * F.dragK, 1000000 * cfg.hz);
  st.v = clampi(st.v + dv, 0, F.vCapMmps);
  const vu = perTick(sim, st.v);
  st.s += idiv(vu * cs, Q10);
  st.hF += idiv(vu * sn * 64, sim.faceLen);
}

export function stepFree(sim, inp) {
  const { st, F, cfg } = sim;
  const ev = st.events = [];
  if (st.mode === MODE.DONE) return ev;
  const lean = inp && inp.lean ? (inp.lean < 0 ? -1 : 1) : 0;
  advanceFoam(cfg, st);
  if (st.mode === MODE.AIR) {
    st.airT++; st.s += st.airVs; st.z += st.vz; st.vz -= idiv(F.air.gravityMmps2 * UNIT, 1000 * cfg.hz * cfg.hz);
    st.rot += st.airRotRate;
    st.ang = st.airAng0 + idiv((-170 - st.airAng0) * smoothQ(idiv(st.airT * Q10, st.airTicks)), Q10);
    if (st.z <= 0 && st.vz < 0) {
      st.z = 0; st.vz = 0; st.rot = 0; st.mode = MODE.RIDE;
      st.v = idiv(st.v * F.air.landSpeedQ10, Q10);
      ev.push({ type: 'air_landed', tick: st.tick, quality: 'clean', spins: F.air.spins[st.trTier], pointsMilli: 0 });
      award(sim, ev, 1, st.trTier, F.air.baseMilli[st.trTier], F.air.names[st.trTier]);
    }
  } else {
    if (inp && inp.tap && st.hF >= 0) {
      const quick = st.tick - st.lastTap <= F.pump.quickTicks;
      st.lastTap = st.tick; st.nPumps++;
      let gain = quick ? F.pump.gainMmps : idiv(F.pump.gainMmps * F.pump.slowQ10, Q10);
      if (st.v + gain > F.pump.capMmps) gain = Math.max(0, F.pump.capMmps - st.v);
      st.v += gain; ev.push({ type: 'pump', tick: st.tick, gainMmps: gain, quick: quick ? 1 : 0 });
    }
    if (st.mode === MODE.MOVE) {                                  // a rip turn in progress: heading is driven, physics still moves the board
      st.trT++;
      st.ang = st.trFrom + idiv((F.rip.exitAng - st.trFrom) * smoothQ(idiv(st.trT * Q10, st.trDur)), Q10);
      physics(sim, 0);
      if (st.trT === (st.trDur >> 1)) ev.push({ type: 'trick_hit', tick: st.tick, name: F.rip.names[st.trTier], tier: st.trTier });
      if (st.trT >= st.trDur) { st.mode = MODE.RIDE; award(sim, ev, 2, st.trTier, F.rip.baseMilli[st.trTier], F.rip.names[st.trTier]); }
    } else {
      const hQ = idiv(st.hF, 64), swipe = inp ? inp.swipe | 0 : 0;
      if (swipe === 1 && hQ >= F.air.minHQ10 && st.ang >= F.air.minAng) {
        const tier = tierFor(F, st.carry);
        let vz = idiv(idiv(st.v * sinQ(sim, st.ang), Q10) * F.air.vzQ10, Q10) + F.air.tierVzBonusMmps[tier];
        if (vz < F.air.minVzMmps) vz = F.air.minVzMmps;
        st.vz = perTick(sim, vz); st.z = 0; st.mode = MODE.AIR; st.trTier = tier; st.airT = 0; st.airAng0 = st.ang;
        st.airVs = idiv(perTick(sim, st.v) * Math.max(650, cosQ(sim, st.ang)), Q10);
        st.airTicks = Math.max(8, idiv(2 * vz * cfg.hz, F.air.gravityMmps2));
        st.airRotRate = idiv(F.air.spins[tier] * 3600, st.airTicks);
        ev.push({ type: 'air_started', tick: st.tick, tier, name: F.air.names[tier], vzMmps: vz, speedMmps: st.v });
      } else if (swipe === 2 && hQ >= F.rip.minHQ10 && st.ang >= F.rip.minAng) {
        const tier = tierFor(F, st.carry);
        st.mode = MODE.MOVE; st.trT = 0; st.trDur = F.rip.ticks[tier]; st.trFrom = st.ang; st.trTier = tier;
        st.v = idiv(st.v * F.rip.speedKeepQ10[tier], Q10);
        ev.push({ type: 'trick_started', tick: st.tick, tier, name: F.rip.names[tier], speedMmps: st.v });
        physics(sim, 0);
      } else {
        if (swipe) ev.push({ type: 'swipe_missed', tick: st.tick, swipe, hQ10: hQ, ang: st.ang });
        physics(sim, lean);
      }
    }
    if (idiv(st.hF, 64) < F.rearmBelowHQ10) st.armed = 1;
    if (st.mode !== MODE.AIR && idiv(st.hF, 64) > F.lipFallQ10) { ev.push({ type: 'fell', tick: st.tick, why: 'went over the top without a trick' }); finish(st, ev, 4); }
    // barrel: purely positional
    const barrel = barrelLen(cfg, st.foam, st.fSec);
    const covered = barrel > 0 && st.s < st.foam + barrel && st.s > st.foam;
    if (covered && st.mode !== MODE.DONE) {
      if (idiv(st.hF, 64) > F.tube.maxHQ10) { ev.push({ type: 'fell', tick: st.tick, why: 'hit by the lip' }); finish(st, ev, 5); }
      else { if (!st.inTube) { st.inTube = 1; st.tubeAcc = 0; ev.push({ type: 'tube_entered', tick: st.tick, via: 'free' }); } st.tubeAcc += idiv((st.foam + barrel - st.s) * Q10, barrel); }
    } else if (st.inTube && st.mode !== MODE.DONE) {
      st.inTube = 0;
      const pts = idiv(st.tubeAcc * F.tube.scoreMilliPerSecond, Q10 * cfg.hz);
      st.score += pts; ev.push({ type: 'tube_exited', tick: st.tick, clean: 1, pointsMilli: pts });
    }
  }
  // Carried speed: the recent peak, fading slowly, so the speed built in the bottom turn
  // is what a trick at the top is judged on, not the instant after the climb has spent it.
  st.carry = Math.max(st.v, st.carry - F.carryFadeMmpsPerTick);
  st.h = idiv(st.hF, 64); st.speedQ = idiv(st.v * 25600, F.vCapMmps);
  if (st.mode !== MODE.DONE) {
    if (st.mode !== MODE.AIR && st.s <= st.foam) finish(st, ev, cfg.sections[sectionAt(cfg, st.s, st.fSec)].final ? 2 : 3);
    else if (st.s >= cfg.waveEnd) finish(st, ev, 1);
  }
  st.tick++;
  return ev;
}
