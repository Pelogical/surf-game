// SURF.EXE rules engine — fixed 60 Hz, integer-only, dependency-free.
// Contract: briefs/sim-contract.md. Keep this file translatable to GDScript.
//
// Public API
//   createSim(content, wave, opts) -> sim        opts: { settings, loadout }
//   step(sim, input) -> events                   input: { down: 0|1, aim: -127..127 }
//   planRelease(sim, load, aim) -> plan          pure; same code path step() uses
//   releaseError(sim, moveIdx, secIdx) -> ticks  pure; error if released this tick
//   derived(sim) -> read-only view for renderers and bots
//   checksum(sim) -> uint32

import { Q10, UNIT, idiv, rdiv, clampi, absi, smoothQ, keysAt, mmToUnits, unitsToMm } from './fixed.js';
import { hashInit, hashInt } from './hash.js';

export const MODE = { RIDE: 0, MOVE: 1, AIR: 2, TUBE: 3, DONE: 4 };
export const GRADES = ['perfect', 'good', 'ok', 'off', 'free'];
export const G = { PERFECT: 0, GOOD: 1, OK: 2, OFF: 3, FREE: 4 };
export const OUTCOMES = ['riding', 'completed', 'closeout', 'foam', 'fall_air', 'fall_tube'];

export const DEFAULT_SETTINGS = { controlMode: 'A', trackGenerosity: 100 };

// ---------------------------------------------------------------- compile

function compile(content, wave, settings) {
  const S = content.sim;
  const hz = S.tickHz;
  const brk = content.breaks.find(b => b.id === wave.breakId);
  if (!brk) throw new Error('unknown break ' + wave.breakId);
  const typeIdx = {};
  content.sectionTypes.forEach((t, i) => { typeIdx[t.id] = i; });
  const gen = clampi(settings.trackGenerosity | 0, 25, 300);
  const win = name => {
    const base = rdiv(S.timing.windowsMs[name] * hz, 1000);
    const v = rdiv(base * gen, 100);
    return v < 1 ? 1 : v;
  };
  const gradeTable = t => GRADES.map(g => t[g]);
  const sections = wave.sections.map(sec => {
    if (!(sec.type in typeIdx)) throw new Error('unknown section type ' + sec.type);
    const t = content.sectionTypes[typeIdx[sec.type]];
    return {
      type: typeIdx[sec.type], typeId: sec.type,
      start: mmToUnits(sec.startMm), len: mmToUnits(sec.lengthMm),
      end: mmToUnits(sec.startMm + sec.lengthMm), sweet: mmToUnits(sec.sweetMm),
      peelMmps: sec.peelMmps, pace: sec.pace,
      barrel: t.barrel ? mmToUnits(sec.barrelMm) : 0,
      power: t.powerQ10, final: t.final ? 1 : 0,
    };
  });
  const moves = content.moves.map((m, i) => {
    const apexT = Math.max(1, rdiv(m.durationTicks * m.apexQ10, Q10));
    let lineSum = 0;
    for (let k = 1; k <= apexT; k++) lineSum += keysAt(m.path.line, idiv(k * Q10, m.durationTicks));
    return {
      idx: i, id: m.id, family: m.family, kind: m.kind, zone: m.aimZone, priority: m.priority,
      sections: m.sections.map(s => typeIdx[s]), requires: m.requiresSections.map(s => typeIdx[s]),
      offAff: m.offSectionAffinityQ10, loadMin: m.loadRangeQ10[0],
      speedReq: m.speedRequirement, cost: m.speedCostQ8, ret: m.speedReturnQ8,
      dur: m.durationTicks, apexT, lineSum, line: m.path.line, lineBlend: m.path.lineGradeBlend ? 1 : 0,
      apexH: m.path.apexH, apexAimH: m.path.apexAimH, exitH: m.path.exitH,
      base: m.scoring.baseMilli, air: m.air || null,
    };
  });
  const byZone = { high: [], mid: [], low: [] };
  for (const m of moves) byZone[m.zone].push(m);
  for (const z of Object.keys(byZone)) byZone[z].sort((a, b) => b.priority - a.priority || a.idx - b.idx);
  const families = [...new Set(moves.map(m => m.family))];
  return {
    hz, S, brk, sections, moves, byZone, families,
    waveEnd: mmToUnits(wave.lengthMm),
    vMin: S.speed.vMinMmps, vMax: S.speed.vMaxMmps,
    wPerfect: win('perfect'), wGood: win('good'), wOk: win('ok'), wReach: win('reach'),
    gradeScore: gradeTable(S.timing.scoreQ10), gradeSpeed: gradeTable(S.timing.speedQ10),
    gravity: idiv(S.air.gravityMmps2 * UNIT, 1000 * hz * hz),
    clip: mmToUnits(S.tube.clipMarginMm),
    cleanTol: S.air.cleanTolDdeg + (brk.forgiveness.airCleanTolBonusDdeg | 0),
    combos: content.combos.map(cb => ({
      id: cb.id, bonus: cb.bonusMilli,
      seq: cb.sequenceFamilies ? cb.sequenceFamilies.map(f => families.indexOf(f)) : null,
      distinct: cb.distinctMoves | 0,
    })),
  };
}

