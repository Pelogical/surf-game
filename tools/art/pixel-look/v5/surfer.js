// ================= SURFER: one physical system (board, body, spray, camera) =================
// World frame shared by the wave, the physics, the rider and the camera. The wave is computed as a right-hander;
// a left-hander is the same world drawn mirrored, so every rule below holds for both.
//   +X  down the line: the way the break peels and the way the surfer travels ahead of it
//   -X  toward the breaking pocket (the break point is at X = Xb; sections with X < Xb are pitching or broken)
//   +Z  shoreward, -Z offshore, +Y up
// On the open face a point is (X, s): s = 0 at the top of the open face, s = 1 in the trough.
//   U = up the face, -U = down toward the trough, N = water surface normal (N = T x U), T = +X.
// The board heading is an angle phi in the face plane: heading = cos(phi) T + sin(phi) U.
//   phi = 0 trims down the line, phi > 0 climbs toward the lip, phi < 0 drops toward the trough,
//   |phi| > 90 points back at the pocket. The velocity direction psi follows phi through rail grip, so slides and
//   tail releases are a real difference between where the board points and where it goes.
// Turning: dphi > 0 (toward the wall) puts the wall-side rail in the water, dphi < 0 the shore-side rail.
//   A regular foot on a right-hander faces the wall (frontside): wall-side rail = toes, shore-side = heels.
//   A goofy foot on a right-hander faces the shore (backside): wall-side rail = heels, shore-side = toes.
const DEG = Math.PI / 180;
const add3 = (a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]], sub3 = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
const mul3 = (a, k) => [a[0] * k, a[1] * k, a[2] * k], dot3 = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const crs3 = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const nrm3 = a => { const l = Math.hypot(a[0], a[1], a[2]) || 1; return [a[0] / l, a[1] / l, a[2] / l]; };
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const T_DL = [1, 0, 0], T_SHORE = [0, 0, 1], UPW = [0, 1, 0];

let stance = 'regular', waveDir = 'R', debugOn = false, timeScale = 1, scen = 'ride';
const isFS = () => (stance === 'regular') === (waveDir === 'R');
// the rig draws its body facing its +Y side; with the wall mapped to +Y that is frontside
const rigGoofy = () => !isFS();

function faceFrame(X, s) {
  const S2 = section(X), dz = S2.fw - S2.FT[0], dy = -2 * S2.FT[1] * (1 - s), L = Math.hypot(dz, dy);
  const U = [0, -dy / L, -dz / L], N = [0, dz / L, -dy / L];
  return { p: [X, S2.FT[1] * (1 - s) * (1 - s), S2.FT[0] + dz * s], U, N, L, S2, dz };
}

// ---------- state ----------
const wparts = [], trail = [];
const RS = {
  X: 6, s: 0.38, phi: 4, psi: 4, v: 6, omega: 0, roll: 0, pitch: 0, comp: 0.35, pump: 0,
  air: false, p: [0, 0, 0], vel: [0, 0, 0], airFrame: null, land: 0, rail: 0, impact: 0, wipe: 0,
  lookAhead: 0, H: [1, 0, 0], Y: [0, 0, -1], Z: [0, 1, 0], U: [0, 1, 0], N: [0, 0, 1], step: '', stage: '', tube: 0,
};
const rider = { X: 0, y: 0, z: 0, s: 0.4, air: false };      // what the world drawing reads
function resetRider() {
  Object.assign(RS, { X: Xb + 2.0 * H0, s: 0.38, phi: 4, psi: 4, v: PEEL * 1.05, omega: 0, roll: 0, pitch: 0, comp: 0.35,
    air: false, land: 0, impact: 0, wipe: 0, tube: 0 });
  ctl.i = 0; ctl.t = 0; ctl.T = 0; ctl.started = 0; RS.wipeWhy = ''; RS.exitFlash = 0; RS.spit = 0;
  TS.covered = false; TS.tubeT = 0; TS.fore = null; TS.cls = 'open face'; SC.cur = {}; SC.tubeAcc = null; peelMul = 1; peelT = 0; camS.tb = 0; camS.tbv = 0; camS.cand = null;
  wparts.length = 0; trail.length = 0; camInit = false;
}

