// ================= BARREL: clearance, eligibility, wipeouts =================
// A tube is judged from the actual space inside it at the surfer's position, not from wave height:
//   clearance = vertical distance from the board to the underside of the lip at the surfer's spot on the face,
//   compared with the surfer's own body heights (the same numbers the drawn pose has):
//     tube stance (knees ~0.35)  ~1.45 m     barrel crouch (0.75) ~1.27 m     deepest crouch (1.0) ~1.15 m
//     backside pig dog, rear knee to the deck: ~0.07 m lower than the deepest frontside crouch
//   depth = how far the lip tip has thrown past the surfer (0 = at the curtain, more = deeper inside)
//   exit  = whether the section ahead is still open (a peeling wave) or already pitching (closing out)
// Classes: open barrel, barrel, tight barrel, cover-up (head dip under the very tip), no room. Every style has the
// same body heights in the tube, so no style fits a smaller barrel.
const TS = { covered: false, clearance: 0, depth: 0, cls: 'open face', compNeed: 0.4, fore: null, exitOpen: true, tubeT: 0, best: '' };
let peelMul = 1, peelT = 0;
function closeoutStart() { peelMul = 3.2; peelT = 1.6; }
function bodyH(c, tube = true) {
  const Pz = 0.035 + 0.44 - 0.27 * c, bend = Math.max(0, c - 0.6) * 1.6 + Math.max(0, c - 0.85) * 6;
  const spz = 1 / Math.hypot(1, 0.12 * bend, 0.5 * bend + 0.05);
  return (Pz + spz * 0.3 + 0.175) * RIG_K;
}
function tubeSpace(X, p) {
  const S2 = section(X); const poly = S2.q >= 0.08 ? hollowPoly(X) : null;
  if (!poly) return { covered: false, clearance: 99, depth: -9, q: S2.q };
  const depth = S2.tz - p[2], covered = depth > 0.05;
  let ceil = 99;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const a = poly[i], b = poly[j]; if ((a[0] - p[2]) * (b[0] - p[2]) > 0 || a[0] === b[0]) continue;
    const y = a[1] + (b[1] - a[1]) * (p[2] - a[0]) / (b[0] - a[0]);
    if (y > p[1] + 0.05 && y < ceil) ceil = y;
  }
  return { covered, clearance: ceil - p[1], depth, q: S2.q, tz: S2.tz };
}
function classify(t) {
  if (!t.covered) return { cls: 'open face', compNeed: 0.4 };
  const fs = isFS(), hT = bodyH(0.35), hB = bodyH(0.75), hM = bodyH(1) - (fs ? 0 : 0.04 * RIG_K);   // backside pig dog sits lowest
  const tall = ST().tube === 'tall' ? 0.35 : 0.55;
  if (t.clearance >= hT * 1.05) return { cls: 'open barrel', compNeed: tall };
  if (t.clearance >= hB) return { cls: 'barrel', compNeed: 0.75 };
  if (t.clearance >= hM * 1.02) return { cls: 'tight barrel', compNeed: 1 };
  if (t.clearance >= hM * 0.7 && t.depth < 0.55) return { cls: 'cover-up', compNeed: 1 };
  return { cls: 'no room', compNeed: 1 };
}
// the line through the tube: lower on the face there is more room under the lip but less of it over you; the surfer
// (and the AI) picks the height on the face that gives the best tube the section allows at the depth they want
let lineS = 0.5, lineT = 0;
function tubeLineS() { return lineS; }
function pickLine() {
  let best = lineS, bs = -1e9; const save = Xb; Xb += PEEL * 0.25;
  for (let s = 0.3; s <= 0.72; s += 0.06) {
    const F = faceFrame(RS.X, s), t = tubeSpace(RS.X, F.p), k = classify(t); if (!t.covered) continue;
    const sc = rankCls(k.cls) * 2 - Math.abs(t.depth - tubeDepthTarget(k.cls)) - Math.abs(s - RS.s) * 0.5;
    if (sc > bs) { bs = sc; best = s; }
  }
  Xb = save; return best;
}
function tubeHold() { if (ctl.force) return 3; return { 'open barrel': 2.6, 'barrel': 2.2, 'tight barrel': 1.6, 'cover-up': 0.6 }[TS.cls] || 0.3; }
function tubeDepthTarget(cls = TS.cls) { if (ctl.force) return 1.0; return { 'open barrel': 1.5, 'barrel': 1.15, 'tight barrel': 0.85, 'cover-up': 0.3 }[cls] || 0.3; }
function updateTube(dt) {
  if (RS.air || RS.wipe) { TS.covered = false; return; }
  const t = tubeSpace(RS.X, RS.p), k = classify(t);
  Object.assign(TS, t, k);
  // exit: is the wave still peeling ahead of the surfer, or is the whole section going at once?
  TS.exitOpen = section(RS.X + 2.5 * SZ).q < 0.35;
  if (TS.covered) { TS.tubeT += dt; TS.outT = 0; } else { TS.tubeT = Math.max(0, TS.tubeT - dt * 2); TS.outT = (TS.outT || 0) + dt; }
  // forecast ~0.6 s ahead: where the surfer will be on this line, and how far the lip will have thrown by then
  const save = Xb, ahead = 0.6, Xf = RS.X + RS.v * Math.cos(RS.psi * DEG) * ahead; Xb += PEEL * peelMul * ahead;
  const f = tubeSpace(Xf, faceFrame(Xf, clamp(RS.s, 0, 1)).p); Xb = save;
  TS.fore = Object.assign(f, classify(f));
  // the lip lands on you if your body is taller than the space, past the very tip of the lip
  lineT -= dt; if (lineT <= 0 && RS.move === 'barrel') { lineS += (pickLine() - lineS) * 0.5; lineT = 0.12; }
  // the lip lands on you if your body is taller than the space and you are under it (a head dip right at the
  // curtain is a cover-up: the tip brushes past)
  if (TS.covered && TS.depth > 0.55 && RS.headH > TS.clearance + 0.06) wipeout(TS.exitOpen && peelMul === 1 ? 'lip contact' : 'closeout');
  else if (TS.covered && !TS.exitOpen && TS.depth > 0.9 && peelMul > 1) wipeout('closeout');
}
function wipeout(reason) {
  if (RS.wipe) return;
  RS.wipe = 0.001; RS.wipeWhy = reason; TS.best = reason;
  toastPush(reason.toUpperCase(), null, '#FF8A7A');
  const R = Math.random;
  for (let i = 0; i < 140; i++) wparts.push({ x: RS.p[0] + (R() - .5) * 1.5, y: RS.p[1] + R() * 0.5, z: RS.p[2] + (R() - .3) * 1.2,
    vx: (R() - .3) * 2, vy: 1 + R() * 4, vz: 0.5 + R() * 2.5, life: 0.5 + R() * 0.9, a: 0, big: R() < 0.25 });
  if (navigator.vibrate) navigator.vibrate([30, 40, 60]);
}
function stepWipe(dt) {
  RS.wipe += dt;
  // the lip carries surfer and board shoreward and down into the foam; the board tumbles
  RS.p = [RS.p[0] + PEEL * 0.6 * dt, Math.max(-0.4, RS.p[1] - 1.8 * dt), RS.p[2] + 2.2 * dt];
  RS.roll += 420 * dt; RS.pitch = 35 * Math.sin(RS.wipe * 9); RS.comp = 0.4; RS.land = 0;
  if (RS.wipe > 2.1) { peelMul = 1; resetRider(); }
}

