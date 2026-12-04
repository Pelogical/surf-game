// Free-carve rules (experiment). Same integer / 60 Hz discipline as sim.js, different
// control model: the player steers the board's heading, physics decides speed, and the
// speed carried into a swipe decides which tier of trick comes out.
//
// input: { lean: -1 | 0 | 1, tap: 0 | 1, swipe: 0..4, drag: 0 | 1, hold: 0 | 1 }   hold = the trick's key or finger is still down
//   lean -1 (hold left) rotates the board counter-clockwise (nose up the face, then back toward the
//   foam); lean +1 (hold right) rotates it clockwise. swipe: 1 air (up), 2 right trick (top turn when climbing, cutback when trimming high), 4 left trick (carve). drag: hand drag.
// heading `ang`: 1024 units per circle, 0 = straight down the line, +256 = straight up the face.
import { Q10, UNIT, idiv, clampi, keysAt, smoothQ, mmToUnits, unitsToMm } from './fixed.js';
import { hashInit, hashInt } from './hash.js';
import { createSim, advanceFoam, sectionAt, barrelLen, MODE } from './sim.js';

export const FREE_OUTCOMES = ['riding', 'completed', 'closeout', 'foam', 'fall_lip', 'fall_tube'];

// opts.surfer: { skill, speed, style } 1..10; defaults come from data/free.json.
export function createFree(content, wave, opts = {}) {
  const base = createSim(content, wave);          // reuses section compilation and foam state
  const F = content.free, trig = content.trig;
  const st = {
    tick: 0, s: base.st.s, hF: 36000, h: 562, z: 0, vz: 0, rot: 0, ang: 0, v: F.startMmps,
    foam: base.st.foam, fSec: 0, peelMmps: base.st.peelMmps,
    mode: MODE.RIDE, outcome: 0, lastTap: -1000,
    trT: 0, trDur: 0, trFrom: 0, trTier: 0, trKind: 0, trExt: 0, trLeadT: 0, trLead: 0, trTo: 0, trPeak: 0, airAng1: 0, airLipQ: 1024, dragging: 0, airVs: 0, airRotRate: 0, airAng0: 0, airTicks: 0, airT: 0,
    carry: F.startMmps, armed: 1, lastTrick: -1, inTube: 0, tubeAcc: 0, score: 0, nTricks: 0, nPumps: 0,
    // fields the shared renderer reads
    load: 0, down: 0, aim: 0, used: base.cfg.sections.map(() => 1), speedQ: 0, chain: 0, events: [],
  };
  const tricks = {}; for (const [key, T] of Object.entries(F.tricks)) tricks[T.code] = Object.assign({ key }, T);
  const surfer = Object.assign({ skill: F.surfer.skill, speed: F.surfer.speed, style: F.surfer.style }, opts.surfer || {});
  for (const k of ['skill', 'speed', 'style']) surfer[k] = clampi(surfer[k] | 0, 1, 10);
  const X = F.stats, peak = F.scoreByPeakH.map(k => k.slice());
  peak[2][0] = clampi(peak[2][0] + (surfer.style - 5) * X.peakFullHPerStyle, peak[1][0] + 10, peak[3][0] - 10);
  const mod = {
    travelQ: X.travelQ10AtSkill1 + idiv((X.travelQ10AtSkill10 - X.travelQ10AtSkill1) * (surfer.skill - 1), 9),   // ground covered during a tight turn
    pushQ: Q10 + (surfer.speed - 5) * X.pushQ10PerSpeed, pumpQ: Q10 + (surfer.speed - 5) * X.pumpQ10PerSpeed,
    lipFall: F.lipFallQ10 + (surfer.style - 5) * X.lipFallPerStyle, peak,
  };
  return { kind: 'free', cfg: base.cfg, F, trig, tricks, st, wave, surfer, mod, faceLen: mmToUnits(idiv(wave.heightMm * F.faceLenQ10, Q10)) };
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
    surfer: sim.surfer, ang: st.ang, carryMmps: st.carry, tier: tierFor(F, st.carry), tierSpeeds: F.tierSpeedMmps, vCap: F.vCapMmps,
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

// Signed heading in -512..511 (0 = down the line, 256 = straight up the face, +-512 = back toward the foam).
export function normAng(a) { return ((((a + 512) % 1024) + 1024) % 1024) - 512; }

// travelQ scales displacement only: a pivoting board covers less ground than its speed suggests.
function physics(sim, lean, drag, travelQ, climbQ) {
  const { st, F, cfg } = sim;
  const a = normAng(st.ang);
  if (lean) st.ang -= lean * F.turnRate;
  else if (a > 0 && a <= F.centerWithin) st.ang -= Math.min(F.centerRate, a);
  else if (a < 0 && a >= -F.centerWithin) st.ang += Math.min(F.centerRate, -a);
  const onFace = st.hF >= 0;
  if (!onFace) { const b = normAng(st.ang); if (b < 0) st.ang += b > -256 ? F.flatsTurnBack : -F.flatsTurnBack; }   // the flats curve you back toward the wave
  const sn = sinQ(sim, st.ang), cs = cosQ(sim, st.ang);
  let dv = 0;
  if (onFace) {
    dv -= idiv(F.gravityFaceMmps2 * sn, Q10 * cfg.hz);          // dropping gains speed, climbing spends it
    dv += idiv(keysAt(F.pushByFoamDistanceMm, unitsToMm(st.s - st.foam)) * (410 + idiv((cs > 0 ? cs : 0) * 614, Q10)) * sim.mod.pushQ, Q10 * Q10 * cfg.hz);   // the wave drives you along the line and lifts you up the face
  } else dv -= idiv(st.v * F.flatsDragQ10, Q10);
  dv -= idiv(st.v * st.v * F.dragK, 1000000 * cfg.hz);
  // Stay connected: too far out on the shoulder the board is eased back, too close to the foam it is driven clear.
  const gapMm = unitsToMm(st.s - st.foam), A = F.assist;
  if (gapMm > A.farMm) dv -= idiv((gapMm - A.farMm) * A.farDecelMmps2PerM, 1000 * cfg.hz);
  else if (gapMm < A.nearMm && cs > 0) dv += idiv(idiv((A.nearMm - gapMm) * A.nearAccelMmps2PerM, 1000) * cs, Q10 * cfg.hz);
  if (drag) dv -= idiv(st.v * F.handDragQ10, Q10);              // hand / butt drag
  st.v = clampi(st.v + dv, 0, F.vCapMmps);
  const vu = perTick(sim, st.v);
  st.s += idiv(idiv(vu * travelQ, Q10) * cs, Q10);            // skill tightens the ground covered along the line
  st.hF += idiv(idiv(vu * climbQ, Q10) * sn * 64, sim.faceLen);  // the climb to the lip is the same for everyone
}

// Equivalent of absolute heading `target` reached from `from` going in `dir` (-1 clockwise, +1 counter-clockwise).
function reach(from, target, dir) {
  let t = from + normAng(target - from);
  if (dir < 0 && t > from) t -= 1024;
  if (dir > 0 && t < from) t += 1024;
  return t;
}

function startTrick(sim, ev, T) {
  const { st, F } = sim;
  const tier = tierFor(F, st.carry);
  st.mode = MODE.MOVE; st.trKind = T.code; st.trExt = 0; st.trT = 0; st.trDur = T.ticks[tier]; st.trTier = tier; st.trPeak = st.hF;
  st.trFrom = st.ang; st.trLeadT = idiv(st.trDur * T.leadQ10, Q10);
  st.trLead = st.trLeadT > 0 ? st.ang + normAng(T.leadAng - st.ang) : st.ang;
  st.trTo = T.relative ? st.trLead + T.dir * T.target : reach(st.trLead, T.target, T.dir);
  st.v = idiv(st.v * T.speedKeepQ10[tier], Q10);
  ev.push({ type: 'trick_started', tick: st.tick, trick: T.key, tier, name: T.names[tier], ticks: st.trDur, hQ10: idiv(st.hF, 64) });
}

export function stepFree(sim, inp) {
  const { st, F, cfg } = sim;
  const ev = st.events = [];
  if (st.mode === MODE.DONE) return ev;
  const lean = inp && inp.lean ? (inp.lean < 0 ? -1 : 1) : 0;
  st.dragging = inp && inp.drag && st.mode === MODE.RIDE ? 1 : 0;
  advanceFoam(cfg, st);
  if (st.mode === MODE.AIR) {
    st.airT++; st.s += st.airVs; st.z += st.vz; st.vz -= idiv(F.air.gravityMmps2 * UNIT, 1000 * cfg.hz * cfg.hz);
    st.rot += st.airRotRate;
    st.ang = st.airAng0 + idiv((st.airAng1 - st.airAng0) * smoothQ(idiv(st.airT * Q10, st.airTicks)), Q10);
    if (st.z <= 0 && st.vz < 0) {
      st.z = 0; st.vz = 0; st.rot = 0; st.mode = MODE.RIDE;
      st.v = idiv(st.v * F.air.landSpeedQ10, Q10);
      ev.push({ type: 'air_landed', tick: st.tick, quality: 'clean', spins: F.air.spins[st.trTier], pointsMilli: 0 });
      award(sim, ev, 1, st.trTier, idiv(F.air.baseMilli[st.trTier] * st.airLipQ, Q10), F.air.names[st.trTier]);
    }
  } else {
    if (inp && inp.tap && st.hF >= 0) {
      const quick = st.tick - st.lastTap <= F.pump.quickTicks;
      st.lastTap = st.tick; st.nPumps++;
      let gain = idiv((quick ? F.pump.gainMmps : idiv(F.pump.gainMmps * F.pump.slowQ10, Q10)) * sim.mod.pumpQ, Q10);
      if (st.v + gain > F.pump.capMmps) gain = Math.max(0, F.pump.capMmps - st.v);
      st.v += gain; ev.push({ type: 'pump', tick: st.tick, gainMmps: gain, quick: quick ? 1 : 0 });
    }
    if (st.mode === MODE.MOVE) {
      // A committed trick: the heading follows the animation's profile, physics still moves the
      // board, so where the arc peaks depends on where it was started and how fast you were going.
      const T = sim.tricks[st.trKind];
      st.trT++;
      if (st.trExt) {
        // Held second tap: the turn is dragged out, down and around, at full travel. It needs room.
        st.ang = st.trFrom + idiv((st.trTo - st.trFrom) * smoothQ(idiv(st.trT * Q10, st.trDur)), Q10);
        physics(sim, 0, 0, Q10, Q10);
        if (st.trT >= st.trDur) {
          st.mode = MODE.RIDE; st.armed = 1;
          award(sim, ev, T.code + 10, st.trTier, idiv(T.baseMilli[st.trTier] * (T.extend.bonusQ10 - Q10), Q10), T.extend.names[st.trTier]);
        }
      } else {
        if (st.trT <= st.trLeadT) st.ang = st.trFrom + idiv((st.trLead - st.trFrom) * smoothQ(idiv(st.trT * Q10, st.trLeadT)), Q10);
        else st.ang = st.trLead + idiv((st.trTo - st.trLead) * smoothQ(idiv((st.trT - st.trLeadT) * Q10, st.trDur - st.trLeadT)), Q10);
        physics(sim, 0, 0, T.tight ? sim.mod.travelQ : Q10, T.tight ? F.stats.turnClimbQ10 : Q10);
        if (st.hF > st.trPeak) st.trPeak = st.hF;
        if (st.trT === st.trLeadT + ((st.trDur - st.trLeadT) >> 1)) ev.push({ type: 'trick_hit', tick: st.tick, name: T.names[st.trTier], tier: st.trTier });
        if (st.trT >= st.trDur) {
          let base = T.baseMilli[st.trTier];
          if (T.peakScored) base = idiv(base * keysAt(sim.mod.peak, idiv(st.trPeak, 64)), Q10);
          award(sim, ev, T.code, st.trTier, base, T.names[st.trTier]);
          ev[ev.length - 1].peakHQ10 = idiv(st.trPeak, 64);
          if (T.extend && inp && inp.hold) {
            st.trExt = 1; st.trT = 0; st.trDur = T.extend.ticks[st.trTier]; st.trFrom = st.ang; st.trTo = reach(st.ang, T.extend.target, T.dir);
            ev.push({ type: 'trick_extended', tick: st.tick, name: T.extend.names[st.trTier], ticks: st.trDur });
          } else st.mode = MODE.RIDE;
        }
      }
    } else {
      const hQ = idiv(st.hF, 64), swipe = inp ? inp.swipe | 0 : 0, a = normAng(st.ang);
      // Right trick (2) depends on context, like a half-pipe wall: climbing = top turn, trimming high = cutback.
      // Left trick (4) is the counter-clockwise carve.
      const up = a >= 30 && a <= 482;
      const T = swipe === 2 ? (up ? sim.tricks[2] : hQ >= F.cutbackMinHQ10 ? sim.tricks[3] : null) : swipe === 4 ? sim.tricks[4] : null;
      if (swipe === 1 && hQ >= F.air.minHQ10 && a >= F.air.minAng && a <= 512 - F.air.minAng) {
        const tier = tierFor(F, st.carry);
        let vz = idiv(idiv(st.v * sinQ(sim, st.ang), Q10) * F.air.vzQ10, Q10) + F.air.tierVzBonusMmps[tier];
        if (vz < F.air.minVzMmps) vz = F.air.minVzMmps;
        st.vz = perTick(sim, vz); st.z = 0; st.mode = MODE.AIR; st.trTier = tier; st.airT = 0; st.airAng0 = st.ang; st.airAng1 = reach(st.ang, -170, -1);
        st.airLipQ = keysAt(F.air.scoreByLaunchH, hQ);
        st.airVs = idiv(perTick(sim, st.v) * Math.max(650, cosQ(sim, st.ang)), Q10);
        st.airTicks = Math.max(8, idiv(2 * vz * cfg.hz, F.air.gravityMmps2));
        st.airRotRate = idiv(F.air.spins[tier] * 3600, st.airTicks);
        ev.push({ type: 'air_started', tick: st.tick, tier, name: F.air.names[tier], vzMmps: vz, speedMmps: st.v, hQ10: hQ });
      } else if (T) {
        startTrick(sim, ev, T);
        physics(sim, 0, 0, T.tight ? sim.mod.travelQ : Q10, T.tight ? F.stats.turnClimbQ10 : Q10);
      } else {
        if (swipe >= 2) ev.push({ type: 'swipe_missed', tick: st.tick, swipe, hQ10: hQ, ang: a });
        physics(sim, lean, st.dragging, Q10, Q10);
      }
    }
    if (idiv(st.hF, 64) < F.rearmBelowHQ10) st.armed = 1;
    if (st.mode !== MODE.AIR && idiv(st.hF, 64) > sim.mod.lipFall) { ev.push({ type: 'fell', tick: st.tick, why: st.mode === MODE.MOVE ? 'started the turn too late and went over the top' : 'went over the top without a trick' }); finish(st, ev, 4); }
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
    if (st.mode !== MODE.AIR && st.s <= st.foam - mmToUnits(F.foamGraceMm)) finish(st, ev, cfg.sections[sectionAt(cfg, st.s, st.fSec)].final ? 2 : 3);
    else if (st.s >= cfg.waveEnd) finish(st, ev, 1);
  }
  st.tick++;
  return ev;
}