// ---------- physics ----------
const G_FACE = 11, G_AIR = 15;
function physics(dt, c) {
  if (RS.air) return airborne(dt, c);
  const prev = RS.phi;
  RS.phi += clamp(c.omega, -720, 720) * dt;
  RS.omega = (RS.phi - prev) / dt;
  // where the board goes trails where it points; low grip = tail release / slide
  const psi0 = RS.psi;
  RS.psi += (RS.phi - RS.psi) * Math.min(1, (c.grip || 14) * dt);
  RS.psiRate = (RS.psi - psi0) / dt;                 // how fast the travel direction really turns
  const F = faceFrame(RS.X, clamp(RS.s, 0, 1)), climb = Math.sin(RS.psi * DEG), along = Math.cos(RS.psi * DEG);
  // gravity along the face, the wave's push that keeps a trimming surfer near the pocket, turn and rail drag,
  // pumping (only pays on rail-to-rail weight changes) and stalling (drag hand, weight on the tail)
  // the wave's push is strongest in the pocket and fades out on the shoulder, and only drives you down the line
  const dd = RS.X - Xb, pocketPow = clamp(1.25 - dd / (3.2 * H0) * 0.5, 0.55, 1.25);
  const push = along > 0 ? 2.4 * Math.max(-PEEL * 0.4, PEEL * 1.0 * pocketPow * (1.1 - 0.25 * RS.s) - RS.v * along) * along : -0.8 * RS.v * (-along);
  const turnDrag = Math.abs(RS.omega) * DEG * 0.14 * RS.v * (c.grip < 8 ? 1.8 : 1);
  const a = -G_FACE * F.U[1] * climb + push - turnDrag + (c.pump || 0) * 4.5 - (c.stall || 0) * 10;
  RS.v = clamp(RS.v + a * dt, 1.2, PEEL * 2.0);
  // speed control in the tube (drag hand, weight back to stall, pumping to go): the surfer holds a pace
  if (c.vHold != null) RS.v += (c.vHold - RS.v) * Math.min(1, 2.5 * dt);
  RS.X += RS.v * along * dt;
  RS.s -= RS.v * climb * dt / F.L;
  if (RS.s > 1) { RS.s = 1; if (RS.psi < 0) RS.psi += (0 - RS.psi) * Math.min(1, 6 * dt); }
  if (RS.s < 0) {
    if (c.launch && RS.v * climb > 3) return launch(F);
    RS.s = 0; if (RS.psi > 0) RS.psi += (-5 - RS.psi) * Math.min(1, 8 * dt);   // the lip turns you back down
  }
  RS.roll += (clamp((RS.psiRate * 0.8 + RS.omega * 0.2) * RS.v * 0.012, -50, 50) - RS.roll) * Math.min(1, 10 * dt);
  RS.pitch += ((c.pitch || 0) - RS.pitch) * Math.min(1, 8 * dt);
  RS.rail = clamp(Math.abs(RS.roll) / 45, 0, 1) * Math.sign(RS.roll);
  const F2 = faceFrame(RS.X, clamp(RS.s, 0, 1));
  RS.p = F2.p; RS.U = F2.U; RS.N = F2.N; RS.S2 = F2.S2;
  const dir = add3(mul3(T_DL, Math.cos(RS.psi * DEG)), mul3(F2.U, Math.sin(RS.psi * DEG)));
  RS.vel = mul3(dir, RS.v);
}
function launch(F) {
  RS.air = true; RS.airT = 0;
  const dir = add3(mul3(T_DL, Math.cos(RS.psi * DEG)), mul3(F.U, Math.sin(RS.psi * DEG)));
  // the lip throws you up and forward: the vertical part of the climb plus a pop, carried along with the peeling
  // section, and a little shoreward so the board comes back down onto the face rather than over the back
  const vUp = RS.v * Math.sin(RS.psi * DEG);
  RS.vel = [Math.max(RS.v * Math.cos(RS.psi * DEG), PEEL * 0.98), vUp * F.U[1] * 1.1 + 2.2, 0.6 + 0.08 * RS.v];
  RS.p = F.p.slice(); RS.airFrame = { U: F.U, N: F.N, phi0: RS.phi };
}
function airborne(dt, c) {
  RS.airT += dt;
  RS.vel[1] -= G_AIR * dt;
  RS.p = add3(RS.p, mul3(RS.vel, dt));
  RS.X = RS.p[0];
  // the board keeps its heading; the nose comes up off the lip then is brought down to meet the face
  RS.phi += (c.omega || 0) * dt; RS.psi = RS.phi; RS.omega = c.omega || 0;
  RS.pitch += ((c.pitch || 0) - RS.pitch) * Math.min(1, 6 * dt);
  RS.roll += (0 - RS.roll) * Math.min(1, 4 * dt); RS.rail = 0;
  const S2 = section(RS.X), dz = S2.fw - S2.FT[0], s = (RS.p[2] - S2.FT[0]) / dz;
  const fy = s < 0 ? S2.h : S2.FT[1] * (1 - Math.min(1, s)) * (1 - Math.min(1, s));
  if (RS.vel[1] < 0 && RS.p[1] <= fy && s >= 0) {
    RS.air = false; RS.s = clamp(s, 0, 1);
    const F = faceFrame(RS.X, RS.s), vAlong = dot3(RS.vel, T_DL), vUp = dot3(RS.vel, F.U);
    RS.v = clamp(Math.hypot(vAlong, vUp) * 0.85, 2, PEEL * 2.2);
    RS.psi = Math.atan2(vUp, vAlong) / DEG;
    // landing quality: how well the board's heading matches where it is going
    const err = Math.abs(((RS.phi - RS.psi + 540) % 360) - 180);
    RS.landQ = clamp(1 - err / 60, 0, 1); RS.land = 1; RS.phi = RS.psi + (RS.phi - RS.psi) * 0.3;
    RS.v *= 0.75 + 0.25 * RS.landQ;
  }
}

// ---------- board and body frames ----------
function boardFrame() {
  let U = RS.U, N = RS.N;
  if (RS.air && RS.airFrame) { U = RS.airFrame.U; N = RS.airFrame.N; }
  const ph = RS.phi * DEG, pt = RS.pitch * DEG, ro = RS.roll * DEG;
  const H0v = add3(mul3(T_DL, Math.cos(ph)), mul3(U, Math.sin(ph)));
  const Hp = nrm3(add3(mul3(H0v, Math.cos(pt)), mul3(N, Math.sin(pt)))), Np = nrm3(sub3(mul3(N, Math.cos(pt)), mul3(H0v, Math.sin(pt))));
  const Yr = crs3(Np, Hp);
  const Z = nrm3(add3(mul3(Np, Math.cos(ro)), mul3(Yr, Math.sin(ro)))), Y = nrm3(sub3(mul3(Yr, Math.cos(ro)), mul3(Np, Math.sin(ro))));
  RS.H = Hp; RS.Y = Y; RS.Z = Z;
  return { H: Hp, Y, Z };
}
// world vector -> the rig's space (x to the nose, y to the side the rider faces, z off the deck)
function toRig(B, w) { const ts = rigGoofy() ? -1 : 1; return [dot3(w, B.H), dot3(w, B.Y) * ts, dot3(w, B.Z)]; }

