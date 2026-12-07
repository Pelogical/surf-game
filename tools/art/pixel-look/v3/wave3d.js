
// ---------------------------------------------------------------------------------------------
// SURF.EXE wave v3: a procedural 3D wave built from connected cross-sections, rendered to the
// 130 x 282 pixel grid. World axes: X = down the line, Y = up, Z = shoreward.
// Four separate motions: the wave travels shoreward (flat-water texture drifts offshore relative
// to the camera, which rides with the wave), the break peels along +X, water circulates through
// each cross-section (texture advects up the face, over the crest and out along the lip), and
// the surfer runs along +X just ahead of the breaking point.
// ---------------------------------------------------------------------------------------------
const H0 = 3.0;            // wave height in the pocket (world units ~ metres)
const LP = 4.2;            // distance (along X) a section takes to go from pitching to impact
const PEEL = 7.5;          // peel speed, units per second
let Xb = 0;                // breaking point: where the lip starts to pitch right now
const sstep = t => t <= 0 ? 0 : t >= 1 ? 1 : t * t * (3 - 2 * t);

// lifecycle phase of the cross-section at X. <0 ahead (swell, shoulder, steepening), 0 pocket,
// 0..1 lip pitching over the trough, 1 impact, >1 whitewater and dissipation.
const phase = X => Math.min(0.96, (Xb - X) / LP);   // capped: whitewater behind is not shown on this camera

// one cross-section: list of [z, y, region, w] where w is distance along the curve from the lip
// tip (water flows toward the tip on both sides). Regions: 0 flat 1 back 2 face 3 crest/lip top
// 4 lip underside / barrel 5 foam
function section(X) {
  const ph = phase(X), out = [];
  let h, fw, q = 0, foam = 0;
  if (ph < 0) { h = H0 * (0.3 + 0.7 * Math.exp(ph * 0.22)); fw = h * (0.85 + 1.9 * (1 - Math.exp(ph * 0.3))); }
  else if (ph <= 1) { h = H0; fw = h * 0.85; q = ph; }
  else { h = H0 * (0.55 * Math.exp(-(ph - 1) * 0.55) + 0.12); fw = H0 * 0.85; q = 1; foam = 1; }
  // lip tip: pitches shoreward, then falls to the trough by impact
  const tz = H0 * 1.0 * sstep(Math.min(1, q * 1.5)), ty = foam ? 0 : h * (1 - q * q);
  const crest = [0, h];
  const FT = [0.12 * h, 0.78 * h];                                  // top of the open face under the lip
  const P = [];
  const add = (z, y, r) => P.push([z, y, r]);
  // offshore back of the wave
  add(-40 * H0, 0, 0); add(-10 * H0, 0, 0); add(-2.4 * h, 0, 1); add(-1.3 * h, 0.35 * h, 1); add(-0.55 * h, 0.82 * h, 1);
  if (!foam) {
    add(crest[0], crest[1], 3);
    // outer lip surface: quadratic curve from the crest out to the tip
    for (let i = 1; i <= 6; i++) { const t = i / 6, a = (1 - t) * (1 - t), b = 2 * (1 - t) * t, c = t * t;
      add(a * crest[0] + b * tz * 0.85 + c * tz, a * crest[1] + b * (h * 1.08) + c * ty, 3); }
    // underside of the lip back to the face (the barrel ceiling)
    for (let i = 1; i <= 5; i++) { const t = i / 5, a = (1 - t) * (1 - t), b = 2 * (1 - t) * t, c = t * t;
      add(a * tz + b * (tz * 0.55 + FT[0] * 0.45) + c * FT[0], a * ty + b * (ty * 0.2 + FT[1] * 0.75) + c * FT[1], q > 0.02 ? 4 : 2); }
    // open face: steep at the top, flattening into the trough
    for (let i = 1; i <= 9; i++) { const s = i / 9; add(FT[0] + (fw - FT[0]) * s, FT[1] * (1 - s) * (1 - s), 2); }
  } else {
    // broken: a rolling foam mound that surges shoreward and flattens out
    const surge = (ph - 1) * 1.4 * H0;
    add(0, h, 5);
    for (let i = 1; i <= 8; i++) { const s = i / 8; add(tz * 0.6 + (surge + fw) * s, h * (1 - s * s) + 0.25 * H0 * Math.sin(s * 3.1) * Math.exp(-(ph - 1)), 5); }
  }
  add((foam ? (ph - 1) * 1.4 * H0 + fw : fw) + 2.5 * H0, 0, 0); add(fw + 12 * H0, 0, 0); add(fw + 45 * H0, 0, 0);
  // distance along the curve from the lip tip
  let tipI = P.findIndex(v => v[2] === 3) + 6; if (foam || tipI < 6) tipI = P.findIndex(v => v[2] === 5);
  const w = new Array(P.length).fill(0);
  for (let i = tipI + 1; i < P.length; i++) w[i] = w[i - 1] + Math.hypot(P[i][0] - P[i - 1][0], P[i][1] - P[i - 1][1]);
  for (let i = tipI - 1; i >= 0; i--) w[i] = w[i + 1] + Math.hypot(P[i][0] - P[i + 1][0], P[i][1] - P[i + 1][1]);
  for (let i = 0; i < P.length; i++) out.push([P[i][0], P[i][1], P[i][2], w[i]]);
  return { pts: out, ph, h, fw, q, tz, ty, FT, foam };
}