// ---------------------------------------------------------------- create

export function createSim(content, wave, opts = {}) {
  const settings = Object.assign({}, DEFAULT_SETTINGS, opts.settings || {});
  const cfg = compile(content, wave, settings);
  const st = {
    tick: 0,
    s: mmToUnits(wave.startSurferMm), h: cfg.S.line.rideH, z: 0, vz: 0, rot: 0,
    speedQ: cfg.S.speed.startSpeed * 256,
    foam: mmToUnits(wave.startFoamMm), fSec: 0, peelMmps: wave.sections[0].peelMmps,
    mode: MODE.RIDE, outcome: 0,
    down: 0, aim: 0, pressTick: -1, load: 0, loadStep: -1, stalling: 0,
    lockUntil: 0, bufRelease: 0, bufLoad: 0, bufAim: 0,
    lastPumpTick: -1000, bobUntil: 0,
    mv: -1, mvT: 0, mvH0: 0, mvApexH: 0, mvV: 0, mvGrade: G.FREE, mvSec: -1, mvErr: 0,
    mvLoad: 0, mvAim: 0, mvLinked: 0, mvAff: Q10, mvPocket: Q10, mvSpeedF: Q10, mvStart: 0,
    airV: 0, airHeld: 0, airPrep: 0, airTarget: 0, airPeak: 0,
    tubeAcc: 0, tubeMax: 0, tubeEntryQ: 0, tubeTicks: 0, tubeLastPump: -1000,
    score: 0, chain: 0, chainTick: 0, comboDone: 0,
    used: cfg.sections.map(() => 0), recent: [], chainMoves: [],
    nMoves: 0, nPumps: 0,
    events: [],
  };
  return { cfg, st, settings, loadout: opts.loadout || { board: 'default' }, wave };
}

// ---------------------------------------------------------------- pure helpers

export function speedToVel(cfg, speedQ) {
  const mmps = cfg.vMin + idiv(speedQ * (cfg.vMax - cfg.vMin), 25600);
  return idiv(mmps * UNIT, 1000 * cfg.hz);
}

function mmpsToSpeedQ(cfg, mmps) {
  return clampi(idiv((mmps - cfg.vMin) * 25600, cfg.vMax - cfg.vMin), 0, 25600);
}

export function sectionAt(cfg, pos, hint) {
  const secs = cfg.sections;
  let i = clampi(hint, 0, secs.length - 1);
  while (i > 0 && pos < secs[i].start) i--;
  while (i < secs.length - 1 && pos >= secs[i].end) i++;
  return i;
}

export function barrelLen(cfg, foam, fSec) {
  const sec = cfg.sections[fSec];
  if (!sec.barrel || foam < sec.start || foam >= sec.end) return 0;
  const p = idiv((foam - sec.start) * Q10, sec.len);
  let ramp = Q10;
  if (p < 150) ramp = smoothQ(idiv(p * Q10, 150));
  else if (p > 800) ramp = smoothQ(idiv((Q10 - p) * Q10, 224));
  return idiv(sec.barrel * ramp, Q10);
}

function gradeFor(cfg, errTicks) {
  const a = absi(errTicks);
  if (a <= cfg.wPerfect) return G.PERFECT;
  if (a <= cfg.wGood) return G.GOOD;
  if (a <= cfg.wOk) return G.OK;
  return G.OFF;
}

// Timing error in ticks if `move` were released now at track velocity v, aimed at section i.
// Positive = late (predicted apex is past the sweet spot). This is the authoritative definition.
function errFor(cfg, st, move, i, v) {
  const sPred = st.s + idiv(v * move.lineSum, Q10);
  return rdiv(sPred - cfg.sections[i].sweet, v < 1 ? 1 : v);
}

function findTarget(cfg, st, move, v) {
  let best = -1, bestErr = 0;
  for (let i = 0; i < cfg.sections.length; i++) {
    if (st.used[i]) continue;
    if (move.requires.length && move.requires.indexOf(cfg.sections[i].type) < 0) continue;
    const e = errFor(cfg, st, move, i, v);
    if (absi(e) > cfg.wReach) continue;
    if (best < 0 || absi(e) < absi(bestErr)) { best = i; bestErr = e; }
  }
  return { sec: best, err: bestErr };
}