// The rider's pose is built from the physics every frame, then shaped by the riding style.
// Technique baseline (see the findings doc): bend at the knees not the waist; weight a little forward to trim and
// to drive a pump down the face, centred through the bottom of a turn, onto the back foot (~80%) as the board climbs
// and pivots at the lip; compress at the base of a turn, extend up the face, compress again to regather and land;
// the rear knee drives in toward the front foot whenever the rail is loaded; head and shoulders lead every rotation
// and the hips follow; the front arm points where you are going, the trailing arm stays low (frontside it reaches
// for the face on a bottom turn, backside it trails behind on the heel side). Backside the shoulders are more closed
// and the head looks over the front shoulder. In a backside barrel the rear knee goes to the deck (pig dog) and the
// trailing hand grabs the outside rail; frontside the trailing hand drags on the face to stall.
const BP = { P: null };
function lerp3(a, b, t) { return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t]; }
function buildPose(B, c, dt) {
  const st = ST(), fs = isFS();
  const rate = RS.psiRate || 0, inside = rate >= 0 ? RS.Y : mul3(RS.Y, -1);
  const turnAcc = Math.abs(rate) * DEG * RS.v;                       // centripetal: speed x how fast the path bends
  const upEff = RS.air ? UPW : nrm3(add3(mul3(UPW, 9.8), mul3(inside, Math.min(8.5, turnAcc))));
  const up = toRig(B, upEff), rail = Math.abs(RS.rail);
  const load = Math.min(1, turnAcc / 9);                               // how hard the rail is loaded
  const comp = clamp(RS.comp + RS.land * 0.45 + load * 0.22 * st.turnComp, 0, 1);
  const W = st.width, fa = [0.23 * W, 0, 0.035], ba = [-0.27 * W, 0, 0.035], mid = [(fa[0] + ba[0]) / 2, 0, 0.035];
  // weight: hips over the loaded foot
  const wgt = clamp((c.w ?? 0.1) + st.hipFore * 0.5, -1, 1);
  const hipD = 0.44 - 0.27 * comp;
  const dirHip = nrm3(add3(mul3(up, 0.62), [0, 0, 0.38]));
  let P = add3(add3(mid, mul3(dirHip, hipD)), [wgt * 0.075 * W, 0.03, 0]);
  // spine: mostly from apparent gravity; the waist only bends in deep compressions (and by style)
  // (in a tube every style uses the same fold, so no style fits a smaller barrel than another)
  const bend = c.tube ? Math.max(0, comp - 0.6) * 1.6 + Math.max(0, comp - 0.85) * 6 : st.torso * 0.35 + Math.max(0, comp - 0.6) * 0.7;
  const sp = nrm3(add3(nrm3(add3(mul3(up, 0.7), [0, 0, 0.3])), [0.12 * bend + wgt * 0.06, 0.5 * bend + 0.05, 0]));
  // knees: the rear knee tucks in toward the front foot as the rail loads and the body compresses
  const tuck = clamp((0.25 + rail * 0.9 + Math.max(0, comp - 0.4)) * st.tuck, 0, 1.2);
  let kb = lerp3([-0.35, 1, 0.25], [0.6, 0.85, -0.12], Math.min(1, tuck));
  let kf = [0.35, 1, 0.25];
  // shoulders lead, hips follow; backside the shoulders are more closed
  const lead = clamp(-rate * 0.12 * (0.7 + st.armAct * 0.3), -65, 65);
  const sw = (fs ? -20 : -34) + lead, hy = (fs ? -8 : -14) + lead * 0.35;
  // gaze: where the board will be pointing a moment from now
  const fut = (RS.phi + RS.omega * st.lead + (c.look || 0)) * DEG;
  const Uf = RS.air && RS.airFrame ? RS.airFrame.U : RS.U;
  let lookW = nrm3(add3(add3(mul3(T_DL, Math.cos(fut)), mul3(Uf, Math.sin(fut))), [0, -0.12, 0]));
  if (c.lookExit) lookW = nrm3([1, -0.05, 0.03]);
  let lk = toRig(B, lookW);
  if (!fs) lk = nrm3(add3(lk, [0.25, 0, 0]));                         // backside: eyes over the front shoulder
  // arms
  const ins = toRig(B, inside), act = st.armAct, low = st.armLow, wide = st.armWide;
  const reach = nrm3([lk[0], lk[1] * 0.8, Math.max(-0.25, lk[2])]);
  let hf = add3(P, add3(mul3(reach, 0.34 + 0.06 * act), [0.02, 0.06 * wide, 0.1 - comp * 0.07 - low]));
  let hb = add3(P, [-0.28 - 0.06 * (wide - 1), 0.14 * wide, 0.03 - comp * 0.09 - low]);
  if (rail > 0.15 && !RS.air) {
    // the trailing hand goes to the inside of the turn: frontside it reaches for the face, backside it trails low
    hb = add3(hb, add3(mul3(ins, 0.28 * rail * act), [0.04, 0, -0.14 * rail]));
    hf = add3(hf, [0, 0, 0.08 * rail * act]);
  }
  if (c.arms === 'snap') { hb = add3(hb, mul3(reach, -0.18 * act)); hf = add3(hf, [0, 0, 0.1 * act]); }
  if (RS.air) {
    const a = st.air.arms; hf = add3(hf, [0.05, 0.12 * a, 0.12 * a + (c.armsUp || 0)]); hb = add3(hb, [-0.05, 0.12 * a, 0.1 * a + (c.armsUp || 0)]);
    P = add3(P, [0, 0, -0.06 * st.air.tuck * (c.airTuck || 0)]);
  }
  // barrel posture
  if (c.tube) {
    if (!fs) {          // pig dog: rear knee to the deck, trailing hand on the outside rail
      kb = lerp3(kb, [0.35, 0.55, -0.9], 0.85); hb = [0.02, 0.17, 0.06]; P = add3(P, [0, 0, -0.04 * comp]);
    } else if (st.tube === 'drag' || c.drag) {
      hb = add3(P, [-0.12, 0.34, -0.26]);
    } else if (st.tube === 'tall') { hb = add3(P, [-0.24, 0.16, 0.0]); }
    hf = add3(P, [0.36, 0.1, 0.06]);
  } else if (c.drag) { hb = add3(P, [-0.16, -0.2 * (fs ? -1 : 1) + 0.1, -0.24]); }
  const tgt = { P, sp, hf, hb, lk, kb, kf };
  // flow: the body moves toward its target at the style's pace (snappy or drawn out)
  const k = Math.min(1, dt * 16 / st.flow);
  if (!BP.P || RS.reset) { Object.assign(BP, tgt); RS.reset = false; }
  else for (const key in tgt) BP[key] = lerp3(BP[key], tgt[key], key === 'lk' ? Math.min(1, k * 1.6) : k);
  RS.headH = headTop(BP);
  return { th: 0, pi: 0, ro: 0, P: BP.P, hy, sp: nrm3(BP.sp), sw, st: clamp(RS.roll / 300, -0.12, 0.12), hf: BP.hf, hb: BP.hb, lk: nrm3(BP.lk), fa, ba, kf: BP.kf, kb: BP.kb };
}
// height of the top of the head above the deck, in world units, for a pose (used by the barrel clearance check)
function headTop(bp) { const top = bp.P[2] + nrm3(bp.sp)[2] * 0.3 + 0.1 + 0.075; return top * RIG_K; }