// ================= SCORING: what the surfer actually did =================
// Each scored move is judged from the physics while it happened, on the same ideas judges use: commitment (speed,
// rail, compression), radical turns in the critical part of the wave (rotation, near the lip, release), flow between
// moves, and barrels by time covered, depth and making the exit.
const SC = { cur: {}, ride: 0, toasts: [] };
function scoreTrack(st, c, dt) {
  const k = st.m + ':' + st.n, m = SC.cur[k] = SC.cur[k] || { rail: 0, comp: 0, rate: 0, sMax: 0, sMin: 1, rot: 0, v: 0, t: 0, air: 0, tube: 0, depth: 0, cls: '' };
  m.rail = Math.max(m.rail, Math.abs(RS.rail)); m.comp = Math.max(m.comp, RS.comp - ST().comp); m.rate = Math.max(m.rate, Math.abs(RS.psiRate || 0));   // compression is judged without the style's resting crouch, so no style scores higher
  m.sMax = Math.max(m.sMax, RS.s); m.sMin = Math.min(m.sMin, RS.s); m.rot += Math.abs(RS.omega) * dt; m.v = Math.max(m.v, RS.v / PEEL); m.t += dt;
  if (RS.air) m.air += dt;
  if (TS.covered) { m.tube += dt; m.depth = Math.max(m.depth, TS.depth); if (!m.cls || rankCls(TS.cls) > rankCls(m.cls)) m.cls = TS.cls; }
}
const rankCls = c => ({ 'cover-up': 1, 'tight barrel': 2, 'barrel': 3, 'open barrel': 4 })[c] || 0;
function scoreStep(st) {
  const k = st.m + ':' + st.n, m = SC.cur[k]; delete SC.cur[k]; if (!m || RS.wipe) return;
  const c01 = v => clamp(v, 0, 1); let name = null, sc = 0;
  if (st.n === 'bottom turn') { name = 'BOTTOM TURN'; sc = 10 * (0.3 * c01(m.rail) + 0.25 * c01(m.comp) + 0.25 * c01(m.sMax / 0.85) + 0.2 * c01(m.v / 1.25)); }
  if (st.n === 'snap') { name = 'SNAP'; sc = 10 * (0.35 * c01(m.rot / 115) + 0.25 * c01(1 - m.sMin / 0.15) + 0.2 * c01(m.v / 1.0) + 0.2 * c01(m.rate / 400)); }
  if (st.n === 'power carve') { name = 'POWER CARVE'; sc = 10 * (0.35 * c01(m.rot / 140) + 0.35 * c01(m.rail) + 0.3 * c01(m.comp)); }
  if (st.n === 'rebound off the foam') { name = 'ROUNDHOUSE'; sc = 10 * (0.4 * c01(m.rot / 150) + 0.3 * c01(m.rail) + 0.3 * c01(m.comp)); }
  if (st.n === 'straight air') { name = 'STRAIGHT AIR'; sc = 10 * (0.6 * c01(m.air / 1.0) + 0.4 * c01(RS.landQ ?? 0)); }
  if (st.n === 'race for the exit') {
    const tm = SC.tubeAcc || { tube: 0, depth: 0, cls: '' };
    const all = { tube: tm.tube + m.tube, depth: Math.max(tm.depth, m.depth), cls: rankCls(m.cls) > rankCls(tm.cls) ? m.cls : tm.cls };
    SC.tubeAcc = null;
    if (all.tube > 0.15 && all.cls) { name = all.cls.toUpperCase(); sc = 10 * (0.45 * c01(all.tube / 2.6) + 0.35 * c01(all.depth / 1.6) + 0.2) * (all.cls === 'cover-up' ? 0.5 : 1); RS.exitFlash = 1; RS.spit = all.depth > 1.0 ? 1 : 0; }
  }
  if (st.n === 'in the barrel') { SC.tubeAcc = { tube: m.tube, depth: m.depth, cls: m.cls }; }
  if (name) { sc = Math.round(sc * 10) / 10; SC.ride += sc; toastPush(name, sc); }
}
function toastPush(s, sc, col) { SC.toasts.push({ s, sc, t: 0, col: col || '#FCD265' }); if (SC.toasts.length > 3) SC.toasts.shift(); }

