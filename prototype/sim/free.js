// Free-carve rules (experiment). Same integer / 60 Hz discipline as sim.js, different
// control model: the player steers the board's heading, physics decides speed, and the
// speed carried into a swipe decides which tier of trick comes out.
//
// input: { lean: -1 | 0 | 1, steer: -127..127 (optional; overrides lean), tap, swipe: 0..4, drag: 0 | 1, hold: 0 | 1, thumb: 0 | 1 }
//   thumb = a finger (or steering key) is down. Pumping, the release hold and smooth airs need it.
//   steer < 0 (thumb left of where it touched) heads up the face, steer > 0 heads down; 0 trims.   hold = the trick's key or finger is still down
//   lean -1 (hold left) rotates the board counter-clockwise (nose up the face, then back toward the
//   foam); lean +1 (hold right) rotates it clockwise. swipe: 1 air (up), 2 right trick (top turn when climbing, cutback when trimming high), 4 left trick (carve). drag: hand drag.
// heading `ang`: 1024 units per circle, 0 = straight down the line, +256 = straight up the face.
import { Q10, UNIT, idiv, rdiv, clampi, keysAt, smoothQ, mmToUnits, unitsToMm } from './fixed.js';
import { hashInit, hashInt } from './hash.js';
import { createSim, advanceFoam, sectionAt, barrelLen, MODE } from './sim.js';

export const FREE_OUTCOMES = ['riding', 'completed', 'closeout', 'foam', 'fall_lip', 'fall_tube'];

// opts.surfer: { skill, speed, style } 1..10. opts.loadout: { turn: [animationId per speed tier] }.
// Defaults come from data/free.json.
export function createFree(content, wave, opts = {}) {
  const base = createSim(content, wave);          // reuses section compilation and foam state
  const F = content.free, trig = content.trig;
  const st = {
    tick: 0, s: base.st.s, hF: 36000, h: 562, z: 0, vz: 0, rot: 0, ang: 0, v: F.startMmps,
    foam: base.st.foam, fSec: 0, peelMmps: base.st.peelMmps,
    mode: MODE.RIDE, outcome: 0, lastTap: -1000,
    trT: 0, trDur: 0, trFrom: 0, trTier: 0, ret: 0, trKind: 0, trExt: 0, trAnim: '', trS0: 0, trH0: 0, trReach: 0, trDist: 0, trApexT: 0, trBase: 0, trTo: 0, trPeak: 0, airAng1: 0, airLipQ: 1024, dragging: 0, airVs: 0, airRotRate: 0, airAng0: 0, airTicks: 0, airT: 0,
    carry: F.startMmps, armed: 1, lastTrick: -1, inTube: 0, tubeAcc: 0, tubeT: 0, tubeGrace: 0, tubeSide: 0, tubeSpent: 0, score: 0, nTricks: 0, nPumps: 0, flowSide: 0, flowN: 0, flowT: 0, flowDir: 0, flowExt: 0, flowFrom: 0, flowLo: 0, flowHi: 0, relT: 0, low: 0, bufSwipe: 0, bufT: 0, airWait: 0,
    dA: 0, dH: 0, trSwing: 0, trM0: 0, trM0H: 0, trBoost: 0, driveT: 0, driveV: 0, driveTurn: 0, driveAng: 0, floatT: 0, floatDwell: 0, floatReady: 1,
    // fields the shared renderer reads
    load: 0, down: 0, aim: 0, used: base.cfg.sections.map(() => 1), speedQ: 0, chain: 0, events: [],
  };
  const tricks = {}; for (const [key, T] of Object.entries(F.tricks)) tricks[T.code] = Object.assign({ key }, T);
  const surfer = Object.assign({ skill: F.surfer.skill, speed: F.surfer.speed, style: F.surfer.style }, opts.surfer || {});
  for (const k of ['skill', 'speed', 'style']) surfer[k] = clampi(surfer[k] | 0, 1, 10);
  const X = F.stats, peak = F.scoreByPeakH.map(k => k.slice());
  peak[2][0] = clampi(peak[2][0] + (surfer.style - 5) * X.peakFullHPerStyle, peak[1][0] + 10, peak[3][0] - 10);
  const mod = {
    distQ: Q10 + (surfer.skill - 5) * X.distanceQ10PerSkill,   // scales an animation's distance covered
    pushQ: Q10 + (surfer.speed - 5) * X.pushQ10PerSpeed, pumpQ: Q10 + (surfer.speed - 5) * X.pumpQ10PerSpeed,
    lipFall: F.lipFallQ10 + (surfer.style - 5) * X.lipFallPerStyle, peak,
  };
  const anims = {};
  for (const a of F.animations.turn) anims[a.id] = Object.assign({}, a, { ticks: Math.max(6, rdiv(a.durationMs * base.cfg.hz, 1000)), regTicks: rdiv(a.regatherMs * base.cfg.hz, 1000), allowed: wave.heightMm >= a.minWaveHeightMm ? 1 : 0 });
  const loadout = { turn: ((opts.loadout && opts.loadout.turn) || F.loadout.turn).slice(0, F.tierSpeedMmps.length) };
  for (const id of loadout.turn) if (!anims[id]) throw new Error('unknown animation ' + id);
  // The barrel's sweet spot: a height on the face that rises with the wave (owner 2026-12-05: about 35 degrees round
  // the curve at 1.7 m, higher on bigger waves), and the pot's wave-size factor.
  const T = F.tube;
  const tube = {
    sweet: clampi(T.sweetHQ10 + idiv((wave.heightMm - T.sweetAtMm) * T.sweetRiseHQ10PerM, 1000), T.sweetMinHQ10, T.sweetMaxHQ10),
    sizeQ: keysAt(T.sizeQ10ByWaveMm, wave.heightMm),
    narrowTicks: Math.max(1, rdiv(T.bandNarrowMs * base.cfg.hz, 1000)), graceTicks: Math.max(1, rdiv(T.graceMs * base.cfg.hz, 1000)),
    driftF: idiv(T.driftHQ10PerS * 64, base.cfg.hz), pullTicks: rdiv(T.pullInMs * base.cfg.hz, 1000),
  };
  return { kind: 'free', cfg: base.cfg, F, trig, tricks, st, wave, surfer, mod, anims, loadout, tube, faceLen: mmToUnits(idiv(wave.heightMm * F.faceLenQ10, Q10)) };
}