// ---------- controller: the "player". Each move is preparation, execution and recovery steps whose ----------
// commands are steering, rail grip, compression, pump and stall. Steps end on physical conditions, not timers.
const ctl = { i: 0, t: 0, T: 0, key: {} };
const dRel = () => RS.X - Xb;
const steer = (target, k = 5, max = 240) => clamp((target - RS.phi) * k, -max, max);
function trimCmd(sT = 0.38, dT = 2.0 * H0) {
  const tgt = clamp((RS.s - sT) * 70 + (dRel() - dT) * 2.5, -22, 26);
  const behind = dRel() < dT - 0.5 * H0;
  return { omega: steer(tgt, 4, 90), grip: 14, comp: 0.32 + 0.04 * Math.sin(ctl.T * 2.1), pump: behind ? 0.8 : 0 };
}
// riding between moves: settle, and get back in front of the pocket before the next move
const trimStep = (dur, sT) => ({ n: 'trim', st: 'ride', until: () => ctl.t > dur && dRel() > 1.1 * H0, max: dur + 3, cmd: () => trimCmd(sT) });
const MOVES2 = {
  trim: [trimStep(3)],
  pump: [{ n: 'pump', st: 'execute', dur: 4.4, cmd: () => {
    // a pump is a rail-to-rail S down the face: weight forward and compress as the board drops, extend and unweight as
    // it climbs. The rhythm is the style's; the speed it makes is the same for every style.
    const T = 1.05 * ST().pumpT, w = Math.sin(ctl.t * 2 * Math.PI / T), tgt = 6 + 24 * w + clamp((RS.s - 0.4) * 50, -10, 10);
    const down = RS.omega < 0, b = ST().pumpBody;
    return { omega: steer(tgt, 6, 160), grip: 14, comp: down ? 0.35 + 0.3 * b : 0.32 - 0.15 * b, pump: (down ? 0.9 : 0.1), w: down ? 0.45 : -0.05 };
  } }, { n: 'trim', st: 'recover', dur: 1.2, cmd: () => trimCmd() }],
  bt_snap: [
    trimStep(1.0),
    { n: 'drop to the trough', st: 'prepare', until: () => RS.s > 0.74, max: 1.6, cmd: () => ({ omega: steer(-48, 6, 200), grip: 14, comp: 0.5, w: 0.35, look: 20 }) },
    { n: 'bottom turn', st: 'execute', until: () => RS.phi >= 56, max: 1.4, cmd: () => ({ omega: 150 + RS.v * 6, grip: 12, comp: 0.92, w: 0.0, look: 45 }) },
    { n: 'drive to the lip', st: 'execute', until: () => RS.s < 0.08, max: 1.4, cmd: () => ({ omega: steer(58, 4, 80), grip: 14, comp: 0.28, w: -0.45, look: -20 }) },
    { n: 'snap', st: 'execute', until: () => RS.phi <= -58, max: 0.6, cmd: () => ({ omega: -520, grip: 3.2, comp: 0.5, pitch: 8, look: -50, w: -0.85, arms: 'snap' }),
      done: () => { RS.impact = 1; } },
    { n: 'regather', st: 'recover', dur: 0.2, cmd: () => ({ omega: 0, grip: 10, comp: 0.8, w: 0.1 }) },
    { n: 'drive down', st: 'recover', until: () => RS.s > 0.42, max: 1.2, cmd: () => ({ omega: steer(-32, 5, 150), grip: 14, comp: 0.45, pump: 0.3, w: 0.35 }) },
    trimStep(1.2),
  ],
  carve: [
    trimStep(1.0),
    { n: 'drop to the trough', st: 'prepare', until: () => RS.s > 0.72, max: 1.6, cmd: () => ({ omega: steer(-42, 6, 200), grip: 14, comp: 0.5, w: 0.35 }) },
    { n: 'bottom turn', st: 'execute', until: () => RS.phi >= 42, max: 1.4, cmd: () => ({ omega: 130 + RS.v * 5, grip: 12, comp: 0.88, w: 0, look: 40 }) },
    { n: 'drive up the face', st: 'execute', until: () => RS.s < 0.26, max: 1.4, cmd: () => ({ omega: steer(44, 4, 80), grip: 14, comp: 0.3, w: -0.3 }) },
    { n: 'power carve', st: 'execute', until: () => RS.phi <= -95, max: 1.6, cmd: () => ({ omega: -175, grip: 13, comp: 0.85, w: -0.35, look: -60 }),
      done: () => { RS.impact = 0.7; } },
    { n: 'drive out of the carve', st: 'recover', until: () => RS.phi >= -30, max: 1.0, cmd: () => ({ omega: 140, grip: 14, comp: 0.55, w: 0.3 }) },
    trimStep(1.2),
  ],
  roundhouse: [
    { n: 'run to the shoulder', st: 'prepare', until: () => dRel() > 2.6 * H0 && ctl.t > 1, max: 4, cmd: () => ({ ...trimCmd(0.45, 3.2 * H0), pump: 0.8, w: 0.3 }) },
    { n: 'climb the shoulder', st: 'prepare', until: () => RS.s < 0.2, max: 1.2, cmd: () => ({ omega: steer(40, 5, 140), grip: 14, comp: 0.4, w: -0.2 }) },
    { n: 'cutback', st: 'execute', until: () => RS.phi <= -165, max: 2.2, cmd: () => ({ omega: -230 - RS.v * 4, grip: 12, comp: 0.8, look: -60, w: -0.2 }) },
    { n: 'carve back to the pocket', st: 'execute', until: () => dRel() < 2.7 * H0, max: 2.4, cmd: () => ({ omega: steer(-182 + (RS.s - 0.55) * 40, 4, 80), grip: 14, comp: 0.5, look: -20, w: 0.1 }) },
    { n: 'rebound off the foam', st: 'execute', until: () => RS.phi <= -330 || (dRel() < -0.15 * H0 && RS.phi < -280), max: 1.4, cmd: () => ({ omega: dRel() < 0.6 * H0 ? -420 : -300, grip: 10, comp: 0.85, look: -70, w: -0.5, arms: 'snap' }),
      done: () => { RS.impact = 0.6; } },
    { n: 'recover down the line', st: 'recover', until: () => Math.abs(RS.phi + 360) < 8, max: 1, cmd: () => ({ omega: steer(-360, 5, 160), grip: 14, comp: 0.45, pump: 0.8, w: 0.3 }),
      done: () => { RS.phi += 360; RS.psi += 360; } },
    trimStep(1.2),
  ],
  air: [
    trimStep(0.8),
    { n: 'drop for speed', st: 'prepare', until: () => RS.s > 0.72, max: 1.6, cmd: () => ({ omega: steer(-45, 6, 200), grip: 14, comp: 0.55, pump: 0.5, w: 0.4 }) },
    { n: 'bottom turn', st: 'prepare', until: () => RS.phi >= 64, max: 1.4, cmd: () => ({ omega: 170 + RS.v * 6, grip: 12, comp: 0.92, look: 40, w: 0 }) },
    { n: 'approach the lip', st: 'prepare', until: () => RS.s < 0.22, max: 1.2, cmd: () => ({ omega: steer(64, 4, 60), grip: 14, comp: 0.35, w: -0.2 }) },
    { n: 'compress to pop', st: 'prepare', until: () => RS.air, max: 0.8, cmd: () => ({ omega: steer(64, 4, 60), grip: 14, comp: 0.88, launch: 1, w: -0.3 }) },
    { n: 'straight air', st: 'execute', until: () => !RS.air, max: 2.5, cmd: () => ({ omega: RS.airT < 0.08 ? 0 : RS.vel[1] > 0 ? steer(8, 7, 420) : steer(-28, 4, 240), comp: RS.airT < 0.15 ? 0.2 : 0.62, airTuck: RS.vel[1] > 0 ? 1 : 0.4, pitch: RS.vel[1] > 0 ? 6 : -12, armsUp: 0.08, look: -30, w: 0 }) },
    { n: 'land and absorb', st: 'recover', dur: 0.5, cmd: () => ({ omega: steer(-20, 4, 120), grip: 14, comp: 0.75, w: 0.15 }) },
    trimStep(1.0),
  ],
  // the barrel: the controller reads the same clearance check the game uses. It sets a line, and only rides as deep as
  // the tube really has room for; when there is no room it races out instead (unless the scenario forces it in).
  barrel: [
    trimStep(1.0, 0.45),
    { n: 'line up the section', st: 'prepare', until: () => TS.fore && TS.fore.covered, max: 2.5, cmd: () => ({ ...trimCmd(0.48, 1.2 * H0), lookExit: 0 }) },
    { n: 'set the line', st: 'prepare', until: () => TS.covered, max: 4.5, cmd: () => ({ omega: steer(clamp((RS.s - tubeLineS()) * 60, -15, 15), 4, 80), grip: 14, comp: TS.fore && TS.fore.covered ? Math.max(0.6, TS.fore.compNeed) : 0.6, stall: 1, vHold: PEEL * peelMul * (section(RS.X).q > 0.04 ? 0.7 : 0.4), drag: 1, lookExit: 1, tube: TS.fore && TS.fore.covered ? 1 : 0, w: -0.2 }) },
    { n: 'in the barrel', st: 'execute', start: () => { if (scen === 'closeout') closeoutStart(); }, until: () => ctl.t > tubeHold() || (!ctl.force && TS.cls === 'no room') || TS.outT > 0.35 && ctl.t > 0.3, max: 3.5, cmd: () => {
      const want = tubeDepthTarget(), e = TS.depth - want;      // depth: how far the lip tip is past the surfer
      return { omega: steer(clamp((RS.s - tubeLineS()) * 60, -12, 12), 4, 80), grip: 14, comp: TS.compNeed, pump: e > 0.12 ? 1 : 0, drag: e < -0.15 ? 1 : 0, vHold: PEEL * peelMul * (1 + clamp(e * 0.5, -0.35, 0.45)), lookExit: 1, tube: 1, w: 0.25 };
    } },
    { n: 'race for the exit', st: 'recover', until: () => !TS.covered && dRel() > 0.25 * H0, max: 2.5, cmd: () => ({ omega: steer(clamp((RS.s - tubeLineS()) * 60, -12, 12) - 4, 4, 80), grip: 14, comp: Math.max(0.55, TS.covered ? TS.compNeed : 0), pump: 1, lookExit: 1, tube: TS.covered ? 1 : 0, w: 0.4 }) },
    trimStep(1.4),
  ],
  free: [{ n: 'your line (arrow keys)', st: 'ride', dur: 1e9, cmd: () => {
    const k = ctl.key, sgn = waveDir === 'R' ? 1 : -1;   // screen right is toward the wall on a right, the flats on a left
    const turn = (k.ArrowRight ? 1 : 0) - (k.ArrowLeft ? 1 : 0);
    return { omega: turn ? turn * sgn * 200 : steer(RS.phi * 0.6, 3, 60), grip: 13, comp: TS.covered ? TS.compNeed : k.ArrowDown ? 0.85 : 0.32, pump: k.ArrowUp ? 1 : 0, stall: k.ArrowDown ? 0.8 : 0, launch: 1, tube: TS.covered ? 1 : 0, lookExit: TS.covered ? 1 : 0 };
  } }],
};
const SCEN = {
  ride: ['trim', 'pump', 'bt_snap', 'carve', 'roundhouse', 'air', 'barrel'],
  stance: ['trim', 'bt_snap', 'roundhouse'], trim: ['trim'], carve: ['carve'], snap_carve: ['bt_snap', 'carve'], barrel_force: ['barrel'], closeout: ['barrel'], pump: ['pump'], bt_snap: ['bt_snap'], roundhouse: ['roundhouse'], air: ['air'], barrel: ['barrel'], free: ['free'],
};
function stepsNow() { const list = SCEN[scen] || SCEN.ride; const out = []; for (const m of list) for (const s of MOVES2[m]) out.push(Object.assign({ m }, s)); return out; }
function control(dt) {
  const steps = stepsNow(); if (ctl.i >= steps.length) ctl.i = 0;
  const st = steps[ctl.i]; if (ctl.t === 0 && st.start && !ctl.started) { st.start(); ctl.started = 1; }
  ctl.t += dt; ctl.T += dt; ctl.force = scen === 'barrel_force' || scen === 'closeout';
  const c = st.cmd();
  // accessibility: whenever the lip is over (or about to be over) the surfer, they tuck to fit automatically; the
  // player only chooses the line and the speed. A body that still does not fit is what causes a wipeout.
  const lipOver = !RS.air && (TS.covered || (TS.fore && TS.fore.covered && TS.fore.depth > 0.2));
  if (lipOver) { const need = TS.covered ? TS.compNeed : TS.fore.compNeed; c.comp = Math.max(c.comp ?? 0.35, need); c.tube = 1; if (st.m !== 'barrel' && dRel() < 0) c.pump = 1; }
  const end = st.until ? (st.until() || ctl.t > (st.max || 3)) : ctl.t > st.dur;
  if (end) { if (st.done) st.done(); scoreStep(st); ctl.i++; ctl.t = 0; ctl.started = 0; }
  RS.step = st.n; RS.stage = st.st; RS.move = st.m;
  // compression follows the controller at the style's pace; extension speed is the style's "explosiveness"
  const sty = ST(), target = clamp((c.comp ?? 0.35) + sty.comp, 0, 1), ext = target < RS.comp;
  RS.comp += (target - RS.comp) * Math.min(1, dt * 9 / sty.flow * (ext ? sty.extend : 1));
  RS.land = Math.max(0, RS.land - dt * 2.4); RS.impact = Math.max(0, RS.impact - dt * 3.2);
  scoreTrack(st, c, dt);
  return c;
}