function zoneOf(cfg, aim) {
  const t = cfg.S.gesture.aimZoneThreshold;
  return aim > t ? 'high' : aim < -t ? 'low' : 'mid';
}

// What would happen if the player released now with this load and aim. No mutation.
export function planRelease(sim, load, aim) {
  const { cfg, st } = sim;
  const list = cfg.byZone[zoneOf(cfg, aim)];
  let fallback = null;
  for (const m of list) {
    const speedAfter = Math.max(0, st.speedQ - m.cost);
    const v = speedToVel(cfg, speedAfter);
    const tgt = findTarget(cfg, st, m, v);
    const plan = { move: m, speedAfter, v, sec: tgt.sec, err: tgt.err,
      grade: tgt.sec < 0 ? G.FREE : gradeFor(cfg, tgt.err) };
    if (!m.requires.length) { if (!fallback) fallback = plan; }
    if (load < m.loadMin) continue;
    if (idiv(st.speedQ, 256) < m.speedReq) continue;
    if (m.requires.length && tgt.sec < 0) continue;
    return plan;
  }
  return fallback;
}

export function releaseError(sim, moveIdx, secIdx) {
  const { cfg, st } = sim;
  const m = cfg.moves[moveIdx];
  return errFor(cfg, st, m, secIdx, speedToVel(cfg, Math.max(0, st.speedQ - m.cost)));
}

// Read-only view. Renderers, HUD and bots use this; nothing here is stored state.
export function derived(sim) {
  const { cfg, st } = sim;
  const barrel = barrelLen(cfg, st.foam, st.fSec);
  const mouth = st.foam + barrel;
  return {
    tick: st.tick, mode: st.mode, outcome: OUTCOMES[st.outcome],
    sMm: unitsToMm(st.s), foamMm: unitsToMm(st.foam), hQ10: st.h, zMm: unitsToMm(st.z),
    rotDdeg: st.rot, speed: idiv(st.speedQ, 256), speedQ: st.speedQ,
    trackMmps: cfg.vMin + idiv(st.speedQ * (cfg.vMax - cfg.vMin), 25600),
    peelMmps: st.peelMmps, barrelMm: unitsToMm(barrel), mouthMm: unitsToMm(mouth),
    tubeDepthMm: st.mode === MODE.TUBE ? unitsToMm(mouth - st.s) : 0,
    tubeDepthQ10: st.mode === MODE.TUBE && barrel > 0 ? idiv((mouth - st.s) * Q10, barrel) : 0,
    load: st.load, loading: st.down && st.load > 0 ? 1 : 0, aim: st.aim,
    score: st.score, chain: st.chain, section: sectionAt(cfg, st.s, st.fSec),
    move: st.mode === MODE.MOVE || st.mode === MODE.AIR ? cfg.moves[st.mv].id : null,
  };
}

export function checksum(sim) {
  const st = sim.st;
  let h = hashInit();
  for (const v of [st.tick, st.s, st.h, st.z, st.vz, st.rot, st.speedQ, st.foam, st.mode, st.outcome,
    st.score, st.chain, st.load, st.down, st.nMoves, st.nPumps, st.tubeAcc]) h = hashInt(h, v);
  return h;
}

// ---------------------------------------------------------------- step internals

function addSpeed(cfg, st, ev, delta, reason) {
  const before = st.speedQ;
  st.speedQ = clampi(st.speedQ + delta, 0, 25600);
  if (st.speedQ !== before) ev.push({ type: 'speed_changed', tick: st.tick, reason, deltaQ8: st.speedQ - before, speedQ8: st.speedQ });
}

// A stalling surfer (over-held load) refuses the wave's push: only drag applies.
function relaxSpeed(cfg, st) {
  const dMm = unitsToMm(st.s - st.foam);
  const tgt = keysAt(cfg.S.speed.targetByFoamDistanceMm, dMm) * 256;
  if (st.speedQ < tgt) { if (!st.stalling) st.speedQ += idiv((tgt - st.speedQ) * cfg.S.speed.relaxUpQ10, Q10); }
  else st.speedQ -= idiv((st.speedQ - tgt) * cfg.S.speed.relaxDownQ10, Q10);
}

export function advanceFoam(cfg, st) {
  st.fSec = sectionAt(cfg, st.foam, st.fSec);
  const sec = cfg.sections[st.fSec];
  const p = clampi(idiv((st.foam - sec.start) * Q10, sec.len), 0, Q10);
  st.peelMmps = idiv(sec.peelMmps * keysAt(sec.pace, p), Q10);
  st.foam += idiv(st.peelMmps * UNIT, 1000 * cfg.hz);
}