const sinQ = (sim, a) => sim.trig[((a % 1024) + 1024) % 1024];
const cosQ = (sim, a) => sinQ(sim, a + 256);
const perTick = (sim, mmps) => idiv(mmps * UNIT, 1000 * sim.cfg.hz);

export function tierFor(F, v) { let t = 0; for (let i = 0; i < F.tierSpeedMmps.length; i++) if (v >= F.tierSpeedMmps[i]) t = i; return t; }

// The safe band round the sweet spot after `ticks` covered: widest at the pull-in, narrowing to a floor.
export function tubeBandHalf(sim, ticks) {
  const T = sim.F.tube;
  return T.bandHalfStartHQ10 - idiv((T.bandHalfStartHQ10 - T.bandHalfMinHQ10) * Math.min(ticks, sim.tube.narrowTicks), sim.tube.narrowTicks);
}

// The pot so far, in milli-points: banked on a clean exit, lost on a fall.
export const tubePot = sim => idiv(sim.st.tubeAcc, sim.cfg.hz);

export function derivedFree(sim) {
  const { st, cfg, F } = sim;
  const barrel = barrelLen(cfg, st.foam, st.fSec);
  return {
    tick: st.tick, mode: st.mode, outcome: FREE_OUTCOMES[st.outcome], sMm: unitsToMm(st.s), foamMm: unitsToMm(st.foam),
    hQ10: st.h, zMm: unitsToMm(st.z), rotDdeg: st.rot, speed: idiv(st.v * 100, F.vCapMmps), trackMmps: st.v, peelMmps: st.peelMmps,
    barrelMm: unitsToMm(barrel), mouthMm: unitsToMm(st.foam + barrel), tubeDepthMm: st.inTube ? unitsToMm(st.foam + barrel - st.s) : 0, tubeDepthQ10: 0,
    load: 0, aim: 0, score: st.score, chain: 0, section: sectionAt(cfg, st.s, st.fSec), move: null,
    surfer: sim.surfer, ang: st.ang, carryMmps: st.carry, tier: tierFor(F, st.carry), tierSpeeds: F.tierSpeedMmps, vCap: F.vCapMmps,
    tube: { sweetHQ10: sim.tube.sweet, bandHalfHQ10: tubeBandHalf(sim, st.tubeT), potMilli: tubePot(sim), ticks: st.tubeT, graceTicks: st.tubeGrace, side: st.tubeSide },
  };
}