// ---------- spray, wake, contact ----------
let emitAcc = 0;
function emitSpray2(dt) {
  if (RS.air) return;
  const R = Math.random, rail = Math.abs(RS.rail), turn = Math.min(1, Math.abs(RS.omega) / 300);
  emitAcc += dt * (RS.v * RS.v * 0.5 + rail * turn * RS.v * 40 + (RS.omega < -300 ? 40 : 0));
  const n = Math.floor(emitAcc); emitAcc -= n;
  const outward = RS.omega >= 0 ? mul3(RS.Y, -1) : RS.Y;   // water is thrown to the outside of the turn
  for (let i = 0; i < n; i++) {
    const tailF = 0.7 + R() * 0.5, at = add3(RS.p, add3(mul3(RS.H, -tailF * RIG_K * 0.45), mul3(outward, 0.15)));
    const pw = (0.6 + RS.v * 0.22) * (0.5 + rail * turn * 1.6) * (0.6 + R() * 0.7);
    const d = nrm3(add3(add3(mul3(outward, 1.1 * (0.3 + turn)), mul3(RS.N, 0.9 + R() * 0.6)), mul3(RS.H, -0.35)));
    wparts.push({ x: at[0], y: at[1] + 0.05, z: at[2], vx: d[0] * pw * 2 + RS.vel[0] * 0.4 + (R() - .5) * .4, vy: d[1] * pw * 2, vz: d[2] * pw * 2 + (R() - .5) * .4,
      life: 0.3 + R() * 0.5 * (0.4 + turn), a: 0, big: R() < 0.1 + turn * 0.3 });
  }
}
function stepParts2(dt) {
  for (const q of wparts) { q.x += q.vx * dt; q.y += q.vy * dt; q.z += q.vz * dt; q.vy -= 9 * dt; q.vx *= 1 - 1.2 * dt; q.vz *= 1 - .8 * dt; q.a += dt; }
  for (let i = wparts.length - 1; i >= 0; i--) if (wparts[i].a > wparts[i].life || wparts[i].y < -0.3) wparts.splice(i, 1);
  if (!RS.air) { const tail = add3(RS.p, mul3(RS.H, -RIG_K * 0.4)); trail.push({ x: tail[0], y: tail[1], z: tail[2], t: tms, v: RS.v / PEEL }); }
  while (trail.length && tms - trail[0].t > 1100) trail.shift();
}
function emitLip2(dt) {
  const R = Math.random;
  for (let i = 0; i < 16 * dt; i++) { const X = Xb + (R() - .7) * LP, S3 = section(X);
    wparts.push({ x: X, y: S3.h + .05, z: 0.1, vx: (R() - .5) * .5, vy: .8 + R() * 1.2, vz: -1.2 - R() * 1.5, life: .45 + R() * .4, a: 0, big: 0 }); }
  const X1 = Xb - LP;
  for (let i = 0; i < 30 * dt; i++) wparts.push({ x: X1 + (R() - .5) * 1.4, y: 0.1, z: H0 * 0.95 + (R() - .3) * .6,
    vx: (R() - .5) * 1, vy: 2.5 + R() * 3.5, vz: 1 + R() * 2, life: 0.45 + R() * .5, a: 0, big: R() < .08 });
}
function drawWake() {
  const p = P[pal];
  for (let i = 0; i < trail.length; i++) {
    const q = trail[i], age = (tms - q.t) / 1100, spread = 0.06 + age * 0.35;
    for (const side of [-1, 1]) {
      const pr = proj(q.x, q.y + 0.02, q.z + side * spread); if (!pr) continue;
      const x = Math.round(pr[0]), y = Math.round(pr[1]); if (x < 0 || y < 0 || x >= W || y >= H) continue;
      if (zbuf[y * W + x] < pr[2] - 0.25) continue;
      if (hsh(i * 3 + (side > 0), Math.floor(tms / 90)) < age * 0.9) continue;
      put(x, y, age < .3 ? p.foam[0] : age < .6 ? p.foam[1] : p.foam[2]);
    }
  }
}
function drawContact() {
  if (RS.air) return;
  for (let a = -1; a <= 1; a += 0.08) for (let b = -0.12; b <= 0.12; b += 0.04) {
    const q = add3(RS.p, add3(mul3(RS.H, a * RIG_K * 0.5), mul3(RS.Y, b * RIG_K)));
    const pr = proj(q[0], q[1] - 0.01, q[2]); if (!pr) continue;
    const x = Math.round(pr[0]), y = Math.round(pr[1] + 1); if (x < 0 || y < 0 || x >= W || y >= H) continue;
    const i = (y * W + x) * 4; buf[i] *= .74; buf[i + 1] *= .78; buf[i + 2] *= .84;
  }
}
function drawParts() {
  const p = P[pal];
  for (const q of wparts) {
    const pr = proj(q.x, q.y, q.z); if (!pr) continue;
    const x = Math.round(pr[0]), y = Math.round(pr[1]); if (x < 0 || y < 0 || x >= W || y >= H) continue;
    if (zbuf[y * W + x] < pr[2] - 0.3) continue;
    const k = q.a / q.life, c = k > .6 ? p.foam[2] : k > .3 ? p.foam[1] : p.foam[0];
    put(x, y, c);
    if (q.big && k < .5 && pr[2] < 10 && pr[2] > 4) { put(x + 1, y, c); put(x, y + 1, p.foam[2]); put(x + 1, y + 1, p.foam[3]); }
  }
}