function setChain(st, ev, value, reason) {
  if (st.chain === value) return;
  st.chain = value;
  if (value === 0) { st.chainMoves = []; st.comboDone = 0; }
  ev.push({ type: 'chain_updated', tick: st.tick, chain: value, reason });
}

function chainMult(cfg, chain) {
  if (chain <= 1) return Q10;
  const m = Q10 + (chain - 1) * cfg.S.chain.stepQ10;
  return m > cfg.S.chain.maxQ10 ? cfg.S.chain.maxQ10 : m;
}

function mulQ(v, q) { return idiv(v * q, Q10); }

// Adds a scored item to the chain and returns points awarded (milli-points).
// moveIdx -1 = tube ride (no variety entry). extraQ multiplies the result.
function award(cfg, st, ev, moveIdx, base, grade, load, aff, power, pocket, speedF, extraQ) {
  if (grade === G.OFF) { setChain(st, ev, 0, 'bog'); return 0; }
  const S = cfg.S;
  let pts = mulQ(base, cfg.gradeScore[grade]);
  pts = mulQ(pts, S.scoreFactors.loadFloorQ10 + mulQ(Q10 - S.scoreFactors.loadFloorQ10, load));
  pts = mulQ(pts, aff); pts = mulQ(pts, power); pts = mulQ(pts, pocket); pts = mulQ(pts, speedF); pts = mulQ(pts, extraQ);
  let repeats = 0;
  if (moveIdx >= 0) {
    for (const r of st.recent) if (r === moveIdx) repeats++;
    const vt = S.variety.multQ10;
    pts = mulQ(pts, vt[repeats < vt.length ? repeats : vt.length - 1]);
    st.recent.push(moveIdx);
    if (st.recent.length > S.variety.window) st.recent.shift();
  }
  let bonus = 0;
  if (grade !== G.FREE) {
    setChain(st, ev, st.chain + 1, 'scored');
    st.chainTick = st.tick;
    pts = mulQ(pts, chainMult(cfg, st.chain));
    if (moveIdx >= 0) {
      st.chainMoves.push(moveIdx);
      for (let ci = 0; ci < cfg.combos.length; ci++) {
        const cb = cfg.combos[ci];
        if (st.comboDone & (1 << ci)) continue;
        let hit = false;
        if (cb.seq && st.chainMoves.length >= cb.seq.length) {
          hit = true;
          const off = st.chainMoves.length - cb.seq.length;
          for (let k = 0; k < cb.seq.length; k++) {
            if (cfg.families.indexOf(cfg.moves[st.chainMoves[off + k]].family) !== cb.seq[k]) { hit = false; break; }
          }
        } else if (cb.distinct > 0) {
          hit = new Set(st.chainMoves).size >= cb.distinct;
        }
        if (hit) {
          st.comboDone |= (1 << ci); bonus += cb.bonus;
          ev.push({ type: 'combo_hit', tick: st.tick, combo: cb.id, bonusMilli: cb.bonus });
        }
      }
    }
  }
  st.score += pts + bonus;
  return pts + bonus;
}

function finish(st, ev, outcome) {
  st.mode = MODE.DONE; st.outcome = outcome;
  st.down = 0; st.load = 0;
  ev.push({ type: 'wave_finished', tick: st.tick, reason: OUTCOMES[outcome], scoreMilli: st.score });
}

function doPump(cfg, st, ev, scaleQ) {
  const P = cfg.S.pump;
  const dt = clampi(st.tick - st.lastPumpTick, 0, P.fullTicks);
  st.lastPumpTick = st.tick;
  st.nPumps++;
  let gain = idiv(P.gainQ8 * dt * dt, P.fullTicks * P.fullTicks);
  gain = mulQ(gain, scaleQ);
  const room = P.capSpeed * 256 - st.speedQ;
  if (gain > room) gain = room > 0 ? room : 0;
  st.bobUntil = st.tick + P.bobTicks;
  ev.push({ type: 'pump', tick: st.tick, gainQ8: gain });
  addSpeed(cfg, st, ev, gain, 'pump');
}

function executeRelease(sim, ev, load, aim, linked) {
  const { cfg, st } = sim;
  const plan = planRelease(sim, load, aim);
  const m = plan.move;
  addSpeed(cfg, st, ev, -m.cost, 'release_cost');
  if (linked) addSpeed(cfg, st, ev, cfg.S.link.speedBonusQ8, 'link');
  st.mode = MODE.MOVE; st.mv = m.idx; st.mvT = 0; st.mvStart = st.tick;
  st.mvH0 = st.h;
  st.mvApexH = clampi(m.apexH + idiv(aim * m.apexAimH, 127), 40, 1180);
  st.mvV = speedToVel(cfg, st.speedQ);
  st.mvSec = plan.sec; st.mvErr = plan.err; st.mvGrade = plan.grade;
  st.mvLoad = load; st.mvAim = aim; st.mvLinked = linked ? 1 : 0;
  st.mvAff = Q10; st.mvPocket = Q10; st.mvSpeedF = Q10;
  if (plan.sec >= 0) {
    const sec = cfg.sections[plan.sec];
    st.mvAff = m.sections.indexOf(sec.type) >= 0 ? Q10 : m.offAff;
    if (plan.grade !== G.OFF) st.used[plan.sec] = 1;
  }
  st.nMoves++;
  ev.push({ type: 'maneuver_released', tick: st.tick, move: m.id, section: plan.sec,
    errTicks: plan.err, grade: GRADES[plan.grade], load, aim, linked: linked ? 1 : 0 });
}