export function checksumFree(sim) {
  const st = sim.st; let h = hashInit();
  for (const v of [st.tick, st.s, st.hF, st.z, st.vz, st.rot, st.ang, st.v, st.carry, st.ret, st.foam, st.mode, st.outcome, st.score, st.nTricks, st.nPumps, st.tubeAcc, st.tubeT, st.tubeGrace, st.tubeSide, st.tubeSpent, st.flowSide, st.flowN, st.flowT, st.flowDir, st.flowExt, st.flowFrom, st.flowLo, st.flowHi, st.relT, st.low, st.bufSwipe, st.bufT, st.airWait, st.dA, st.dH, st.trSwing, st.driveT, st.driveTurn, st.driveAng, st.floatT, st.floatDwell, st.floatReady]) h = hashInt(h, v);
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
function physics(sim, lean, drag, travelQ, climbQ, steer, keepHeading) {
  const { st, F, cfg } = sim;
  const a = normAng(st.ang), SL = F.slot, ang0 = st.ang;
  if (keepHeading) {
    // thumb just lifted: the board keeps its line (the soft top edge below still applies)
  }
  else if (steer !== undefined && steer !== null && (steer !== 0 || st.ret === 0)) {
    // One-thumb steering: the thumb's offset picks a heading; the board turns toward it at its turn rate.
    const d = normAng(idiv(-steer * F.steer.maxAng, 127) - st.ang);
    let stepA = clampi(idiv(d * F.steer.gainQ10, Q10), -F.turnRate, F.turnRate);   // eases in: small corrections turn gently
    if (stepA === 0 && d !== 0) stepA = d > 0 ? 1 : -1;
    st.ang += stepA;
    if (steer !== 0) st.ret = 0;
    lean = steer < -40 ? -1 : 0;
  }
  else if (lean) { st.ang -= lean * F.turnRate; st.ret = 0; }
  else if (st.ret > 0) {
    // After a trick the board is steered back to the slot line; any lean hands control straight back.
    st.ret--;
    const want = clampi(idiv((SL.hQ10 - idiv(st.hF, 64)) * SL.returnGainQ10, Q10), -SL.returnMaxAng, SL.returnMaxAng);
    const d = normAng(want - st.ang);
    st.ang += clampi(d, -SL.returnTurnRate, SL.returnTurnRate);
  }
  else if (a > 0 && a <= F.centerWithin) st.ang -= Math.min(F.centerRate, a);
  else if (a < 0 && a >= -F.centerWithin) st.ang += Math.min(F.centerRate, -a);
  // Soft top edge: riding freely you are steered back under the lip rather than dropped over it.
  if (lean !== -1 && idiv(st.hF, 64) > SL.softTopHQ10 && normAng(st.ang) > 0 && normAng(st.ang) < 400) st.ang -= Math.min(SL.softTopTurnRate, normAng(st.ang));
  const onFace = st.hF >= 0;
  if (!onFace) { const b = normAng(st.ang); if (b < 0) st.ang += b > -256 ? F.flatsTurnBack : -F.flatsTurnBack; }   // the flats curve you back toward the wave
  const sn = sinQ(sim, st.ang), cs = cosQ(sim, st.ang);
  let dv = 0;
  // Bottom-turn charge: carving from pointing down toward pointing up, low on the face, builds speed.
  const turned = st.ang - ang0, C = F.charge;
  if (onFace && turned > 0 && idiv(st.hF, 64) < C.maxHQ10 && normAng(st.ang) > -256 && normAng(st.ang) < 200) dv += Math.min(turned, C.wideCap) * C.perUnitMmps;
  if (onFace) {
    // dropping gains speed, climbing spends it (climbGravityQ10 below 1024 spends less than the drop gave)
    dv -= idiv((sn > 0 ? idiv(F.gravityFaceMmps2 * F.climbGravityQ10, Q10) : F.gravityFaceMmps2) * sn, Q10 * cfg.hz);
    dv += idiv(keysAt(F.pushByFoamDistanceMm, unitsToMm(st.s - st.foam)) * (410 + idiv((cs > 0 ? cs : 0) * 614, Q10)) * sim.mod.pushQ, Q10 * Q10 * cfg.hz);   // the wave drives you along the line and lifts you up the face
  } else dv -= idiv(st.v * F.flatsDragQ10, Q10);
  dv -= idiv(idiv(st.v * st.v * F.dragK, 1000000 * cfg.hz) * (onFace && sn > 0 ? F.climbDragQ10 : Q10), Q10);
  // Stay connected: too far out on the shoulder the board is eased back, too close to the foam it is driven clear.
  const gapMm = unitsToMm(st.s - st.foam), A = F.assist;
  if (gapMm > A.farMm) dv -= idiv(idiv((gapMm - A.farMm) * A.farDecelMmps2PerM, 1000 * cfg.hz) * (st.flowN > 0 ? A.pumpingFarQ10 : Q10), Q10);   // pumping earns room to run
  else if (!drag && gapMm < A.nearMm && cs > 0) dv += idiv(idiv((A.nearMm - gapMm) * A.nearAccelMmps2PerM, 1000) * cs, Q10 * cfg.hz);
  if (drag) dv -= idiv(st.v * F.handDragQ10, Q10);              // hand / butt drag
  // In the barrel, and lined up at the sweet spot ahead of one that is throwing, the pocket sets the pace.
  const pace = onFace ? tubePace(sim) : -1;
  if (pace >= 0) dv = idiv((pace - st.v) * F.tube.paceRelaxQ10, Q10);
  st.v = clampi(st.v + dv, 0, F.vCapMmps);
  const vu = perTick(sim, st.v);
  st.s += idiv(idiv(vu * travelQ, Q10) * cs, Q10);            // skill tightens the ground covered along the line
  // Soft top edge, part two: the last stretch below the lip is climbed progressively slower, so free
  // riding tops out under the lip instead of crossing it. A rate limit, not a clamp.
  let room = Q10;
  if (sn > 0) { const hq = idiv(st.hF, 64); if (hq > SL.softTopHQ10) room = clampi(idiv((SL.softTopLimitHQ10 - hq) * Q10, SL.softTopLimitHQ10 - SL.softTopHQ10), 0, Q10); }
  st.hF += idiv(idiv(idiv(vu * climbQ, Q10) * sn * 64, sim.faceLen) * room, Q10);
}

// Equivalent of absolute heading `target` reached from `from` going in `dir` (-1 clockwise, +1 counter-clockwise).
function reach(from, target, dir) {
  let t = from + normAng(target - from);
  if (dir < 0 && t > from) t -= 1024;
  if (dir > 0 && t < from) t += 1024;
  return t;
}

// Cubic from 0 to `delta` over u = 0..Q10 that leaves at slope m0 and arrives at rest, so a motion already
// under way carries into it with no dip. m0 is the change per whole span, between 0 and 3 * delta.
const swingTo = (delta, m0, u) => idiv(delta * smoothQ(u), Q10) + idiv(m0 * idiv(u * (Q10 - u) * (Q10 - u), Q10 * Q10), Q10);
const along = (m0, delta) => delta >= 0 ? clampi(m0, 0, 3 * delta) : clampi(m0, 3 * delta, 0);

function startTrick(sim, ev, T) {
  const { st, F } = sim;
  const tier = tierFor(F, st.carry);
  st.low = 0; st.driveT = 0; st.floatT = 0; st.floatDwell = 0; st.trBoost = 0; st.driveTurn = 0;
  st.mode = MODE.MOVE; st.trKind = T.code; st.trExt = 0; st.trT = 0; st.trDur = T.ticks[tier]; st.trTier = tier; st.trPeak = st.hF;
  st.trFrom = st.ang; st.ret = 0;
  st.trTo = T.relative ? st.ang + T.dir * T.target : reach(st.ang, T.target, T.dir);
  let keep = T.speedKeepQ10[tier], name = T.names[tier];
  st.trBase = T.baseMilli[tier]; st.trAnim = ''; st.trSwing = st.trDur;
  if (T.driveAng !== undefined) { st.driveTurn = 1; st.driveAng = T.driveAng; }
  if (!T.tight) {
    // Carve and cutback: the same swing, hold and drive as a top turn, but the board travels on its own speed.
    st.trDur = st.trSwing + T.regather[tier]; st.trBoost = T.boost[tier];
    st.trM0 = along(st.dA * st.trSwing, st.trTo - st.trFrom);
  }
  if (T.tight) {
    // The loadout's animation for this speed tier; if the wave is too small for it, the biggest one that fits.
    let A = sim.anims[sim.loadout.turn[tier]];
    if (!A.allowed) {
      ev.push({ type: 'animation_too_big', tick: st.tick, name: A.name, needsWaveMm: A.minWaveHeightMm, waveMm: sim.wave.heightMm });
      for (let i = tier; i >= 0 && !A.allowed; i--) A = sim.anims[sim.loadout.turn[i]];
      if (!A.allowed) A = Object.values(sim.anims).filter(x => x.allowed).sort((x, y) => y.ticks - x.ticks)[0];
    }
    st.trAnim = A.id; st.trSwing = A.ticks; st.trDur = A.ticks + A.regTicks; st.trApexT = Math.max(1, idiv(A.ticks * A.apexQ10, Q10));
    st.trBoost = A.boostMmps;
    st.trS0 = st.s; st.trH0 = st.hF; st.trBase = A.baseMilli; keep = A.speedKeepQ10; name = A.name;
    st.trReach = idiv(mmToUnits(A.reachMm) * 65536, sim.faceLen);
    st.trDist = idiv(mmToUnits(A.distanceMm) * sim.mod.distQ, Q10);
    st.trM0 = along(st.dA * st.trSwing, st.trTo - st.trFrom);   // the swing carries on from how the board was already turning
    st.trM0H = along(st.dH * st.trApexT, st.trReach);
  }
  st.trName = name;
  st.v = idiv(st.v * keep, Q10);
  ev.push({ type: 'trick_started', tick: st.tick, trick: T.key, tier, name, animation: st.trAnim, ticks: st.trDur, hQ10: idiv(st.hF, 64) });
}

// One tick of a committed trick. Every turn has the same shape: one swing carried on from how the board was
// already turning, a short hold once it has redirected, then a drive along the new line. A top turn is
// animation-driven (fixed distance and reach); carve, cutback and a wrap travel on the board's own speed.
function moveStep(sim, ev, inp) {
  const { st, F, cfg } = sim;
  const T = sim.tricks[st.trKind], was = st.ang;
  st.trT++;
  const swinging = st.trT <= st.trSwing, scripted = T.tight && !st.trExt;
  if (scripted) {
    // Fixed time, fixed distance along the line, fixed reach up the face. The hold keeps heading and height.
    st.s = st.trS0 + idiv(st.trDist * st.trT, st.trDur);
    if (swinging) {
      st.ang = st.trFrom + swingTo(st.trTo - st.trFrom, st.trM0, idiv(st.trT * Q10, st.trSwing));
      if (st.trT <= st.trApexT) st.hF = st.trH0 + swingTo(st.trReach, st.trM0H, idiv(st.trT * Q10, st.trApexT));
      else st.hF = st.trH0 + st.trReach - idiv(idiv(st.trReach * F.animations.endDropQ10, Q10) * smoothQ(idiv((st.trT - st.trApexT) * Q10, st.trSwing - st.trApexT)), Q10);
    }
  } else if (swinging) {
    st.ang = st.trFrom + swingTo(st.trTo - st.trFrom, st.trM0, idiv(st.trT * Q10, st.trSwing));
    physics(sim, 0, 0, Q10, Q10, undefined, true);
    st.ang = st.trFrom + swingTo(st.trTo - st.trFrom, st.trM0, idiv(st.trT * Q10, st.trSwing));   // the swing owns the heading
  } else st.s += idiv(perTick(sim, st.v) * cosQ(sim, st.ang), Q10);
  if (st.hF > st.trPeak) st.trPeak = st.hF;
  if (!st.trExt && st.trT === (st.trSwing >> 1)) ev.push({ type: 'trick_hit', tick: st.tick, name: st.trName, tier: st.trTier });
  // Still holding while the board is still rotating: the swing carries on and round instead of stopping.
  if (T.extend && !st.trExt && inp && inp.hold && st.trT === Math.max(1, idiv(st.trSwing * T.extend.decideQ10, Q10))) {
    const X = T.extend, tier = st.trTier;
    st.trExt = 1; st.trT = 0; st.trSwing = X.ticks[tier]; st.trDur = st.trSwing + X.regather[tier]; st.trBoost = X.boost[tier];
    if (X.driveAng !== undefined) { st.driveTurn = 1; st.driveAng = X.driveAng; }
    st.trFrom = st.ang; st.trTo = reach(st.ang, X.target, T.dir); st.trM0 = along((st.ang - was) * st.trSwing, st.trTo - st.trFrom);
    ev.push({ type: 'trick_extended', tick: st.tick, name: X.names[tier], ticks: st.trDur });
    return;
  }
  // The trick lands when the board has redirected: the end of the swing. A wrap lands the turn and the wrap together.
  if (st.trT === st.trSwing) {
    let base = st.trBase;
    if (T.peakScored) base = idiv(base * keysAt(sim.mod.peak, idiv(st.trPeak, 64)), Q10);
    award(sim, ev, T.code, st.trTier, base, st.trName);
    ev[ev.length - 1].peakHQ10 = idiv(st.trPeak, 64);
    if (st.trExt) {
      st.armed = 1;
      award(sim, ev, T.code + 10, st.trTier, idiv(st.trBase * (T.extend.bonusQ10 - Q10), Q10), T.extend.names[st.trTier]);
      st.armed = 1;
    }
  }
  if (st.trT >= st.trDur) {
    st.mode = MODE.RIDE;
    if (Math.abs(normAng(st.ang)) <= F.animations.keepLineWithin) st.driveTurn = 0;     // facing forward enough: hold the line
    if (st.trBoost > 0) { st.driveT = rdiv(F.animations.boostMs * cfg.hz, 1000); st.driveV = st.trBoost; }
    else st.ret = F.slot.returnTicks;
  }
}

// The floater: along the top for rideTicks, then down for dropTicks, scoring when it comes off.
function floaterStep(sim, ev, inp) {
  const { st, F, cfg } = sim, L = F.floater;
  st.floatT++;
  if (st.floatT <= L.rideTicks && inp && inp.thumb && (inp.steer | 0) >= L.endSteer) st.floatT = L.rideTicks + 1;
  if (st.floatT <= L.rideTicks) {
    st.ang -= clampi(normAng(st.ang), -F.turnRate, F.turnRate);        // level out along the lip
    st.hF += idiv(L.rideHQ10 * 64 - st.hF, L.riseTicks);
    st.v -= idiv(st.v * L.dragQ10, Q10);
    st.s += idiv(perTick(sim, st.v) * cosQ(sim, st.ang), Q10);
  } else {
    st.ang += clampi(normAng(L.dropAng - st.ang), -F.turnRate, F.turnRate);
    physics(sim, 0, 0, Q10, Q10, undefined, true);
  }
  if (st.floatT >= L.rideTicks + L.dropTicks) {
    st.floatT = 0; st.ret = F.slot.returnTicks;
    award(sim, ev, L.code, 0, L.baseMilli, 'floater');
  }
}

function launchAir(sim, ev, hQ, smooth) {
  const { st, F, cfg } = sim;
  const tier = tierFor(F, st.carry);
  let vz = idiv(idiv(st.v * sinQ(sim, st.ang), Q10) * F.air.vzQ10, Q10) + F.air.tierVzBonusMmps[tier];
  if (vz < F.air.minVzMmps) vz = F.air.minVzMmps;
  st.vz = perTick(sim, vz); st.z = 0; st.mode = MODE.AIR; st.trTier = tier; st.airT = 0; st.airAng0 = st.ang; st.airAng1 = reach(st.ang, -170, -1);
  st.airLipQ = keysAt(F.air.scoreByLaunchH, hQ);
  st.airVs = idiv(perTick(sim, st.v) * Math.max(650, cosQ(sim, st.ang)), Q10);
  st.low = 0; st.driveT = 0; st.floatT = 0; st.floatDwell = 0;
  st.airTicks = Math.max(8, idiv(2 * vz * cfg.hz, F.air.gravityMmps2));
  st.airRotRate = idiv(F.air.spins[tier] * 3600, st.airTicks);
  ev.push({ type: 'air_started', tick: st.tick, tier, name: F.air.names[tier], vzMmps: vz, speedMmps: st.v, hQ10: hQ, smooth });
}

// The barrel (owner decisions 2026-12-05). Covered is purely positional: between the foam and the barrel's mouth.
// Inside, a steady drift pushes up the face and the thumb answers it; a band round the sweet spot narrows with time
// covered. Outside the band a grace timer runs; too far out either side is an instant fall (the lip throws you over,
// or lands on you), and so is dropping back into the foam ball. The pot grows every tick and banks only on the exit.
// The pocket's pace while covered: the barrel's own pace plus a drift toward the mouth, slower on a high line (a
// stall, deeper) and faster on a low one. Lined up at the sweet spot within pullInMm of a throwing barrel's mouth, the
// pocket draws you back into it. -1 elsewhere: the wave's ordinary push.
function tubePace(sim) {
  const { st, cfg, F } = sim, T = F.tube;
  const barrel = barrelLen(cfg, st.foam, st.fSec);
  if (barrel <= 0) return -1;
  const hq = idiv(st.hF, 64), gapMm = unitsToMm(st.s - st.foam);
  // The pull: a spring toward pullInDepthQ10 deep, never faster back than pullInMmps.
  const pull = hi => clampi(-idiv((gapMm - unitsToMm(barrel - idiv(barrel * T.pullInDepthQ10, Q10))) * T.pullInGainQ10, Q10), -T.pullInMmps, hi);
  if (st.inTube) {
    // The pull carries on for pullInMs after the lip comes over; then the barrel drifts you out.
    const drift = st.tubeT < sim.tube.pullTicks ? pull(T.exitDriftMmps) : T.exitDriftMmps;
    return Math.max(0, st.peelMmps + drift + (sim.tube.sweet - hq) * T.lineDriveMmpsPerHQ10);
  }
  if (!st.tubeSpent && gapMm > 0 && gapMm < unitsToMm(barrel) + T.pullInMm && Math.abs(hq - sim.tube.sweet) <= T.bandHalfStartHQ10) return Math.max(0, st.peelMmps + pull(0));
  return -1;
}

function tubeFall(sim, ev, reason) {
  const { st } = sim;
  const why = { high: 'carried up the wall and thrown over with the lip', low: 'the lip landed on you', foam: 'the foam ball took you' }[reason];
  ev.push({ type: 'tube_fall', tick: st.tick, reason, lostMilli: tubePot(sim) });
  ev.push({ type: 'fell', tick: st.tick, why });
  finish(st, ev, 5);
}

function tubeStep(sim, ev) {
  const { st, cfg, F } = sim, T = F.tube;
  if (st.mode === MODE.DONE) return;
  const barrel = barrelLen(cfg, st.foam, st.fSec);
  if (barrel <= 0) st.tubeSpent = 0;                                // a new barrel can draw you in again
  const ball = mmToUnits(T.foamBallMm);
  const covered = barrel > 0 && st.s < st.foam + barrel && st.s > st.foam + (st.inTube ? 0 : ball);
  if (st.inTube && st.s - st.foam <= ball) { tubeFall(sim, ev, 'foam'); return; }
  if (!covered) {
    if (st.inTube) {
      st.inTube = 0; st.tubeSpent = 1;
      const pts = tubePot(sim);
      st.score += pts; ev.push({ type: 'tube_exited', tick: st.tick, clean: 1, pointsMilli: pts, ticks: st.tubeT });
    }
    return;
  }
  if (!st.inTube) {
    st.inTube = 1; st.tubeAcc = 0; st.tubeT = 0; st.tubeGrace = 0; st.tubeSide = 0;
    ev.push({ type: 'tube_entered', tick: st.tick, via: 'free', depthMm: unitsToMm(st.foam + barrel - st.s), sweetHQ10: sim.tube.sweet, bandHalfHQ10: tubeBandHalf(sim, 0) });
  } else {
    st.tubeT++;
    if (st.mode === MODE.RIDE) st.hF += sim.tube.driftF;            // the wave draws you up the wall
  }
  const hq = idiv(st.hF, 64), half = tubeBandHalf(sim, st.tubeT), lo = sim.tube.sweet - half, hi = sim.tube.sweet + half;
  let fall = '';
  if (hq > Math.min(T.maxHQ10, hi + T.hardMarginHQ10)) fall = 'high';   // the lip hit follows the top of the band
  else if (hq < lo - T.hardMarginHQ10) fall = 'low';
  else {
    const side = hq > hi ? 1 : hq < lo ? -1 : 0;
    if (side !== st.tubeSide) {
      if (st.tubeSide === 0) st.tubeGrace = sim.tube.graceTicks;
      ev.push({ type: 'tube_band', tick: st.tick, edge: (side || st.tubeSide) > 0 ? 'high' : 'low', inside: side === 0 ? 1 : 0 });
      st.tubeSide = side;
    }
    if (side === 0) st.tubeGrace = 0;
    else if (--st.tubeGrace <= 0) fall = side > 0 ? 'high' : 'low';
  }
  if (fall) { tubeFall(sim, ev, fall); return; }
  const depthQ = clampi(idiv((st.foam + barrel - st.s) * Q10, barrel), 0, Q10);
  st.tubeAcc += idiv(idiv(idiv(T.potMilliPerSecond * depthQ, Q10) * sim.tube.sizeQ, Q10) * (st.tubeSide === 0 ? Q10 : T.graceQ10), Q10);
  ev.push({ type: 'tube_pot', tick: st.tick, potMilli: tubePot(sim), depthQ10: depthQ, side: st.tubeSide });
}

export function stepFree(sim, inp) {
  const { st, F, cfg } = sim;
  const ev = st.events = [];
  if (st.mode === MODE.DONE) return ev;
  const ang0 = st.ang, h0 = st.hF;
  const lean = inp && inp.lean ? (inp.lean < 0 ? -1 : 1) : 0;
  st.dragging = inp && inp.drag && st.mode === MODE.RIDE && !st.inTube ? 1 : 0;   // a second finger does nothing in the barrel
  advanceFoam(cfg, st);
  if (inp && inp.swipe && (st.mode === MODE.MOVE || st.mode === MODE.AIR)) {
    const left = st.mode === MODE.AIR ? st.airTicks - st.airT : st.trDur - st.trT;
    if (left <= F.combo.bufferTicks) { st.bufSwipe = inp.swipe | 0; st.bufT = F.combo.keepTicks; ev.push({ type: 'trick_buffered', tick: st.tick, swipe: st.bufSwipe }); }
  }
  if (st.mode === MODE.AIR) {
    st.airT++; st.s += st.airVs; st.z += st.vz; st.vz -= idiv(F.air.gravityMmps2 * UNIT, 1000 * cfg.hz * cfg.hz);
    st.rot += st.airRotRate;
    st.ang = st.airAng0 + idiv((st.airAng1 - st.airAng0) * smoothQ(idiv(st.airT * Q10, st.airTicks)), Q10);
    if (st.z <= 0 && st.vz < 0) {
      st.z = 0; st.vz = 0; st.rot = 0; st.mode = MODE.RIDE; st.ret = F.slot.returnTicks;
      st.v = idiv(st.v * F.air.landSpeedQ10, Q10);
      ev.push({ type: 'air_landed', tick: st.tick, quality: 'clean', spins: F.air.spins[st.trTier], pointsMilli: 0 });
      award(sim, ev, 1, st.trTier, idiv(F.air.baseMilli[st.trTier] * st.airLipQ, Q10), F.air.names[st.trTier]);
    }
  } else {
    if (F.pump.enabled && inp && inp.tap && st.hF >= 0) {
      const quick = st.tick - st.lastTap <= F.pump.quickTicks;
      st.lastTap = st.tick; st.nPumps++;
      let gain = idiv((quick ? F.pump.gainMmps : idiv(F.pump.gainMmps * F.pump.slowQ10, Q10)) * sim.mod.pumpQ, Q10);
      if (st.v + gain > F.pump.capMmps) gain = Math.max(0, F.pump.capMmps - st.v);
      st.v += gain; ev.push({ type: 'pump', tick: st.tick, gainMmps: gain, quick: quick ? 1 : 0 });
    }
    if (st.mode === MODE.MOVE) {
      moveStep(sim, ev, inp);
    } else {
      // A flick this tick wins; otherwise one remembered from the end of the last trick.
      // In the barrel the only job is steering: flicks do nothing there.
      const live = inp && !st.inTube ? inp.swipe | 0 : 0, swipe = live || (st.bufT > 0 && !st.inTube ? st.bufSwipe : 0);
      const hQ = idiv(st.hF, 64), a = normAng(st.ang), thumb = inp && inp.thumb ? 1 : 0;
      const steer = inp ? inp.steer : undefined;
      // Right trick (2) depends on context, like a half-pipe wall: climbing = top turn, trimming high = cutback.
      // Left trick (4) is the counter-clockwise carve.
      const up = a >= 30 && a <= 482;
      const T = swipe === 2 ? (up ? sim.tricks[2] : hQ >= F.cutbackMinHQ10 ? sim.tricks[3] : null) : swipe === 4 ? sim.tricks[4] : null;
      const aimUp = a >= F.air.minAng && a <= 512 - F.air.minAng;
      // An up flick a little early is held: the board keeps climbing and launches when it gets to the lip.
      if (swipe === 1 && aimUp && hQ >= F.air.flickFromHQ10 && hQ < F.air.minHQ10) {
        if (st.airWait === 0) ev.push({ type: 'air_queued', tick: st.tick, hQ10: hQ });
        st.airWait = F.air.flickWaitTicks; st.bufT = 0; st.bufSwipe = 0;
      }
      const floating = st.floatT > 0;                                 // a flick takes over from a floater
      const flickAir = (swipe === 1 || st.airWait > 0) && hQ >= F.air.minHQ10 && (aimUp || floating);
      // Arriving at the lip fast while pushing up launches too, once per drop.
      const smoothAir = !flickAir && !T && !floating && thumb && steer <= -F.autoAir.minPush && st.low === 1 && hQ >= F.autoAir.minHQ10 && st.v >= F.autoAir.minMmps && aimUp;
      if (flickAir || T) st.airWait = 0;
      if (flickAir || smoothAir) { st.airWait = 0; launchAir(sim, ev, hQ, smoothAir ? 1 : 0); }
      else if (T) {
        startTrick(sim, ev, T);
        moveStep(sim, ev, inp);                     // no frozen tick: the swing starts at once
      } else if (floating) {
        if (live) ev.push({ type: 'swipe_missed', tick: st.tick, swipe: live, hQ10: hQ, ang: a });
        if (thumb) st.relT = F.release.holdTicks;
        floaterStep(sim, ev, inp);
      } else if (st.airWait > 0) {
        // Waiting for the lip: the thumb is not steering, and the soft top edge stands aside.
        if (thumb) st.relT = F.release.holdTicks;
        physics(sim, -1, st.dragging, Q10, Q10, undefined, true);
        st.airWait--;
        if (st.airWait === 0) ev.push({ type: 'swipe_missed', tick: st.tick, swipe: 1, hQ10: hQ, ang: a });
      } else {
        if (live) ev.push({ type: 'swipe_missed', tick: st.tick, swipe: live, hQ10: hQ, ang: a });
        let keep = false, driving = st.driveT > 0;
        if (driving) {
          // After the regather: speed up down the face, holding the line unless the thumb asks firmly.
          const n = rdiv(F.animations.boostMs * sim.cfg.hz, 1000);
          st.v = clampi(st.v + idiv(st.driveV, n), 0, F.vCapMmps);
          st.driveT--;
          if (thumb && Math.abs(steer | 0) >= F.animations.takeoverSteer) driving = false;
          else {
            keep = true; if (st.driveT === 0) st.ret = F.slot.returnTicks;
            // A turn that finished facing back comes round down the line as it drives.
            if (st.driveTurn) st.ang += clampi(normAng(st.driveAng - st.ang), -F.animations.driveTurnRate, F.animations.driveTurnRate);
          }
        }
        if (thumb) st.relT = F.release.holdTicks;
        else if (!driving && st.relT > 0 && !steer && !lean && st.ret === 0) {
          keep = true; st.relT--;
          if (st.relT === 0 && hQ > F.release.returnAboveHQ10) st.ret = F.slot.returnTicks;   // high on the face: come back down
        }
        // Covered, the thumb moves the line less for the same movement.
        const s2 = steer !== undefined && steer !== null && st.inTube ? idiv(steer * F.tube.steerQ10, Q10) : steer;
        physics(sim, lean, st.dragging, Q10, Q10, keep ? undefined : s2, keep);
        // Floater: parked at the top with the thumb still asking for more.
        const L = F.floater, A = F.autoAir, now = idiv(st.hF, 64);
        const airComing = thumb && steer <= -A.minPush && st.low === 1 && st.v >= A.minMmps && now < A.minHQ10 && st.hF > h0;
        if (st.floatReady && thumb && st.driveT === 0 && !airComing && steer <= -L.minPush && now >= L.enterHQ10 && normAng(st.ang) >= L.minAng && st.v >= L.minMmps && !st.inTube) {
          if (++st.floatDwell >= L.dwellTicks) {
            st.floatReady = 0; st.floatDwell = 0; st.floatT = 1; st.ret = 0;
            ev.push({ type: 'trick_started', tick: st.tick, trick: 'floater', tier: 0, name: 'floater', animation: '', ticks: L.rideTicks + L.dropTicks, hQ10: now });
          }
        } else st.floatDwell = 0;
      }
      if (st.mode !== MODE.RIDE) { st.bufSwipe = 0; st.bufT = 0; st.relT = 0; st.airWait = 0; st.floatDwell = 0; }
      else if (st.bufT > 0) { st.bufT--; if (st.bufT === 0) st.bufSwipe = 0; }
    }
    // Pumping: going back and forth. Every time the heading swings back by minSwing is a stroke; a stroke
    // that follows the last one in rhythm adds speed, and a longer chain makes each one worth more.
    const FL = F.flow;
    if (st.mode === MODE.RIDE && st.floatT === 0 && inp && inp.thumb) {
      st.flowT++;
      if (st.flowT > FL.windowTicks) { st.flowN = 0; st.flowSide = 0; }
      const sv = inp.steer | 0;                                       // what the thumb itself did since the last reversal
      if (sv < st.flowLo) st.flowLo = sv;
      if (sv > st.flowHi) st.flowHi = sv;
      const d = normAng(st.ang - st.flowExt);
      if (st.flowDir === 0) {
        if (d >= FL.minSwing || d <= -FL.minSwing) { st.flowDir = d > 0 ? 1 : -1; st.flowFrom = st.flowExt; st.flowExt = st.ang; }
      } else if (d * st.flowDir > 0) st.flowExt = st.ang;            // still swinging the same way
      else if (-d * st.flowDir >= FL.minSwing) {                     // swung back: a reversal
        if (st.flowSide >= FL.warmupReversals && st.flowT >= FL.minTicks && st.flowHi - st.flowLo >= FL.minSteerSwing) {
          st.flowN = Math.min(st.flowN + 1, FL.maxLinks);
          const swing = Math.abs(normAng(st.flowExt - st.flowFrom));   // how wide this stroke was
          const gain = idiv(idiv(keysAt(FL.gainBySwing, swing) * (Q10 + (st.flowN - 1) * FL.linkBonusQ10), Q10) * sim.mod.pushQ, Q10);
          st.v = clampi(st.v + gain, 0, F.vCapMmps); st.nPumps++;
          ev.push({ type: 'flow', tick: st.tick, links: st.flowN, gainMmps: gain, swing });
        }
        st.flowDir = -st.flowDir; st.flowFrom = st.flowExt; st.flowExt = st.ang; st.flowSide = Math.min(st.flowSide + 1, FL.warmupReversals); st.flowT = 0; st.flowLo = sv; st.flowHi = sv;
      }
    } else { st.flowDir = 0; st.flowFrom = st.ang; st.flowExt = st.ang; st.flowSide = 0; st.flowN = 0; st.flowT = 0; st.flowLo = inp ? inp.steer | 0 : 0; st.flowHi = st.flowLo; }
    if (idiv(st.hF, 64) < F.rearmBelowHQ10) { st.armed = 1; if (st.mode === MODE.RIDE) { st.low = 1; st.floatReady = 1; } }
    if (st.mode !== MODE.AIR && idiv(st.hF, 64) > sim.mod.lipFall) { ev.push({ type: 'fell', tick: st.tick, why: st.mode === MODE.MOVE ? 'started the turn too late and went over the top' : 'went over the top without a trick' }); finish(st, ev, 4); }
    tubeStep(sim, ev);
  }
  // Carried speed: the recent peak, fading slowly, so the speed built in the bottom turn
  // is what a trick at the top is judged on, not the instant after the climb has spent it.
  // Forward limit: the surfer cannot outrun the wave past this distance ahead of the white water.
  if (st.mode !== MODE.DONE && st.s > st.foam + mmToUnits(F.limit.aheadMm)) st.s = st.foam + mmToUnits(F.limit.aheadMm);
  st.carry = Math.max(st.v, st.carry - F.carryFadeMmpsPerTick);
  st.dA = normAng(st.ang - ang0); st.dH = st.hF - h0;
  st.h = idiv(st.hF, 64); st.speedQ = idiv(st.v * 25600, F.vCapMmps);
  if (st.mode !== MODE.DONE) {
    if (st.mode !== MODE.AIR && st.s <= st.foam - mmToUnits(F.foamGraceMm)) finish(st, ev, cfg.sections[sectionAt(cfg, st.s, st.fSec)].final ? 2 : 3);
    else if (st.s >= cfg.waveEnd) finish(st, ev, 1);
  }
  st.tick++;
  return ev;
}