// ---------- rider drawing: the articulated rig through the scene camera, in the scene's pixel style ----------
const RIG_K = 2.8;                       // world units per rig unit: 1 world unit = 2 ft, so the surfer is ~1.55 m tall in a surf stance (rig 0.9)
const mix = (c, d, t) => [c[0] + (d[0] - c[0]) * t, c[1] + (d[1] - c[1]) * t, c[2] + (d[2] - c[2]) * t];
const tintCache = new Map();
function drawRider(B, pose) {
  const p = P[pal], RR = RAMP[pal], pr = proj(RS.p[0], RS.p[1], RS.p[2]); if (!pr) return;
  const { r, u, f: fw } = CB, ts = rigGoofy() ? -1 : 1;
  // the rig's own frame (th = 0) puts the board's nose on its world Y axis and the rider's facing side on its X axis;
  // map those onto the board's heading and side in the scene
  const toW = q => add3(add3(mul3(B.H, q[1]), mul3(B.Y, q[0])), mul3(B.Z, q[2]));
  const view = q => { const w = toW(q); return [dot3(w, r), -dot3(w, u), dot3(w, fw)]; };
  const c = mul3(fw, -1), toCam = [dot3(c, B.Y), dot3(c, B.H), dot3(c, B.Z)];
  const Spx = Math.max(8, Math.round(cam.F / pr[2] * RIG_K));
  const cv = R1.sprite(pose, { skin: 'skinTan', hair: 'mop', hairCol: 'hairBrown', shortsCol: 'coral' }, Spx, { goofy: rigGoofy() ? 1 : 0, noFx: 1, noShadow: 1, view, toCam });
  const cx = pr[0], cy = pr[1], depth = pr[2], OUT = mix(RR[0], [10, 14, 30], 0.35);
  window.__rpx = [cx, cy];
  const railY = new Int16Array(cv.w).fill(-1);
  for (let y = 0; y < cv.h; y++) for (let x = 0; x < cv.w; x++) if (cv.part[y * cv.w + x] === 'board') railY[x] = y;
  for (let y = 0; y < cv.h; y++) for (let x = 0; x < cv.w; x++) {
    const part = cv.part[y * cv.w + x]; if (!part || part === 'shadow') continue;
    const X = Math.round(cx - cv.ox + x), Y = Math.round(cy - cv.oy + y);
    if (X < 0 || Y < 0 || X >= W || Y >= H) continue;
    if (zbuf[Y * W + X] < depth - 0.8) continue;
    let col;
    if (part === 'ink') col = OUT;
    else {
      const key = pal + part + cv.tone[y * cv.w + x];
      let base = tintCache.get(key);
      if (!base) { const c0 = hex(R1.color(part + ':' + cv.tone[y * cv.w + x], cv.look)), lum = (c0[0] * .3 + c0[1] * .59 + c0[2] * .11) / 255;
        base = mix(mix(c0, RR[3], (1 - lum) * 0.26), RR[6], 0.07); tintCache.set(key, base); }
      col = base;
      const low = y / cv.h; if (low > 0.55 && !RS.air) col = mix(col, RR[9], (low - 0.55) * 0.42);
      if (RS.tube > 0.5) col = mix(col, RR[2], 0.25 * RS.tube);          // in the shade of the lip
    }
    put(X, Y, col.map(Math.round));
  }
  if (!RS.air) for (let x = 0; x < cv.w; x++) {
    const y = railY[x]; if (y < 0) continue;
    const X = Math.round(cx - cv.ox + x), Y = Math.round(cy - cv.oy + y);
    if (X < 0 || Y < 0 || X >= W || Y >= H - 1) continue;
    const h = hsh(x * 7 + Math.floor(tms / 110), 3);
    if (h > 0.4 - Math.abs(RS.rail) * 0.3) put(X, Y, h > 0.75 ? p.foam[0] : p.foam[1]);
    if (h > 0.6) put(X, Y + 1, p.foam[2]);
  }
}