// Shared press/hold/release handling for RIDE and MOVE. exitTick = tick at which a
// release may execute (current tick when nothing is locking).
function gesture(sim, ev, pressed, released, exitTick, inMove) {
  const { cfg, st } = sim;
  const Gs = cfg.S.gesture;
  if (pressed) { st.pressTick = st.tick; st.load = 0; st.loadStep = -1; st.stalling = 0; }
  if (st.down) {
    const held = st.tick - st.pressTick;
    if (held >= Gs.tapMaxTicks) {
      st.load = clampi(idiv(held * Q10, Gs.loadTicks), 0, Q10);
      const stepNow = idiv(st.load * 8, Q10);
      if (st.loadStep < 0) ev.push({ type: 'load_started', tick: st.tick, load: st.load });
      else if (stepNow !== st.loadStep) ev.push({ type: 'load_updated', tick: st.tick, load: st.load });
      st.loadStep = stepNow;
      if (!inMove) {
        st.speedQ = Math.max(0, st.speedQ - Gs.loadDragQ8);
        if (held > Gs.loadTicks + Gs.overHoldGraceTicks) {
          if (!st.stalling) { st.stalling = 1; ev.push({ type: 'stall_started', tick: st.tick }); }
          st.speedQ = Math.max(0, st.speedQ - Gs.stallDragQ8);
        }
      }
    }
  }
  if (released) {
    const held = st.tick - st.pressTick;
    const load = st.load, aim = st.aim;
    st.load = 0; st.loadStep = -1; st.stalling = 0;
    const locked = st.tick < exitTick;
    if (held < Gs.tapMaxTicks) {
      doPump(cfg, st, ev, locked ? cfg.S.pump.duringMoveQ10 : Q10);
    } else if (!locked) {
      executeRelease(sim, ev, load, aim, 0);
    } else if (exitTick - st.tick <= cfg.S.link.windowTicks) {
      st.bufRelease = 1; st.bufLoad = load; st.bufAim = aim;
      ev.push({ type: 'release_buffered', tick: st.tick, load, aim, ticksEarly: exitTick - st.tick });
    } else {
      ev.push({ type: 'release_early', tick: st.tick, load });
      doPump(cfg, st, ev, cfg.S.pump.duringMoveQ10);
    }
  }
}

function followLine(cfg, st, target) {
  st.h += rdiv((target - st.h) * cfg.S.line.followQ10, Q10);
}

function enterTube(sim, ev, barrel) {
  const { cfg, st } = sim;
  let via = 'stall';
  st.tubeEntryQ = 512;
  if (st.mode === MODE.MOVE) {
    const m = cfg.moves[st.mv];
    via = 'entry_move';
    st.tubeEntryQ = cfg.gradeScore[st.mvGrade];
    const sec = st.mvSec >= 0 ? cfg.sections[st.mvSec] : null;
    const pts = award(cfg, st, ev, m.idx, m.base, st.mvGrade, st.mvLoad, st.mvAff, sec ? sec.power : Q10, Q10, Q10, Q10);
    ev.push({ type: 'maneuver_landed', tick: st.tick, move: m.id, grade: GRADES[st.mvGrade], pointsMilli: pts, chain: st.chain });
  }
  st.mode = MODE.TUBE; st.mv = -1;
  st.tubeAcc = 0; st.tubeMax = 0; st.tubeTicks = 0; st.tubeLastPump = -1000;
  st.load = 0; st.loadStep = -1; st.bufRelease = 0;
  if (st.down) st.pressTick = st.tick;
  ev.push({ type: 'tube_entered', tick: st.tick, via, depthMm: unitsToMm(st.foam + barrel - st.s) });
}

// minDepthQ: required depth as a fraction of barrel length before the state switches.
function maybeEnterTube(sim, ev, minDepthQ) {
  const { cfg, st } = sim;
  const barrel = barrelLen(cfg, st.foam, st.fSec);
  if (barrel <= 0) return;
  const depth = st.foam + barrel - st.s;
  if (depth > 0 && depth * Q10 >= barrel * minDepthQ && st.s > st.foam) enterTube(sim, ev, barrel);
}