// ---------- camera ----------
const cam = { x: 0, y: 4.6, z: 2, yaw: 0.36, pitch: 0.3, F: 170, cx: W / 2, cy: H * 0.40 };
let CB;
function camBasis() {
  const { yaw: p2, pitch: t } = cam, ct = Math.cos(t), st = Math.sin(t), cp = Math.cos(p2), sp = Math.sin(p2);
  // forward looks down the line (+X), turned a little toward the wave wall (offshore, -Z) and down
  const f = [ct * cp, -st, -ct * sp], r = [-sp, 0, -cp], u = [st * cp, ct, -st * sp];
  CB = { f, r, u };
}
function proj(x, y, z) {
  const dx = x - cam.x, dy = y - cam.y, dz = z - cam.z, { f, r, u } = CB;
  const zc = dx * f[0] + dy * f[1] + dz * f[2];
  if (zc < 0.2) return null;
  return [cam.cx + cam.F * (dx * r[0] + dy * r[1] + dz * r[2]) / zc, cam.cy - cam.F * (dx * u[0] + dy * u[1] + dz * u[2]) / zc, zc];
}

// ---------- raster ----------
const zbuf = new Float32Array(W * H), rbuf = new Uint8Array(W * H);
let flowT = 0, surgeT = 0, propT = 0;
function shadeFrag(px, py, reg, X, w, z, y, light, ph) {
  const p = P[pal];
  if (reg === 0) {                                                  // open water, drifting offshore as the wave moves in
    const zz = z - propT, row = Math.floor(zz * 1.6), d = hsh(Math.floor(X * 2.2 + row * 3.1), row);
    const far = Math.min(2, Math.floor(Math.hypot(X - cam.x, z - cam.z) / 22));
    const base = z > 0 ? p.flat[2 - far] : p.sea[2 - far];
    return (zz * 1.6 - row < .18 && d > .82) ? p.dash[1] : base;
  }
  if (reg === 5) {                                                  // whitewater: clean clusters surging shoreward
    const n = hsh(Math.floor(X * 3), Math.floor((z - surgeT) * 3)) * .65 + hsh(Math.floor(X * 6), Math.floor((z - surgeT) * 6)) * .45;
    return n > .72 ? p.foam[0] : n > .45 ? p.foam[1] : p.foam[2];
  }
  // water surfaces: tone from light + height, streaks advect toward the lip tip (up the face, over the crest)
  let idx = Math.round(light * 4.2 + (y / H0) * 1.6 + 0.3);
  if (reg === 4) idx = Math.round(light * 1.5 + (y / H0) * 0.8);    // barrel ceiling stays dark
  if (reg === 1) return light > .55 ? p.sea[1] : p.sea[0];        // back of the wave, offshore side
  if (reg === 3 && ph > 0.02) idx = Math.max(idx, 5);                // thrown lip: thin, lit, see-through water
  idx = Math.max(0, Math.min(6, idx));
  const laneF = X * 7, lane = Math.floor(laneF), thin = laneF - lane < 0.34, segL = 0.5 + y * 0.12;
  const s = hsh(lane, Math.floor((w + flowT) / segL));
  const fr = ((w + flowT) / segL) % 1;
  let c = p.face[idx];
  if ((reg === 2 || reg === 3) && thin && s > .62 && fr < .75) c = p.face[Math.min(6, idx + 2)];
  if (reg === 2 && thin && s < .08) c = p.face[Math.max(0, idx - 1)];
  // feathering white along the top of the lip once it starts to throw
  if (reg === 3 && ph > -0.5 && w < 0.25 + 0.5 * Math.max(0, ph) + 0.25 * Math.max(0, ph + .5)) c = p.foam[s > .5 ? 0 : 1];
  else if (reg === 3 && ph > 0.02 && thin && s > .5) c = p.foam[2];
  return c;
}
function tri(a, b, c) {
  // a,b,c: [sx, sy, zc, X, w, z, y, reg, light, ph]
  const minX = Math.max(0, Math.floor(Math.min(a[0], b[0], c[0]))), maxX = Math.min(W - 1, Math.ceil(Math.max(a[0], b[0], c[0])));
  const minY = Math.max(0, Math.floor(Math.min(a[1], b[1], c[1]))), maxY = Math.min(H - 1, Math.ceil(Math.max(a[1], b[1], c[1])));
  const den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1]);
  if (Math.abs(den) < 1e-6) return;
  for (let y = minY; y <= maxY; y++) for (let x = minX; x <= maxX; x++) {
    const px = x + .5, py = y + .5;
    const l1 = ((b[1] - c[1]) * (px - c[0]) + (c[0] - b[0]) * (py - c[1])) / den;
    const l2 = ((c[1] - a[1]) * (px - c[0]) + (a[0] - c[0]) * (py - c[1])) / den;
    const l3 = 1 - l1 - l2;
    if (l1 < -1e-4 || l2 < -1e-4 || l3 < -1e-4) continue;
    // perspective-correct weights
    const i1 = l1 / a[2], i2 = l2 / b[2], i3 = l3 / c[2], iz = i1 + i2 + i3;
    const zc = 1 / iz, k = y * W + x;
    if (zc >= zbuf[k]) continue;
    zbuf[k] = zc;
    const m = (j) => (a[j] * i1 + b[j] * i2 + c[j] * i3) * zc;
    const reg = a[7];
    rbuf[k] = reg;
    put(x, y, shadeFrag(px, py, reg, m(3), m(4), m(5), m(6), a[8], a[9]));
  }
}
const LIGHT = (() => { const v = [-0.25, 0.75, 0.6], l = Math.hypot(...v); return v.map(q => q / l); })();
function drawWave() {
  zbuf.fill(1e9); rbuf.fill(255);
  // slices from just in front of the camera to far down the line, denser up close
  const xs = []; for (let i = 0; i < 78; i++) xs.push(cam.x + 0.6 + 0.055 * Math.pow(i, 1.72));
  let prev = null;
  for (const X of xs) {
    const S2 = section(X);
    const row = S2.pts.map(v => { const pr = proj(X, v[1], v[0]); return pr ? [pr[0], pr[1], pr[2], X, v[3], v[0], v[1], v[2], 0, S2.ph] : null; });
    row.wpos = S2.pts.map(v => [X, v[1], v[0]]);
    if (prev && prev.length === row.length) {
      for (let i = 0; i < row.length - 1; i++) {
        const A = prev[i], B = prev[i + 1], C = row[i], D = row[i + 1];
        if (!A || !B || !C || !D) continue;
        // normal from world positions for flat-ish shading
        const pa = prev.wpos[i], pb = prev.wpos[i + 1], pc = row.wpos[i];
        const e1 = [pb[0] - pa[0], pb[1] - pa[1], pb[2] - pa[2]], e2 = [pc[0] - pa[0], pc[1] - pa[1], pc[2] - pa[2]];
        let n = [e1[1] * e2[2] - e1[2] * e2[1], e1[2] * e2[0] - e1[0] * e2[2], e1[0] * e2[1] - e1[1] * e2[0]];
        const nl = Math.hypot(...n) || 1; n = n.map(v => v / nl);
        const light = Math.abs(n[0] * LIGHT[0] + n[1] * LIGHT[1] + n[2] * LIGHT[2]);
        const reg = Math.max(A[7], B[7]) === 5 ? 5 : B[7];
        const tA = A.slice(), tB = B.slice(), tC = C.slice(), tD = D.slice();
        for (const t of [tA, tB, tC, tD]) { t[7] = reg; t[8] = light; }
        tri(tA, tB, tC); tri(tB, tD, tC);
      }
    } else if (prev) { /* topology changed between broken and unbroken: bridge with foam */
      const n = Math.min(prev.length, row.length);
      for (let i = 0; i < n - 1; i++) { const A = prev[i], B = prev[i + 1], C = row[i], D = row[i + 1]; if (!A || !B || !C || !D) continue;
        const f = t => { const u = t.slice(); u[7] = Math.max(A[7], C[7]) === 0 ? 0 : 5; u[8] = .7; return u; };
        tri(f(A), f(B), f(C)); tri(f(B), f(D), f(C)); }
    }
    prev = row;
  }
  // ink outline around whitewater and the lip's white edge, same rule as the rider sprite
  const p = P[pal];
  for (let y = 1; y < H - 1; y++) for (let x = 1; x < W - 1; x++) {
    const k = y * W + x; if (rbuf[k] === 5 || rbuf[k] === 255) continue;
    if (rbuf[k - 1] === 5 || rbuf[k + 1] === 5 || rbuf[k - W] === 5 || rbuf[k + W] === 5) put(x, y, p.ink);
  }
}
function drawSky() {
  const p = P[pal];
  const hz = proj(cam.x + 5000 * Math.cos(cam.yaw), 0, cam.z - 5000 * Math.sin(cam.yaw));
  const hy = hz ? Math.round(hz[1]) : 60;
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    if (y < hy) {
      const b = Math.min(3, Math.max(0, Math.floor(y / Math.max(1, hy) * 4)));
      let c = p.sky[b];
      const cl = hsh((x + (tms / 500 | 0)) >> 3, y >> 2) + hsh(x >> 4, y >> 3) * .6;
      if (y > 6 && y < hy - 8 && cl > 1.32) c = p.cloud[cl > 1.46 ? 0 : 1];
      put(x, y, c);
    } else {
      const r = (y - hy) / (H - hy), d = hsh(((x + y * 7) / (3 + r * 6)) | 0, y);
      put(x, y, d > .9 ? p.dash[0] : p.sea[Math.min(2, Math.floor(r * 3))]);
    }
  }
  if (pal === 'gold') for (let y = hy - 9; y < hy; y++) for (let x = 40; x < 62; x++) if (Math.hypot(x - 51, (y - hy + 1) * 1.3) < 9) put(x, y, p.sun);
}