// ================= CAMERA =================
// Chase: behind, lower and further back, aimed down the line at the next sections; follows the general direction of
// travel, not the board's instantaneous heading; leans per maneuver.
// Barrel: a spring-driven blend (settles in ~0.35 s) that starts from the forecast, before the surfer is covered.
// Inside, the camera searches the open hollow behind the surfer for the best spot: as far back and as high in the
// upper interior as the tube allows, with clear sight lines to the surfer's head and board, never inside water, and
// close to where it was (no hunting). It widens the field of view when the space gets tight, and on the exit it
// eases back out and up while the view opens and the light comes back.
function underside(X, z) {   // lip underside height above a cross-wave position, or null
  const poly = hollowPoly(X); if (!poly) return null;
  let ceil = null;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const a = poly[i], b = poly[j]; if ((a[0] - z) * (b[0] - z) > 0 || a[0] === b[0]) continue;
    const y = a[1] + (b[1] - a[1]) * (z - a[0]) / (b[0] - a[0]); if (y > 0.2 && (ceil === null || y > ceil)) ceil = y;
  }
  return ceil;
}
function clearLine(a, b, mg = 0.02) {
  for (let i = 1; i < 8; i++) {
    const t = i / 8, q = [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
    const S2 = section(q[0]);
    if (S2.q < 0.08 || q[2] > S2.tz) {   // no lip here: only the face below matters
      const s = (q[2] - S2.FT[0]) / (S2.fw - S2.FT[0]); if (s >= 0 && s <= 1 && q[1] < S2.FT[1] * (1 - s) * (1 - s)) return false; continue;
    }
    if (!inHollow(q, mg)) return false;
  }
  return true;
}
function tubeCam(P0) {
  const head = [P0[0], P0[1] + RS.headH * 0.85, P0[2]], board = [P0[0] + 0.4, P0[1] + 0.1, P0[2]];
  let best = null, bs = -1e9;
  for (let back = 3.6; back >= 0.5; back -= 0.3) for (const hf of [0.82, 0.72, 0.62, 0.5]) for (const dz of [0, -0.25, -0.5, 0.25]) {
    const X = P0[0] - back, z = P0[2] + dz, ceil = underside(X, z); if (ceil === null) continue;
    const S2 = section(X), s = (z - S2.FT[0]) / (S2.fw - S2.FT[0]), floor = s >= 0 && s <= 1 ? S2.FT[1] * (1 - s) * (1 - s) : 0;
    if (ceil - floor < 0.6) continue;
    const q = [X, floor + (ceil - floor) * hf, z];
    const hip = [P0[0], P0[1] + RS.headH * 0.45, P0[2]];
    if (!inHollow(q, 0.14) || !clearLine(q, head, 0.12) || !clearLine(q, hip, 0.12) || !clearLine(q, board, 0.08)) continue;
    let sc = back * 1.0 + hf * 0.9 - (dz > 0 ? dz * 1.6 : -dz * 0.3);
    // stay close to the last chosen spot (relative to the surfer) so the camera does not hunt
    if (camS.candBack != null) sc -= Math.hypot(back - camS.candBack, q[1] - P0[1] - camS.candDy, q[2] - P0[2] - camS.candDz) * 0.8;
    if (sc > bs) { bs = sc; best = q; }
  }
  return best;
}
function camera3(dt) {
  const sz = SZ, P0 = RS.p, along = Math.max(0.25, Math.cos(RS.psi * DEG));
  let dist = 10.6 * sz, hgt = 4.5 * sz, side = 4.4 * sz, ahead = 4.5 * sz * (0.5 + 0.5 * along), aimY = 0.3 * H0;
  dist += clamp((RS.v / PEEL - 1.05) * 3.5, 0, 2.2) * sz;
  if (RS.step === 'bottom turn' || RS.step.startsWith('drop')) { hgt -= 0.7 * sz; aimY += 0.25 * H0; }
  if (RS.air) { dist += 2.2 * sz; hgt += 0.8 * sz; aimY += 0.3 * H0; }
  if (RS.wipe) { dist += 1.5 * sz; hgt += 1.2 * sz; }
  let pos = [P0[0] - dist, hgt + P0[1] * 0.3, P0[2] * 0.45 + side];
  let tgt = [P0[0] + ahead, aimY + P0[1] * 0.35, P0[2] * 0.55 - 0.6 * sz];
  if (RS.wipe) { pos[0] = camS.p[0] + PEEL * 0.4 * dt; tgt[0] = camS.t[0] + PEEL * 0.4 * dt; }
  // barrel blend: spring toward 1 when covered (or about to be) in a tube that fits; toward 0 otherwise
  // the tube camera stays until the camera itself is out from under the lip (not just the surfer)
  const Sc = section(camS.p[0]), camInside = camS.want && camS.tb > 0.6 && Sc.q >= 0.08 && Sc.tz > camS.p[2] - 0.3;
  const want = !RS.wipe && (camInside || (TS.covered && TS.cls !== 'no room') || (!TS.covered && (TS.fore && TS.fore.covered && TS.fore.cls !== 'no room' && RS.move === 'barrel' && RS.stage !== 'ride'))) ? 1 : 0;
  // leaving the tube: the camera goes out of the mouth with the surfer (forward), then up and back to the chase
  // spot once the section behind has had time to land; it never backs out through the lip
  if (!want && camS.want) { camS.exitClamp = 1; camS.exitX = camS.p[0]; }
  camS.want = want; camS.exitClamp = Math.max(0, (camS.exitClamp || 0) - dt / 1.8);
  // after the exit the camera first rises clear of the lip where it came out, then drifts back to the chase spot
  if (camS.exitClamp > 0) { const k = sstep(Math.min(1, camS.exitClamp * 1.6)), hX = section(camS.exitX).h;
    camS.exitX += RS.v * dt; pos[0] = lerp(pos[0], Math.max(pos[0], camS.exitX), k); pos[1] = lerp(pos[1], Math.max(pos[1], hX * 1.2), k); }
  const w = want ? 9 : 4.5;                          // in quickly, out a little slower (the release out of the tube)
  camS.tbv += (-2 * w * camS.tbv - w * w * (camS.tb - want)) * dt; camS.tb = clamp(camS.tb + camS.tbv * dt, 0, 1);
  const b = sstep(camS.tb); RS.tube = b;
  let F = 150, cy = 0.40;
  if (b > 0.001) {
    camS.searchT = (camS.searchT || 0) - dt;
    // the surfer is coming out: follow them through the mouth by closing up behind them (no new search)
    const leaving = !TS.covered && camS.candBack != null;
    if (leaving) { camS.candBack = Math.max(1.3, camS.candBack - 4 * dt); camS.candDz += (0 - camS.candDz) * Math.min(1, 4 * dt); }
    const q = !leaving && camS.searchT <= 0 ? (camS.searchT = 0.09, tubeCam(P0)) : null;
    if (q) { camS.cand = q; camS.candBack = P0[0] - q[0]; camS.candDy = q[1] - P0[1]; camS.candDz = q[2] - P0[2]; }
    // between searches keep the chosen offset relative to the surfer; if that spot has filled with water (the section
    // behind collapsing) or nothing qualified, fall back to a spot just behind the surfer under the lip at their position
    let tp = camS.candBack != null ? [P0[0] - camS.candBack, P0[1] + camS.candDy, P0[2] + camS.candDz] : null;
    if (!tp || (TS.covered && !inHollow(tp, 0.08) && !leaving)) {
      const ceil = underside(P0[0], P0[2]); tp = [P0[0] - 0.5, P0[1] + ((ceil ?? P0[1] + 2) - P0[1]) * 0.55, P0[2]];
      if (!q) { camS.candBack = 0.5; camS.candDy = tp[1] - P0[1]; camS.candDz = 0; camS.searchT = 0; }
    }
    const tt = [P0[0] + 9, P0[1] + 0.7, P0[2] - 0.2];
    // one fluid curve in: from the chase spot, through the open side of the tube next to the surfer (where the lip
    // has only just thrown, so there is a gap under it), then back to the spot behind the surfer. Never through the
    // curtain behind, where the section has already closed.
    const S0 = section(P0[0] + 0.3), ceil0 = underside(P0[0] + 0.3, P0[2]) ?? (P0[1] + 2);
    const door = camS.want ? [P0[0] + 0.3, P0[1] + (ceil0 - P0[1]) * 0.55, Math.max(P0[2] + 0.4, S0.tz + 0.5)]
      : [camS.exitX ?? P0[0] - 1, section(camS.exitX ?? P0[0]).h * 1.2, P0[2] + 0.8];      // up from where it came out
    const u = 1 - b; pos = [0, 1, 2].map(i => u * u * pos[i] + 2 * u * b * door[i] + b * b * tp[i]);
    tgt = [lerp(tgt[0], tt[0], b), lerp(tgt[1], tt[1], b), lerp(tgt[2], tt[2], b)];
    const back = camS.candBack || 2;
    F = lerp(150, clamp(64 + back * 9, 66, 96), b); cy = lerp(0.40, 0.5, b);
    RS.camInHollow = inHollow(camS.p, 0);
  } else { RS.camInHollow = false; camS.cand = null; camS.candBack = null; }
  // never closer to the surfer than a body length or so (the camera must not pass through them)
  { const hd = [P0[0], P0[1] + 0.9, P0[2]], dv = sub3(pos, hd), L = Math.hypot(...dv), mn = lerp(2.9, 1.5, b);
    if (L < mn) pos = add3(hd, mul3(L > 1e-3 ? dv : [-1, 0.3, 0], mn / Math.max(L, 1e-3))); }
  // the exit: the view opens a little wider for a moment
  if (RS.exitFlash > 0) F *= 1 - 0.12 * Math.sin(Math.min(1, 1 - RS.exitFlash) * Math.PI);
  if (!camInit) { camS.p = pos; camS.t = tgt; camS.F = F; camInit = true; }
  const fast = 1 - Math.exp(-dt * (9 + b * 10)), slow = 1 - Math.exp(-dt * (3 + b * 12)), side2 = 1 - Math.exp(-dt * (2.2 + b * 12));
  camS.p = [camS.p[0] + (pos[0] - camS.p[0]) * fast, camS.p[1] + (pos[1] - camS.p[1]) * slow, camS.p[2] + (pos[2] - camS.p[2]) * side2];
  const et = 1 - Math.exp(-dt * (4 + b * 8));
  camS.t = [camS.t[0] + (tgt[0] - camS.t[0]) * Math.max(et, fast * 0.6), camS.t[1] + (tgt[1] - camS.t[1]) * et, camS.t[2] + (tgt[2] - camS.t[2]) * et];
  camS.F += (F - camS.F) * (1 - Math.exp(-dt * 8));
  { const hd = [P0[0], P0[1] + 0.9, P0[2]], dv = sub3(camS.p, hd), L = Math.hypot(...dv), mn = lerp(2.2, 1.4, RS.tube);
    if (L < mn) camS.p = add3(hd, mul3(L > 1e-3 ? dv : [-1, 0.3, 0], mn / Math.max(L, 1e-3))); }
  // impact after a powerful turn (not in the tube): a short kick of the aim, scaled by the turn's power
  const sh = RS.impact * RS.impact * 0.22 * sz * (1 - b), R = Math.sin(tms * 0.09), R2 = Math.cos(tms * 0.13);
  lookAt(camS.p, [camS.t[0], camS.t[1] + sh * R, camS.t[2] + sh * R2]);
  cam.F = camS.F; cam.cy = H * cy;
  camBasis();
}

// ================= FRAME =================
let last = 0;
function frame3(t) {
  let dt = Math.min(50, t - (last || t)) / 1000; last = t;
  dt *= timeScale;
  let c = { omega: 0 };
  if (playing && dt > 0) {
    const n = Math.ceil(dt / 0.008), h = dt / n;
    for (let i = 0; i < n; i++) {
      if (RS.wipe) stepWipe(h); else { c = control(h); physics(h, c); updateTube(h); }
      if (peelT > 0) { peelT -= h; if (peelT <= 0) peelMul = 1; }
      Xb += PEEL * peelMul * h;
    }
    if (dRel() < -0.95 * LP && !RS.wipe) wipeout(peelMul > 1 ? 'closeout' : 'caught inside');
    tms += dt * 1000; flowT += dt * 1.5 * Math.sqrt(H0 / 3); propT += dt * 0.6; FWC.clear();
    RS.exitFlash = Math.max(0, (RS.exitFlash || 0) - dt * 1.6);
  } else { const st = stepsNow()[Math.min(ctl.i, stepsNow().length - 1)]; c = st.cmd(); }
  if (RS.wipe) c = { comp: 0.4, armsUp: 0.25 };
  if (RS.impact > 0.95 && navigator.vibrate) navigator.vibrate(Math.round(20 + 40 * RS.impact));
  rider.X = RS.p[0]; rider.y = RS.p[1]; rider.z = RS.p[2]; rider.s = RS.s; rider.air = RS.air;
  const B = boardFrame(), pose = buildPose(B, c, dt || 0.016);
  camera3(dt || 0.016);
  if (playing && dt > 0) {
    if (!RS.wipe) emitSpray2(dt); emitLip2(dt); stepParts2(dt);
    if (RS.spit > 0) { emitSpit(); RS.spit = 0; }
  }
  drawSky(); drawWave(); drawContact(); drawWake();
  if (!RS.wipe || RS.wipe < 0.55) drawRider(B, pose);
  drawParts();
  // light: the tube is in the lip's shadow; coming out, the light comes back with a brief lift
  const dk = RS.tube * 0.2 * clamp(TS.depth / 1.2, 0.3, 1), lift = (RS.exitFlash || 0) * 0.16;
  if (dk > 0.01 || lift > 0.01) for (let i = 0; i < buf.length; i += 4) {
    buf[i] = buf[i] * (1 - dk) + (255 - buf[i]) * lift; buf[i + 1] = buf[i + 1] * (1 - dk * 0.8) + (255 - buf[i + 1]) * lift; buf[i + 2] = buf[i + 2] * (1 - dk * 0.6) + (255 - buf[i + 2]) * lift;
  }
  if (waveDir === 'L') for (let y = 0; y < H; y++) for (let x = 0; x < W / 2; x++) {
    const a = (y * W + x) * 4, b2 = (y * W + W - 1 - x) * 4;
    for (let k = 0; k < 4; k++) { const tmp = buf[a + k]; buf[a + k] = buf[b2 + k]; buf[b2 + k] = tmp; }
  }
  const cv = document.getElementById('scr'), x = cv.getContext('2d');
  x.putImageData(new ImageData(buf, W, H), 0, 0);
  drawDebug(B);
  drawToasts(dt);
  window.__frameN = (window.__frameN || 0) + 1;
  requestAnimationFrame(frame3);
}
function emitSpit() {
  // spit: the tube's compressed air blows spray out of the opening behind the surfer as they come out
  const R = Math.random, X = RS.p[0] - 1.2;
  for (let i = 0; i < 90; i++) wparts.push({ x: X - R() * 1.5, y: RS.p[1] + 0.5 + R() * 1.2, z: RS.p[2] + (R() - .5) * 0.8,
    vx: PEEL * (1.4 + R()), vy: 0.5 + R() * 1.5, vz: (R() - .5) * 1.5, life: 0.5 + R() * 0.6, a: 0, big: R() < 0.3 });
}
function drawToasts(dt) {
  const cv = document.getElementById('dbg'); if (!cv) return; const g = cv.getContext('2d');
  let y = 70;
  for (const q of SC.toasts) {
    q.t += dt; const a = clamp(1.8 - q.t / 1.1, 0, 1); if (a <= 0) continue;
    g.globalAlpha = a; g.textAlign = 'center'; g.font = 'bold 30px Silkscreen, monospace';
    const s = q.sc != null ? `${q.s}  ${q.sc.toFixed(1)}` : q.s;
    g.fillStyle = '#0B2448'; g.fillText(s, cv.width / 2 + 3, y + 3); g.fillStyle = q.col; g.fillText(s, cv.width / 2, y); y += 38;
  }
  g.globalAlpha = 1; g.textAlign = 'left';
  SC.toasts = SC.toasts.filter(q => q.t < 2);
}