function stepRide(sim, ev, pressed, released) {
  const { cfg, st } = sim;
  if (st.bufRelease && st.tick >= st.lockUntil) {
    st.bufRelease = 0;
    executeRelease(sim, ev, st.bufLoad, st.bufAim, 1);
    stepMove(sim, ev, pressed, released);
    return;
  }
  gesture(sim, ev, pressed, released, st.lockUntil, 0);
  if (st.mode === MODE.MOVE) { stepMove(sim, ev, 0, 0); return; }
  const L = cfg.S.line;
  let target = L.rideH;
  if (st.load > 0) {
    target = L.rideH + mulQ(L.loadLowH - L.rideH, smoothQ(st.load)) + mulQ(idiv(st.aim * L.aimBendH, 127), st.load);
  }
  if (st.tick < st.bobUntil) target += cfg.S.pump.bobH;
  followLine(cfg, st, target);
  st.s += speedToVel(cfg, st.speedQ);
  relaxSpeed(cfg, st);
  maybeEnterTube(sim, ev, 0);
}

function stepMove(sim, ev, pressed, released) {
  const { cfg, st } = sim;
  const m = cfg.moves[st.mv];
  gesture(sim, ev, pressed, released, st.mvStart + m.dur, 1);
  const t = ++st.mvT;
  let line = keysAt(m.line, idiv(t * Q10, m.dur));
  if (m.lineBlend) line = Q10 + mulQ(line - Q10, cfg.gradeScore[st.mvGrade]);
  const v = t <= m.apexT ? st.mvV : speedToVel(cfg, st.speedQ);
  st.s += mulQ(v, line);
  if (t <= m.apexT) {
    st.h = st.mvH0 + mulQ(st.mvApexH - st.mvH0, smoothQ(idiv(t * Q10, m.apexT)));
  } else {
    st.h = st.mvApexH + mulQ(m.exitH - st.mvApexH, smoothQ(idiv((t - m.apexT) * Q10, m.dur - m.apexT)));
    relaxSpeed(cfg, st);
  }
  if (t === m.apexT) {
    const sec = st.mvSec >= 0 ? cfg.sections[st.mvSec] : null;
    const power = sec ? sec.power : Q10;
    st.mvPocket = keysAt(cfg.S.scoreFactors.pocketByFoamDistanceMm, unitsToMm(st.s - st.foam));
    st.mvSpeedF = keysAt(cfg.S.scoreFactors.bySpeed, idiv(st.speedQ, 256));
    ev.push({ type: 'maneuver_grade', tick: st.tick, move: m.id, grade: GRADES[st.mvGrade], errTicks: st.mvErr,
      section: st.mvSec, sMm: unitsToMm(st.s), sweetMm: sec ? unitsToMm(sec.sweet) : -1 });
    let ret = mulQ(m.ret, cfg.gradeSpeed[st.mvGrade]);
    ret = mulQ(ret, 512 + idiv(st.mvLoad, 2));
    ret = mulQ(ret, power);
    addSpeed(cfg, st, ev, ret, 'release_return');
    if (m.kind === 'air') { launch(sim, ev, m); return; }
  }
  if (m.kind === 'tube' && st.mvGrade !== G.OFF && t >= m.apexT) {
    maybeEnterTube(sim, ev, cfg.S.tube.entryDepthQ10);
    if (st.mode === MODE.TUBE) return;
  }
  if (t >= m.dur) {
    let pts = 0;
    if (m.kind === 'tube') {
      setChain(st, ev, 0, 'tube_missed');
    } else {
      const sec = st.mvSec >= 0 ? cfg.sections[st.mvSec] : null;
      pts = award(cfg, st, ev, m.idx, m.base, st.mvGrade, st.mvLoad, st.mvAff, sec ? sec.power : Q10, st.mvPocket, st.mvSpeedF, Q10);
    }
    ev.push({ type: 'maneuver_landed', tick: st.tick, move: m.id, grade: GRADES[st.mvGrade], pointsMilli: pts, chain: st.chain });
    st.mode = MODE.RIDE; st.lockUntil = st.tick;
    if (st.bufRelease) {
      st.bufRelease = 0;
      executeRelease(sim, ev, st.bufLoad, st.bufAim, 1);
    }
  }
}