// ---------- surfer on the wave ----------
const rider = { X: 0, y: 0, z: 0, vX: 0 };
const wparts = [];                                                   // world-space spray and impact foam
function facePoint(X, s) {                                          // s: 0 top of open face .. 1 trough
  const S2 = section(X);
  const z = S2.FT[0] + (S2.fw - S2.FT[0]) * s, y = S2.FT[1] * (1 - s) * (1 - s);
  return { z, y, S2 };
}
function placeRider(dt, u, pt, f) {
  rider.vX = PEEL * (0.92 + speed * 0.16);
  rider.X = Xb + 1.2 + speed * 1.4 + pt[0] * 0.03;
  let s = 0.42 - pt[1] / 120;                                        // move up (negative pt) = toward the lip
  let lift = 0; if (s < 0) { lift = -s * H0 * 1.1; s = 0; }
  const fp = facePoint(rider.X, Math.min(0.95, s));
  rider.z = fp.z; rider.y = fp.y + lift;
}
function emitSpray(f) {
  const swing = f.ph === 'swing' || f.ph === 'regather', R = Math.random;
  emit += speed * speed * 7 + (swing ? speed * 14 : 0);
  const n = Math.floor(emit); emit -= n;
  const m = curMove();
  // direction thrown, in world terms: trail = up and shoreward; snap = up over the lip (offshore);
  // bottom turn = out to the flats (shoreward, low); cutback / carve = back toward the pocket and shore
  const dir = !swing ? [-.2, 1.2, .9] : m === 'snap' || m === 'floater' || m === 'air' ? [-.6, 2.6, -1.3]
    : m === 'bottom_turn' ? [-.4, .8, 2.2] : m === 'cutback' || m === 'carve' ? [-1.4, 1.6, 1.4] : [-.2, 1.2, .9];
  const pw = 0.8 + speed * 2.2;
  for (let i = 0; i < n; i++) wparts.push({
    x: rider.X - 0.25, y: rider.y + 0.05, z: rider.z + 0.15,
    vx: rider.vX * 0.55 + dir[0] * pw * (0.6 + R() * .6) + (R() - .5) * .6,
    vy: dir[1] * pw * (0.6 + R() * .6), vz: dir[2] * pw * (0.6 + R() * .6) + (R() - .5) * .6,
    life: 0.35 + R() * 0.5 * (0.5 + speed), a: 0, big: R() < (swing ? .3 : .1) });
}
function emitImpact(dt) {
  // where the lip lands right now: the section at phase 1. New whitewater appears there and moves down the line with Xb.
  const X1 = Xb - LP, R = Math.random, S2 = section(X1 + 0.01);
  if (0) for (let i = 0; i < 26 * dt; i++) wparts.push({
    x: X1 + (R() - .5) * 1.6, y: 0.1, z: H0 * 0.95 + (R() - .3) * .8,
    vx: (R() - .5) * 1.2, vy: 3.5 + R() * 4, vz: 1.5 + R() * 2.5, life: 0.6 + R() * .6, a: 0, big: R() < .35, foam: 1 });
  // blown spray off the top of the throwing lip (offshore wind feathering)
  for (let i = 0; i < 18 * dt; i++) { const X = Xb + (R() - .6) * LP * .9, S3 = section(X);
    wparts.push({ x: X, y: S3.h + .05, z: 0.1, vx: (R() - .5) * .5, vy: .8 + R() * 1.2, vz: -1.2 - R() * 1.5, life: .5 + R() * .4, a: 0, big: 0, foam: 1 }); }
}
function stepParts(dt) {
  for (const q of wparts) { q.x += q.vx * dt; q.y += q.vy * dt; q.z += q.vz * dt; q.vy -= 9 * dt; q.vx *= 1 - 1.2 * dt; q.vz *= 1 - .8 * dt; q.a += dt; }
  for (let i = wparts.length - 1; i >= 0; i--) if (wparts[i].a > wparts[i].life || wparts[i].y < -0.3) wparts.splice(i, 1);
}
function drawParts() {
  const p = P[pal];
  for (const q of wparts) {
    const pr = proj(q.x, q.y, q.z); if (!pr) continue;
    const x = Math.round(pr[0]), y = Math.round(pr[1]); if (x < 0 || y < 0 || x >= W || y >= H) continue;
    if (zbuf[y * W + x] < pr[2] - 0.3) continue;                      // hidden behind water
    const k = q.a / q.life, c = k > .6 ? p.foam[2] : k > .3 ? p.foam[1] : p.foam[0];
    put(x, y, c);
    if (q.big && k < .5) { put(x + 1, y, c); put(x, y + 1, c); put(x + 1, y + 1, c); }
  }
}
function drawRiderSprite(f) {
  const p = P[pal], pr = proj(rider.X, rider.y, rider.z); if (!pr) return;
  const cv = riderSprite(f), cx = pr[0], cy = pr[1], depth = pr[2];
  for (let y = 0; y < cv.h; y++) for (let x = 0; x < cv.w; x++) {
    const part = cv.part[y * cv.w + x]; if (!part) continue;
    const X = Math.round(cx - cv.ox + x), Y = Math.round(cy - cv.oy + y);
    if (X < 0 || Y < 0 || X >= W || Y >= H) continue;
    if (zbuf[Y * W + X] < depth - 0.6) continue;                     // the curtain can cover the rider in the barrel
    if (part === 'shadow') { put(X, Y, p.face[0]); continue; }
    put(X, Y, hex(R1.color(part + ':' + cv.tone[y * cv.w + x], cv.look)));
  }
}