// ---------- camera ----------
// Chase camera: behind, lower and further back than before, aimed down the line at the next sections. It follows the
// general direction of travel, never the board's instantaneous heading, and leans per maneuver. In the barrel it
// descends into the hollow, stays behind the surfer and looks out through the tube; it only goes where the tube is
// open and moves closer to the surfer rather than through water.
let camInit = false;
const camS = { p: [0, 5, 3], t: [8, 1, 0], shake: 0, F: 150, cy: 0.4, tb: 0, tbv: 0, cand: null };
function hollowPoly(X) {
  const S2 = section(X); if (S2.q < 0.08) return null;
  const pts = S2.pts, tip = pts.findIndex(v => v[2] === 4) - 1; if (tip < 0) return null;
  const poly = [];
  for (let i = tip; i < pts.length; i++) { poly.push([pts[i][0], pts[i][1]]); if (pts[i][1] <= 0.001 && pts[i][0] > S2.FT[0]) break; }
  poly.push([S2.tz + 0.05, 0]);           // the curtain down to the water
  return poly;
}
function inPoly(poly, z, y) {
  let c = false; for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const a = poly[i], b = poly[j];
    if (((a[1] > y) !== (b[1] > y)) && (z < (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]) + a[0])) c = !c;
  } return c;
}
function inHollow(p, margin = 0.15) {
  const poly = hollowPoly(p[0]); if (!poly) return false;
  return inPoly(poly, p[2], p[1]) && inPoly(poly, p[2] - margin, p[1]) && inPoly(poly, p[2], p[1] + margin);
}
function lookAt(pos, tgt) {
  const d = nrm3(sub3(tgt, pos));
  cam.x = pos[0]; cam.y = pos[1]; cam.z = pos[2];
  cam.pitch = Math.asin(clamp(-d[1], -1, 1)); cam.yaw = Math.atan2(-d[2], d[0]);
}
// ---------- debug overlay (drawn on a 4x canvas over the screen) ----------
function drawDebug(B) {
  const cv = document.getElementById('dbg'); if (!cv) return;
  const g = cv.getContext('2d'); g.clearRect(0, 0, cv.width, cv.height);
  if (!debugOn) return;
  const K = cv.width / W, mir = waveDir === 'L';
  const P2 = (x, y, z) => { const p = proj(x, y, z); if (!p) return null; return [(mir ? W - p[0] : p[0]) * K, p[1] * K]; };
  const arrow = (from, dirv, len, col, lab) => {
    const a = P2(...from), b = P2(...add3(from, mul3(dirv, len))); if (!a || !b) return;
    g.strokeStyle = col; g.fillStyle = col; g.lineWidth = 3; g.beginPath(); g.moveTo(a[0], a[1]); g.lineTo(b[0], b[1]); g.stroke();
    const ang = Math.atan2(b[1] - a[1], b[0] - a[0]); g.beginPath(); g.moveTo(b[0], b[1]);
    g.lineTo(b[0] - 12 * Math.cos(ang - .4), b[1] - 12 * Math.sin(ang - .4)); g.lineTo(b[0] - 12 * Math.cos(ang + .4), b[1] - 12 * Math.sin(ang + .4)); g.fill();
    if (lab) { g.font = 'bold 13px monospace'; g.fillText(lab, b[0] + 4, b[1] - 4); }
  };
  const o = add3(RS.p, [0, 0.05, 0]);
  arrow(o, T_DL, 3, '#ffffff', 'down line');
  arrow(o, T_SHORE, 2.2, '#5ff0ff', 'shore');
  if (!RS.air) { arrow(o, RS.N, 1.6, '#ff66e0', 'normal'); arrow(o, RS.U, 1.6, '#ffa040', 'up face'); }
  arrow(o, B.H, 2.4, '#ffe14d', 'board');
  arrow(o, nrm3(RS.vel), 1.2 + 1.6 * Math.hypot(...RS.vel) / PEEL, '#5dff6a', 'velocity');
  // pocket and lip line
  const pk = P2(Xb, H0 * 0.95, 0.2); if (pk) { g.strokeStyle = '#ff4040'; g.lineWidth = 3; g.strokeRect(pk[0] - 9, pk[1] - 9, 18, 18); g.fillStyle = '#ff4040'; g.font = 'bold 13px monospace'; g.fillText('POCKET', pk[0] - 26, pk[1] - 14); }
  // barrel hollow at the rider and behind
  for (const dx of [0, -1, -2]) {
    const X = RS.p[0] + dx, poly = hollowPoly(X); if (!poly) continue;
    g.strokeStyle = dx === 0 ? 'rgba(120,255,200,.95)' : 'rgba(120,255,200,.45)'; g.lineWidth = 2; g.beginPath();
    poly.forEach((q, i) => { const p = P2(X, q[1], q[0]); if (!p) return; i ? g.lineTo(p[0], p[1]) : g.moveTo(p[0], p[1]); }); g.closePath(); g.stroke();
  }
  // camera target
  const ct = P2(...camS.t); if (ct) { g.strokeStyle = '#ffffff'; g.lineWidth = 2; g.beginPath(); g.moveTo(ct[0] - 10, ct[1]); g.lineTo(ct[0] + 10, ct[1]); g.moveTo(ct[0], ct[1] - 10); g.lineTo(ct[0], ct[1] + 10); g.stroke(); }
  // text panel
  const side = RS.rail === 0 ? '-' : (RS.rail > 0) === isFS() ? 'toes' : 'heels';
  const lines = [
    `${stance.toUpperCase()} on a ${waveDir === 'R' ? 'RIGHT' : 'LEFT'}: ${isFS() ? 'FRONTSIDE' : 'BACKSIDE'}`,
    `move ${RS.move}  |  ${RS.stage.toUpperCase()}: ${RS.step}`,
    `heading ${RS.phi.toFixed(0)}°  velocity dir ${RS.psi.toFixed(0)}°  slip ${(RS.phi - RS.psi).toFixed(0)}°`,
    `speed ${(RS.v / PEEL).toFixed(2)}x peel  face s ${RS.s.toFixed(2)}  to pocket ${dRel().toFixed(1)}`,
    `rail ${side} ${(Math.abs(RS.rail) * 100).toFixed(0)}%  roll ${RS.roll.toFixed(0)}°  comp ${(RS.comp * 100).toFixed(0)}%`,
    `style ${ST().name}  |  ${KINDS[waveKind].name} ${waveFt} ft  |  ride score ${SC.ride.toFixed(1)}`,
    TS.covered || (TS.fore && TS.fore.covered) ? `TUBE ${TS.cls}: clearance ${(TS.clearance * 0.61).toFixed(2)} m vs body ${(RS.headH * 0.61).toFixed(2)} m, depth ${(TS.depth * 0.61).toFixed(2)} m, exit ${TS.exitOpen ? 'open' : 'CLOSING'}` : 'tube: none',
    `camera tube blend ${(RS.tube * 100).toFixed(0)}%${RS.tube > 0.3 ? (RS.camInHollow ? ' (inside hollow)' : ' (outside)') : ''}  F ${camS.F.toFixed(0)}`,
    RS.air ? `AIR ${RS.airT.toFixed(2)}s` : RS.landQ != null && RS.land > 0 ? `landing ${(RS.landQ * 100).toFixed(0)}%` : '',
  ];
  g.fillStyle = 'rgba(5,12,28,.72)'; g.fillRect(0, cv.height - 162, cv.width, 162);
  g.font = 'bold 14px monospace'; g.fillStyle = '#e8f6ff'; lines.forEach((l, i) => g.fillText(l, 10, cv.height - 144 + i * 17));
  // rail meter
  g.fillStyle = 'rgba(5,12,28,.72)'; g.fillRect(cv.width - 40, 20, 26, 160); g.fillStyle = '#ffe14d';
  const rh = Math.abs(RS.rail) * 150; g.fillRect(cv.width - 36, 175 - rh, 18, rh); g.fillStyle = '#e8f6ff'; g.font = 'bold 12px monospace'; g.fillText('RAIL', cv.width - 44, 196);
  // minimap, top down: X across, Z down
  const mx = 10, my = 10, mw = 170, mh = 110, sx = mw / (30 * SZ), szz = mh / (12 * SZ), X0 = RS.p[0] - 12 * SZ;
  g.fillStyle = 'rgba(5,12,28,.72)'; g.fillRect(mx, my, mw, mh);
  const M = (X, Z) => [mx + (mir ? mw - (X - X0) * sx : (X - X0) * sx), my + mh * 0.3 + Z * szz];
  g.strokeStyle = '#ff4040'; g.beginPath(); let a = M(Xb, -2 * SZ), b2 = M(Xb, 8 * SZ); g.moveTo(...a); g.lineTo(...b2); g.stroke();
  g.strokeStyle = '#5ff0ff'; g.beginPath(); a = M(X0, 0); b2 = M(X0 + 30 * SZ, 0); g.moveTo(...a); g.lineTo(...b2); g.stroke();
  const rp = M(RS.p[0], RS.p[2]), cp = M(camS.p[0], camS.p[2]), tp = M(camS.t[0], camS.t[2]);
  g.fillStyle = '#ffe14d'; g.fillRect(rp[0] - 3, rp[1] - 3, 7, 7); g.fillStyle = '#fff'; g.fillRect(cp[0] - 3, cp[1] - 3, 7, 7);
  g.strokeStyle = '#fff'; g.beginPath(); g.moveTo(...cp); g.lineTo(...tp); g.stroke();
  g.font = '11px monospace'; g.fillText('crest', mx + 4, M(0, 0)[1] - 3); g.fillStyle = '#ff4040'; g.fillText('break', M(Xb, 0)[0] + 3, my + 12);
}