function launch(sim, ev, m) {
  const { cfg, st } = sim;
  const A = m.air;
  let vz = idiv(A.launchVzMmps * UNIT, 1000 * cfg.hz);
  vz = mulQ(vz, 768 + idiv(st.mvLoad, 4));
  const thr = cfg.S.gesture.aimZoneThreshold;
  vz = mulQ(vz, Q10 + idiv(A.aimVzQ10 * clampi(st.mvAim - thr, 0, 127 - thr), 127 - thr));
  vz = mulQ(vz, st.mvGrade === G.OFF ? A.offGradeVzQ10 : 768 + idiv(cfg.gradeScore[st.mvGrade], 4));
  st.mode = MODE.AIR; st.z = 0; st.vz = vz; st.rot = 0;
  st.airV = mulQ(speedToVel(cfg, st.speedQ), A.airLineQ10);
  st.airHeld = 0; st.airPrep = st.tick; st.airTarget = 0; st.airPeak = 0;
  st.load = 0; st.loadStep = -1; st.bufRelease = 0;
  ev.push({ type: 'air_started', tick: st.tick, move: m.id, vzMmps: idiv(vz * 1000 * cfg.hz, UNIT), grade: GRADES[st.mvGrade] });
}

function stepAir(sim, ev, pressed, released) {
  const { cfg, st } = sim;
  const A = cfg.S.air;
  if (pressed) { st.airHeld = 1; ev.push({ type: 'air_rotate_started', tick: st.tick }); }
  if (released) {
    st.airPrep = st.tick;
    const nearest = rdiv(st.rot, 3600) * 3600;
    st.airTarget = absi(nearest - st.rot) <= A.assistDdeg ? nearest : -1;
    ev.push({ type: 'air_landing_prepared', tick: st.tick, rotDdeg: st.rot, assisted: st.airTarget >= 0 ? 1 : 0 });
  }
  if (st.down) st.rot += A.rotRateDdeg;
  else if (st.airTarget >= 0 && st.rot !== st.airTarget) {
    const d = st.airTarget - st.rot, stepMax = idiv(A.rotRateDdeg, 2);
    st.rot += clampi(d, -stepMax, stepMax);
  }
  st.s += st.airV;
  st.z += st.vz; st.vz -= cfg.gravity;
  if (st.z > st.airPeak) st.airPeak = st.z;
  if (st.z <= 0 && st.vz < 0) land(sim, ev);
}

function land(sim, ev) {
  const { cfg, st } = sim;
  const A = cfg.S.air, m = cfg.moves[st.mv];
  st.z = 0; st.vz = 0;
  const r = ((st.rot % 3600) + 3600) % 3600;
  const err = r > 1800 ? 3600 - r : r;
  const spins = rdiv(st.rot, 3600);
  const prepped = !st.down && (st.tick - st.airPrep >= A.prepTicks || !st.airHeld);
  let q = err <= cfg.cleanTol ? 0 : err <= A.sketchTolDdeg ? 1 : 2;   // 0 clean, 1 sketchy, 2 failed
  if (!prepped && q < 2) q++;
  const quality = q === 0 ? 'clean' : q === 1 ? 'sketchy' : (cfg.brk.forgiveness.airFalls ? 'fall' : 'bail');
  let pts = 0;
  if (q < 2) {
    const sec = st.mvSec >= 0 ? cfg.sections[st.mvSec] : null;
    let extra = Q10 + spins * A.spinBonusQ10;
    if (q === 1) extra = mulQ(extra, A.sketchScoreQ10);
    pts = award(cfg, st, ev, m.idx, m.base, st.mvGrade, st.mvLoad, st.mvAff, sec ? sec.power : Q10, st.mvPocket, st.mvSpeedF, extra);
    if (q === 1) addSpeed(cfg, st, ev, -A.sketchSpeedLossQ8, 'sketchy_landing');
  } else {
    setChain(st, ev, 0, 'air_failed');
    addSpeed(cfg, st, ev, -A.bailSpeedLossQ8, 'bail');
  }
  ev.push({ type: 'air_landed', tick: st.tick, quality, spins, rotErrDdeg: err, peakMm: unitsToMm(st.airPeak), pointsMilli: pts });
  ev.push({ type: 'maneuver_landed', tick: st.tick, move: m.id, grade: GRADES[st.mvGrade], pointsMilli: pts, chain: st.chain });
  st.rot = 0;
  if (quality === 'fall') { finish(st, ev, 4); return; }
  st.mode = MODE.RIDE; st.mv = -1;
  st.lockUntil = st.tick + (q === 0 ? A.recoverTicks : A.sketchRecoverTicks);
  if (st.down) { st.pressTick = st.tick; st.load = 0; st.loadStep = -1; }
}