let last = 0;
function frame(t) {
  const dt = Math.min(50, t - (last || t)) / 1000; last = t;
  const fr = frames(), f = fr[fi];
  const total = fr.reduce((a, q) => a + dur(q), 0); let done = 0; for (let i = 0; i < fi; i++) done += dur(fr[i]);
  const u = Math.min(1, (done + ft) / total), pt = (PATH[curMove()] || PATH.trim)(u);
  if (playing) {
    tms += dt * 1000; stepRider(dt * 1000);
    Xb += PEEL * dt;                                                  // the break peels down the line
    flowT += dt * 1.6;                                                // water drawing up the face and over
    surgeT += dt * 2.4;                                               // whitewater surging shoreward
    propT += dt * 0.6;                                                // swell moving in, seen from a camera riding with it
  }
  placeRider(dt, u, pt, f);
  // camera: behind and above the surfer, looking down the line; eases with the rider for turns and airs
  const tx = rider.X - 9, ty = 5.6 + rider.y * 0.35, tz = rider.z + 2.6;
  const e = playing ? Math.min(1, dt * 3) : 1;
  cam.x = tx; cam.y += (ty - cam.y) * e; cam.z += (tz - cam.z) * e;
  camBasis();
  if (playing) { emitSpray(f); emitImpact(dt); stepParts(dt); }
  drawSky(); drawWave(); drawRiderSprite(f); drawParts();
  const c = document.getElementById('scr'), x = c.getContext('2d');
  x.putImageData(new ImageData(buf, W, H), 0, 0);
  if (toast) { toast.t += dt * 1000; const a = Math.max(0, 1 - toast.t / 1300); x.globalAlpha = a; x.font = '8px Silkscreen, monospace'; x.textAlign = 'center'; x.fillStyle = '#0B2448'; x.fillText(toast.s, 66, 25); x.fillStyle = '#FCD265'; x.fillText(toast.s, 65, 24); x.globalAlpha = 1; if (a <= 0) toast = null; }
  requestAnimationFrame(frame);
}