function stepTube(sim, ev, pressed, released) {
  const { cfg, st } = sim;
  const T = cfg.S.tube;
  if (pressed) st.pressTick = st.tick;
  if (released && st.tick - st.pressTick < cfg.S.gesture.tapMaxTicks) {
    const dt = clampi(st.tick - st.tubeLastPump, 0, T.pumpFullTicks);
    st.tubeLastPump = st.tick; st.nPumps++;
    const gain = idiv(T.pumpGainQ8 * dt * dt, T.pumpFullTicks * T.pumpFullTicks);
    ev.push({ type: 'tube_pumped', tick: st.tick, gainQ8: gain });
    addSpeed(cfg, st, ev, gain, 'tube_pump');
  }
  const tgt = mmpsToSpeedQ(cfg, mulQ(st.peelMmps, T.driftQ10));
  st.speedQ += idiv((tgt - st.speedQ) * T.relaxQ10, Q10);
  if (st.down) st.speedQ = Math.max(0, st.speedQ - T.dragQ8);
  followLine(cfg, st, T.tubeH);
  st.s += speedToVel(cfg, st.speedQ);
  st.tubeTicks++;
  const barrel = barrelLen(cfg, st.foam, st.fSec);
  const depth = st.foam + barrel - st.s;
  if (barrel > 0 && depth > 0) {
    const frac = idiv(depth * Q10, barrel);
    st.tubeAcc += frac;
    if (frac > st.tubeMax) st.tubeMax = frac;
  }
  st.chainTick = st.tick;
  if (st.s <= st.foam + cfg.clip && barrel > cfg.clip) {
    const pts = award(cfg, st, ev, -1, idiv(st.tubeAcc * T.scoreMilliPerSecond, Q10 * cfg.hz), G.PERFECT, Q10, Q10, Q10, Q10, Q10, mulQ(st.tubeEntryQ, T.clipKeepQ10));
    setChain(st, ev, 0, 'tube_clip');
    ev.push({ type: 'tube_exited', tick: st.tick, clean: 0, pointsMilli: pts, maxDepthQ10: st.tubeMax, ticks: st.tubeTicks });
    if (cfg.brk.forgiveness.tubeClipFalls) { finish(st, ev, 5); return; }
    addSpeed(cfg, st, ev, -T.clipSpeedLossQ8, 'tube_clip');
    st.mode = MODE.RIDE; st.lockUntil = st.tick + cfg.S.air.sketchRecoverTicks;
    return;
  }
  if (depth <= 0) {
    const pts = award(cfg, st, ev, -1, idiv(st.tubeAcc * T.scoreMilliPerSecond, Q10 * cfg.hz), G.PERFECT, Q10, Q10, Q10, Q10, Q10, st.tubeEntryQ);
    ev.push({ type: 'tube_exited', tick: st.tick, clean: 1, pointsMilli: pts, maxDepthQ10: st.tubeMax, ticks: st.tubeTicks });
    addSpeed(cfg, st, ev, mulQ(T.spitSpeedQ8, st.tubeMax), 'tube_spit');
    st.mode = MODE.RIDE; st.lockUntil = st.tick;
    if (st.down) { st.pressTick = st.tick; st.load = 0; st.loadStep = -1; }
  }
}

// ---------------------------------------------------------------- step
//
// Update order for tick n (input is the input sampled for tick n):
//   1. foam front advances            2. input edges are detected
//   3. the current mode updates: gesture -> movement -> speed -> mode transitions
//   4. chain timeout                  5. foam / wave-end checks
//   6. tick counter increments
// Events are appended in the order they occur.

export function step(sim, input) {
  const { cfg, st } = sim;
  const ev = st.events = [];
  if (st.mode === MODE.DONE) return ev;
  const down = input && input.down ? 1 : 0;
  const pressed = down && !st.down ? 1 : 0;
  const released = !down && st.down ? 1 : 0;
  // Aim is latched while held so the release tick uses the last held aim.
  if (down) st.aim = clampi((input && input.aim) | 0, -127, 127);
  else if (!released) st.aim = 0;
  advanceFoam(cfg, st);
  st.down = down;
  if (st.mode === MODE.RIDE) stepRide(sim, ev, pressed, released);
  else if (st.mode === MODE.MOVE) stepMove(sim, ev, pressed, released);
  else if (st.mode === MODE.AIR) stepAir(sim, ev, pressed, released);
  else if (st.mode === MODE.TUBE) stepTube(sim, ev, pressed, released);
  if (st.mode !== MODE.DONE) {
    if (st.mode !== MODE.RIDE) st.chainTick = st.tick;
    else if (st.chain > 0 && st.tick - st.chainTick > cfg.S.chain.windowTicks) setChain(st, ev, 0, 'timeout');
    if (st.mode !== MODE.AIR && st.mode !== MODE.TUBE && st.s <= st.foam) {
      finish(st, ev, cfg.sections[sectionAt(cfg, st.s, st.fSec)].final ? 2 : 3);
    } else if (st.s >= cfg.waveEnd) {
      finish(st, ev, 1);
    }
  }
  st.tick++;
  return ev;
}
