
// ---------------------------------------------------------------------------------------------
// SURF.EXE wave renderer, polish pass. World axes: X = down the line, Y = up, Z = shoreward.
// The wave is a chain of cross-sections; each one runs the lifecycle (swell, shoulder, steepening
// face, pocket, pitching lip, impact) at an offset along X so the break peels. Geometry, water
// circulating through it, and the camera all move separately.
// Colour is one continuous ocean value per pixel (light, height/translucency, depth, ripples,
// distance haze) mapped onto a single 11-tone ramp through a 4x4 ordered dither, so the face,
// trough, flats and offshore water are one body of water with no regional seams.
// ---------------------------------------------------------------------------------------------
// wave size drives everything: height, how long a section takes to pitch, and how fast the break peels.
// Peel speed grows with the square root of size (shallow-water wave speed ~ sqrt(depth)), so small waves are calm
// and big waves run. 6 ft is the reference.
let waveFt = 6, H0 = 3.0, LP = 4.2, PEEL = 6.0, SZ = 1;
function setSize(ft) { waveFt = ft; H0 = ft * 0.5; LP = 1.4 * H0; PEEL = 6.0 * Math.sqrt(H0 / 3); SZ = 0.45 + 0.55 * Math.pow(H0 / 3, 1.1); if (typeof FWC !== 'undefined') FWC.clear(); }
let Xb = 0;
const sstep = t => t <= 0 ? 0 : t >= 1 ? 1 : t * t * (3 - 2 * t);
const lerp = (a, b, t) => a + (b - a) * t;
const vn = (x, s) => { const i = Math.floor(x), f = x - i, u = f * f * (3 - 2 * f); return lerp(hsh(i, s), hsh(i + 1, s), u); }; // smooth 1D noise
const RAMP = {
  day: ['#0A2550', '#0E3366', '#13437C', '#185590', '#1C68A0', '#217BAE', '#2A8FB9', '#38A3C2', '#4FB7CB', '#70CAD4', '#98DCE0'].map(hex),
  gold: ['#0F1C30', '#13253C', '#183048', '#1E3D54', '#264B60', '#30596A', '#3E6874', '#52797C', '#6A8C84', '#86A08C', '#A8B896'].map(hex),
};
const BAYER = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5].map(v => (v + .5) / 16);
const SHOW_PH = 1.35;
const FWC = new Map(); const FWX = X => { const k = Math.round(X * 4); let v = FWC.get(k); if (v === undefined) { v = section(k / 4).fw; FWC.set(k, v); if (FWC.size > 4000) FWC.clear(); } return v; };                                    // sections further behind than this are drawn as they were here

// raw lifecycle phase: <0 ahead (swell, shoulder, steepening), 0 pocket, 0..1 lip pitching, 1 impact
const rawPhase = X => (Xb - X) / LP;
function section(X) {
  const ph = Math.min(SHOW_PH, rawPhase(X));
  // upcoming sections: the shoulder rises and falls a little so new rideable walls build ahead
  const ahead = ph < 0 ? 1 + 0.16 * Math.sin(X * 0.13) * sstep(-ph / 2) : 1;
  let h, fw, q = 0;
  if (ph < 0) { h = H0 * (0.3 + 0.7 * Math.exp(ph * 0.22)) * ahead; fw = h * (0.85 + 1.9 * (1 - Math.exp(ph * 0.3))); }
  else { h = H0; fw = h * 0.85; q = Math.min(1, ph); }
  // the lip: forms, throws shoreward, falls. Its reach and thickness vary along the wave so it is not a ruler line.
  const org = vn(X * 0.55, 11), reach = (0.62 + 0.22 * org) * H0;
  const tz = reach * sstep(Math.min(1, q * 1.45)), ty = h * (1 - q * q);
  const thick = (0.1 + 0.08 * vn(X * 0.8, 23)) * h * sstep(q * 3);
  const crest = [0, h], FT = [0.12 * h, 0.78 * h];
  const P = [], add = (z, y, r) => P.push([z, y, r]);
  add(-40 * H0, 0, 1); add(-12 * H0, 0, 1); add(-2.4 * h, 0, 1); add(-1.3 * h, 0.35 * h, 1); add(-0.55 * h, 0.82 * h, 1);
  add(crest[0], crest[1], 3);
  for (let i = 1; i <= 6; i++) { const t = i / 6, a = (1 - t) * (1 - t), b = 2 * (1 - t) * t, c = t * t;
    add(a * crest[0] + b * tz * 0.85 + c * tz, a * crest[1] + b * (h * 1.08) + c * ty, 3); }
  add(tz + thick * 0.3, ty - thick, 3);                                   // rounded, heavy lip edge
  for (let i = 1; i <= 5; i++) { const t = i / 5, a = (1 - t) * (1 - t), b = 2 * (1 - t) * t, c = t * t, sz = tz - thick * .2, sy = ty - thick;
    add(a * sz + b * (sz * 0.55 + FT[0] * 0.45) + c * FT[0], a * sy + b * (sy * 0.2 + FT[1] * 0.75) + c * FT[1], q > 0.02 ? 4 : 2); }
  // open face, then the trough rolling smoothly out into the flats (slightly below sea level, then back to it)
  for (let i = 1; i <= 9; i++) { const s = i / 9; add(FT[0] + (fw - FT[0]) * s, FT[1] * (1 - s) * (1 - s), 2); }
  add(fw + 0.5 * h, -0.035 * h, 2); add(fw + 1.2 * h, -0.05 * h, 2); add(fw + 2.4 * h, -0.025 * h, 0); add(fw + 4.5 * h, 0, 0);
  add(fw + 9 * H0, 0, 0); add(fw + 20 * H0, 0, 0); add(fw + 45 * H0, 0, 0);
  // per-vertex data: arc distance from the lip tip (water flows toward it), and a 2D normal for smooth lighting
  const tipI = 5 + 1 + 6;                                                // index of the tip point
  const w = new Array(P.length).fill(0);
  for (let i = tipI + 1; i < P.length; i++) w[i] = w[i - 1] + Math.hypot(P[i][0] - P[i - 1][0], P[i][1] - P[i - 1][1]);
  for (let i = tipI - 1; i >= 0; i--) w[i] = w[i + 1] + Math.hypot(P[i][0] - P[i + 1][0], P[i][1] - P[i + 1][1]);
  const out = [];
  for (let i = 0; i < P.length; i++) {
    const a = P[Math.max(0, i - 1)], b = P[Math.min(P.length - 1, i + 1)];
    let dz = b[0] - a[0], dy = b[1] - a[1]; const l = Math.hypot(dz, dy) || 1; dz /= l; dy /= l;
    // normal = tangent rotated toward the open side; on the underside it faces down into the barrel
    let ny = dz, nz = -dy; if (P[i][2] === 4) { ny = -Math.abs(ny); }
    out.push([P[i][0], P[i][1], P[i][2], w[i], ny, nz]);
  }
  return { pts: out, ph, raw: rawPhase(X), h, fw, q, tz, ty, FT };
}

// ---------- camera ----------
const cam = { x: 0, y: 5.6, z: 2, yaw: 0.38, pitch: 0.31, F: 160, cx: W / 2, cy: H * 0.40 };
let CB;
function camBasis() {
  const t = cam.pitch, p2 = cam.yaw, ct = Math.cos(t), st = Math.sin(t), cp = Math.cos(p2), sp = Math.sin(p2);
  CB = { f: [ct * cp, -st, -ct * sp], r: [-sp, 0, -cp], u: [st * cp, ct, -st * sp] };
}
function proj(x, y, z) {
  const dx = x - cam.x, dy = y - cam.y, dz = z - cam.z, { f, r, u } = CB;
  const zc = dx * f[0] + dy * f[1] + dz * f[2];
  if (zc < 0.2) return null;
  return [cam.cx + cam.F * (dx * r[0] + dy * r[1] + dz * r[2]) / zc, cam.cy - cam.F * (dx * u[0] + dy * u[1] + dz * u[2]) / zc, zc];
}

// ---------- shading ----------
const zbuf = new Float32Array(W * H), rbuf = new Uint8Array(W * H);
let flowT = 0, propT = 0;
const LIGHT = (() => { const v = [-0.25, 0.75, 0.6], l = Math.hypot(...v); return v.map(q => q / l); })();
const FOAM = 5;
function water(px, py, reg, X, w, z, y, ny, nz, ph, raw, dist) {
  const p = P[pal], R = RAMP[pal], bay = BAYER[(py & 3) * 4 + (px & 3)];
  const fog = Math.min(1, dist / 70);
  // slow undulation of the whole surface: tilts the normal a little, never scrolls sideways
  const und = Math.sin(X * 0.45 + z * 0.3 - propT * 1.3) * .5 + Math.sin(X * 0.21 - z * 0.52 + propT * .8) * .5;
  const lam = Math.max(0, ny * LIGHT[1] + nz * LIGHT[2]) + und * 0.06 * (reg === 0 ? 1 : .3);
  // flats mirror the sky (lighter); the face is deeper water, turning turquoise where it thins toward the crest
  // the flats darken as they draw into the trough, the face rises from that deep tone to turquoise near the crest,
  // so trough, face and flats are one continuous gradient instead of separate pieces
  const fwh = FWX(X);
  let v = reg === 0 ? 5.5 + lam * 0.6 - 2.0 * Math.exp(-Math.max(0, z - fwh) / 2.6) : 2.3 + lam * 1.2;
  if (reg === 2 || reg === 3) v += Math.max(0, y) / H0 * (reg === 3 && ph > 0 ? 3.0 : 4.4);
  if (reg === 2 && z > fwh) v = 5.5 + lam * 0.6 - 2.0 * Math.exp(-(z - fwh) / 2.6) + Math.min(0, y) * 4;
  if (reg === 1) v = 3.2 + lam * 1.4 - (z < -2 ? 0.5 : 0);           // offshore back of the wave
  if (reg === 4) v = 0.4 + Math.max(0, y) / H0 * 1.2;                // barrel ceiling
  // trough is a touch deeper than the flats around it
    // --- water drawing up the face: streaks travel toward the lip tip along the curve, faster lanes vary ---
  if (reg === 2 || reg === 3 || reg === 4) {
    const laneF = X * 7, lane = Math.floor(laneF), thin = laneF - lane < 0.36;
    const spd = 0.8 + 0.5 * hsh(lane, 5), segL = 0.45 + Math.max(0, y) * 0.14;
    const k = (w + flowT * spd) / segL, sk = Math.floor(k), fr = k - sk, sv = hsh(lane, sk);
    const near = sstep(1 + ph * 1.2) * (0.35 + 0.65 * Math.min(1, Math.max(0, y) / (0.9 * H0)));  // stronger toward the pitch and the crest
    if (thin && fr < .7 && sv > 0.82 - 0.3 * near) v += 1.5 + near;
    if (thin && sv < 0.04) v -= 1.2;
  }
  // --- ripples on the open water: small highlight crests that shrink with distance ---
  if (reg === 0 || reg === 1 || (reg === 2 && y < 0.25)) {
    const rz = z * 2.2 - propT * 2 + Math.sin(X * 0.7) * 0.6, rp = rz - Math.floor(rz);
    const dens = 1 - fog * 0.9, cell = hsh(Math.floor(X * (1.6 - fog)), Math.floor(rz));
    const xs2 = X * (1.6 - fog) - Math.floor(X * (1.6 - fog));
    if (rp < 0.18 && xs2 < 0.45 && cell < 0.45 * dens) v += 1.4 * dens;
    if (rp > 0.55 && rp < 0.65 && cell > 0.85) v -= 0.8 * dens;
  }
  v = lerp(v, 5.3, fog * 0.75);                                      // distance haze toward the horizon tone
  let c = R[Math.max(0, Math.min(R.length - 1, Math.floor(v + (bay - .5) * 0.35)))];
  // --- whitewater and lip edge ---
  if (reg === 3) {
    // spilling: ahead of the pitch the crest only crumbles a little at the very top; pitching: a thick white edge
    const edge = ph < 0 ? sstep(1 + ph / 0.5) * 0.18 : 0.22 + 0.55 * Math.min(1, ph) + 0.25 * vn(X * 1.4, 31);
    if (w < edge) { const n = hsh(Math.floor(X * 6), Math.floor((w + flowT * .6) * 9)); if (ph >= 0 || n > 0.55) return n > 0.5 ? p.foam[0] : p.foam[1]; }
    if (ph > 0.05 && w < edge + 0.35) { const n = hsh(Math.floor(X * 8), Math.floor((w + flowT) * 7)); if (n > 0.7) return p.foam[2]; }
  }
  // impact foam: where the lip has landed, foam spreads shoreward over the flats, fragments and fades
  if (raw > 1 && (reg === 0 || reg === 2) && y < 0.4) {
    const age = Math.min(raw, SHOW_PH) - 1, z0 = H0 * 0.95, spread = z0 + age * 1.6 * H0 + 0.4;
    if (z > z0 - 0.5 && z < spread) {
      const fz = (z - (z0 - 0.5)) / (spread - z0 + 0.5);
      const n = vn(X * 2.2, 41 + Math.floor(z * 2.5)) * .6 + hsh(Math.floor(X * 5), Math.floor(z * 5 - propT * 3)) * .45;
      const keep = 0.35 + age * 0.9 + fz * 0.35;                    // older and further out = more broken up
      if (n > keep) return n > keep + .3 ? p.foam[0] : n > keep + .12 ? p.foam[1] : p.foam[2];
    }
  }
  return c;
}
function tri(a, b, c) {
  // vertex: [sx, sy, zc, X, w, z, y, reg, ny, nz, ph, raw]
  const minX = Math.max(0, Math.floor(Math.min(a[0], b[0], c[0]))), maxX = Math.min(W - 1, Math.ceil(Math.max(a[0], b[0], c[0])));
  const minY = Math.max(0, Math.floor(Math.min(a[1], b[1], c[1]))), maxY = Math.min(H - 1, Math.ceil(Math.max(a[1], b[1], c[1])));
  const den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1]);
  if (Math.abs(den) < 1e-6) return;
  const reg = a[7];
  for (let y = minY; y <= maxY; y++) for (let x = minX; x <= maxX; x++) {
    const px = x + .5, py = y + .5;
    const l1 = ((b[1] - c[1]) * (px - c[0]) + (c[0] - b[0]) * (py - c[1])) / den;
    const l2 = ((c[1] - a[1]) * (px - c[0]) + (a[0] - c[0]) * (py - c[1])) / den;
    const l3 = 1 - l1 - l2;
    if (l1 < -1e-4 || l2 < -1e-4 || l3 < -1e-4) continue;
    const i1 = l1 / a[2], i2 = l2 / b[2], i3 = l3 / c[2], zc = 1 / (i1 + i2 + i3), k = y * W + x;
    if (zc >= zbuf[k]) continue;
    zbuf[k] = zc;
    const m = j => (a[j] * i1 + b[j] * i2 + c[j] * i3) * zc;
    const col = water(x, y, reg, m(3), m(4), m(5), m(6), m(8), m(9), m(10), m(11), zc);
    rbuf[k] = (col === P[pal].foam[0] || col === P[pal].foam[1] || col === P[pal].foam[2]) ? FOAM : reg;
    put(x, y, col);
  }
}
function drawWave() {
  zbuf.fill(1e9); rbuf.fill(255);
  const xs = []; for (let i = 0; i < 84; i++) xs.push(cam.x + 0.6 + 0.05 * Math.pow(i, 1.74));
  let prev = null;
  for (const X of xs) {
    const S2 = section(X);
    const row = S2.pts.map(v => { const pr = proj(X, v[1], v[0]); return pr ? [pr[0], pr[1], pr[2], X, v[3], v[0], v[1], v[2], v[4], v[5], S2.ph, S2.raw] : null; });
    if (prev) for (let i = 0; i < row.length - 1; i++) {
      const A = prev[i], B = prev[i + 1], C = row[i], D = row[i + 1];
      if (!A || !B || !C || !D) continue;
      const reg = B[7], s = v => { const u = v.slice(); u[7] = reg; return u; };
      tri(s(A), s(B), s(C)); tri(s(B), s(D), s(C));
    }
    prev = row;
  }
  const p = P[pal], RR = RAMP[pal];
  // silhouette lines: the same rule the rider sprite follows. A pixel on the near side of a depth break gets a
  // dark line, so the crest, lip and shoulder read as authored shapes rather than soft painting.
  const sil = new Uint8Array(W * H);
  for (let y = 1; y < H - 1; y++) for (let x = 1; x < W - 1; x++) {
    const k = y * W + x, z0 = zbuf[k]; if (z0 > 1e8) continue;
    for (const n of [k - 1, k + 1, k - W, k + W]) { const z1 = zbuf[n]; if (z1 > 1e8) continue; if (z1 > z0 * 1.22 + 0.8) { sil[k] = 1; break; } }
  }
  for (let k = 0; k < W * H; k++) if (sil[k] && rbuf[k] !== FOAM) { const i = k * 4; buf[i] = RR[1][0]; buf[i + 1] = RR[1][1]; buf[i + 2] = RR[1][2]; }
  for (let y = 1; y < H - 1; y++) for (let x = 1; x < W - 1; x++) {
    const k = y * W + x; if (rbuf[k] === FOAM || rbuf[k] === 255) continue;
    if ((rbuf[k - 1] === FOAM || rbuf[k + 1] === FOAM || rbuf[k - W] === FOAM || rbuf[k + W] === FOAM) && rbuf[k] !== 3) put(x, y, RAMP[pal][1]);
  }
}
let horizonY = 60;
function drawSky() {
  const p = P[pal], R = RAMP[pal];
  const hz = proj(cam.x + 5000 * Math.cos(cam.yaw), 0, cam.z - 5000 * Math.sin(cam.yaw));
  const hy = hz ? Math.round(hz[1]) : 60; horizonY = hy;
  const par = cam.x * 0.15;                                         // distant parallax
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const bay = BAYER[(y & 3) * 4 + (x & 3)];
    if (y < hy) {
      const t = y / Math.max(1, hy), b = Math.min(3, Math.floor(t * 3.2 + bay * .8));
      let c = p.sky[b];
      const cl = vn((x + par * .3 + tms / 900) / 9, (y >> 2) + 50) + vn((x + par * .3) / 17, (y >> 3) + 70) * .6;
      if (y > 6 && y < hy - 10 && cl > 1.05 + bay * .12) c = p.cloud[cl > 1.2 ? 0 : 1];
      put(x, y, c);
    } else {
      const r = (y - hy) / Math.max(1, H - hy);
      let v = 5.6 - r * 2.2 + (hsh(Math.floor((x + par) / (2 + r * 4)), y) > .93 ? 1.2 : 0);
      put(x, y, R[Math.max(0, Math.min(10, Math.floor(v + bay - .5)))]);
    }
  }
  // distant headland on the shore side, hazed, with its own slower parallax
  for (let x = 0; x < W; x++) {
    const lx = x + cam.x * 0.05, hgt = Math.max(0, 7 * vn(lx / 14, 3) + 4 * vn(lx / 5, 4) - 3 - x * 0.09);
    for (let k = 0; k < hgt; k++) { const yy = hy - 1 - k; if (yy >= 0) put(x, yy, k < 1 ? R[4] : pal === 'gold' ? [92, 84, 110] : [96, 140, 170]); }
  }
  if (pal === 'gold') for (let y = hy - 9; y < hy; y++) for (let x = 40; x < 62; x++) if (Math.hypot(x - 51, (y - hy + 1) * 1.3) < 9) put(x, y, p.sun);
}

// ---------- surfer ----------
const rider = { X: 0, y: 0, z: 0, vX: 0, s: 0.42 };
const wparts = [], trail = [];
function facePoint(X, s) {
  const S2 = section(X);
  return { z: S2.FT[0] + (S2.fw - S2.FT[0]) * s, y: S2.FT[1] * (1 - s) * (1 - s), S2 };
}
function placeRider(dt, pt) {
  rider.vX = PEEL * (0.92 + speed * 0.16);
  rider.X = Xb + (1.2 + speed * 1.4) * H0 / 3 + pt[0] * 0.03;
  let s = 0.34 + pt[1] / 150, lift = 0; if (s < 0) { lift = -s * H0 * 1.1; s = 0; }
  const fp = facePoint(rider.X, Math.min(0.97, s));
  rider.z = fp.z; rider.y = fp.y + lift; rider.air = lift > 0.05; rider.s = s;
}
function emitSpray(f) {
  const swing = f.ph === 'swing' || f.ph === 'regather', R = Math.random, m = curMove();
  if (rider.air) return;
  const press = swing ? 1 : 0.25;                                   // rail pressure
  emit += speed * speed * 6 + press * speed * 14;
  const n = Math.floor(emit); emit -= n;
  const dir = !swing ? [-.2, 1.1, .9] : m === 'snap' || m === 'floater' || m === 'air' ? [-.6, 2.6, -1.3]
    : m === 'bottom_turn' ? [-.4, .8, 2.2] : m === 'cutback' || m === 'carve' ? [-1.4, 1.6, 1.4] : [-.2, 1.1, .9];
  const pw = 0.7 + speed * 2.2 * (0.6 + press * .6);
  for (let i = 0; i < n; i++) wparts.push({ x: rider.X - 0.25, y: rider.y + 0.05, z: rider.z + 0.15,
    vx: rider.vX * 0.55 + dir[0] * pw * (0.6 + R() * .6) + (R() - .5) * .5, vy: dir[1] * pw * (0.6 + R() * .6), vz: dir[2] * pw * (0.6 + R() * .6) + (R() - .5) * .5,
    life: 0.3 + R() * 0.45 * (0.5 + speed), a: 0, big: R() < (swing ? .3 : .08) });
}
function emitLip(dt) {
  // feathering blown off the top of the throwing lip, and the splash where the lip lands
  const R = Math.random;
  for (let i = 0; i < 16 * dt; i++) { const X = Xb + (R() - .7) * LP, S3 = section(X);
    wparts.push({ x: X, y: S3.h + .05, z: 0.1, vx: (R() - .5) * .5, vy: .8 + R() * 1.2, vz: -1.2 - R() * 1.5, life: .45 + R() * .4, a: 0, big: 0 }); }
  const X1 = Xb - LP;
  for (let i = 0; i < 30 * dt; i++) wparts.push({ x: X1 + (R() - .5) * 1.4, y: 0.1, z: H0 * 0.95 + (R() - .3) * .6,
    vx: (R() - .5) * 1, vy: 2.5 + R() * 3.5, vz: 1 + R() * 2, life: 0.45 + R() * .5, a: 0, big: R() < .3 });
}
function stepParts(dt) {
  for (const q of wparts) { q.x += q.vx * dt; q.y += q.vy * dt; q.z += q.vz * dt; q.vy -= 9 * dt; q.vx *= 1 - 1.2 * dt; q.vz *= 1 - .8 * dt; q.a += dt; }
  for (let i = wparts.length - 1; i >= 0; i--) if (wparts[i].a > wparts[i].life || wparts[i].y < -0.3) wparts.splice(i, 1);
  // wake: remember where the tail and the engaged rail have been
  if (!rider.air) trail.push({ x: rider.X - 0.3, y: rider.y, z: rider.z, t: tms, v: speed });
  while (trail.length && tms - trail[0].t > 1100) trail.shift();
}
function drawWake() {
  const p = P[pal];
  for (let i = 0; i < trail.length; i++) {
    const q = trail[i], age = (tms - q.t) / 1100, spread = 0.06 + age * 0.35;
    for (const side of [-1, 1]) {
      const z = q.z + side * spread, sec = section(q.x), fp = z < sec.FT[0] ? q.y : Math.max(-0.05, q.y);
      const pr = proj(q.x, fp + 0.02, z); if (!pr) continue;
      const x = Math.round(pr[0]), y = Math.round(pr[1]); if (x < 0 || y < 0 || x >= W || y >= H) continue;
      if (zbuf[y * W + x] < pr[2] - 0.25) continue;
      if (hsh(i * 3 + (side > 0), Math.floor(tms / 90)) < age * 0.9) continue;   // breaks up as it ages
      put(x, y, age < .3 ? p.foam[0] : age < .6 ? p.foam[1] : p.foam[2]);
    }
  }
}
function drawContact() {
  // contact shading: the water right under the board is darker (board shadow + displaced water)
  if (rider.air) return;
  for (let dx = -0.55; dx <= 0.55; dx += 0.06) for (let dz = -0.13; dz <= 0.13; dz += 0.04) {
    const pr = proj(rider.X + dx, rider.y - 0.01, rider.z + dz + 0.18); if (!pr) continue;
    const x = Math.round(pr[0]), y = Math.round(pr[1] + 1); if (x < 0 || y < 0 || x >= W || y >= H) continue;
    const i = (y * W + x) * 4; buf[i] *= .72; buf[i + 1] *= .76; buf[i + 2] *= .82;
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
    if (q.big && k < .5 && pr[2] < 14) { put(x + 1, y, c); put(x, y + 1, p.foam[2]); put(x + 1, y + 1, p.foam[3]); }
  }
}
const mix = (c, d, t) => [c[0] + (d[0] - c[0]) * t, c[1] + (d[1] - c[1]) * t, c[2] + (d[2] - c[2]) * t];
const tintCache = new Map();
// The rider is drawn through the wave's own camera, standing on the face: rig X = down the line, rig Y = up the
// face (wall side), rig Z = the water's surface normal. The board lies on the slope and turns with it.
let RIG_K = 2.3, RIG_SLOPE = 0.3, RIG_MIRROR = 1, RIG_OLD = 0;                       // world units per rig unit (rig 1.0 = a standing surfer's height)
function riderFrame() {
  const s = Math.min(0.96, Math.max(0.02, rider.s)), a = facePoint(rider.X, s - 0.02), b = facePoint(rider.X, s + 0.02);
  let U = [0, b.y - a.y, b.z - a.z]; if (rider.air) U = [0, 0.75, -0.66];
  const l = Math.hypot(U[1], U[2]) || 1; U = [0, U[1] / l, U[2] / l]; if (U[1] < 0) U = [0, -U[1], -U[2]];
  // the poses already lean into the wall themselves, so the board only takes part of the face slope
  const T = [1, 0, 0], fN = [0, -U[2], U[1]], SL = RIG_SLOPE;
  let N = [0, (1 - SL) + SL * fN[1], SL * fN[2]]; const nl = Math.hypot(N[1], N[2]); N = [0, N[1] / nl, N[2] / nl];
  U = [0, -N[2], N[1]];                                    // N x T, so that T x U = N
  return { T, U, N };
}
function rider3D(f, pr) {
  const { T, U, N } = riderFrame(), { r, u, f: fw } = CB;
  const toW = q => [T[0] * q[0] + U[0] * q[1] + N[0] * q[2], T[1] * q[0] + U[1] * q[1] + N[1] * q[2], T[2] * q[0] + U[2] * q[1] + N[2] * q[2]];
  const view = q => { const w = toW(q); return [w[0] * r[0] + w[1] * r[1] + w[2] * r[2], -(w[0] * u[0] + w[1] * u[1] + w[2] * u[2]), w[0] * fw[0] + w[1] * fw[1] + w[2] * fw[2]]; };
  // toCam in rig space: the camera direction expressed on the rider's axes
  const c = [-fw[0], -fw[1], -fw[2]], toCam = [c[0] * T[0] + c[1] * T[1] + c[2] * T[2], c[0] * U[0] + c[1] * U[1] + c[2] * U[2], c[0] * N[0] + c[1] * N[1] + c[2] * N[2]];
  const Spx = Math.max(10, Math.round(cam.F / pr[2] * RIG_K));
  return R1.sprite(f.p, { skin: 'skinTan', hair: 'mop', hairCol: 'hairBrown', shortsCol: 'coral' }, Spx, Object.assign({}, f.o, { goofy: RIG_MIRROR ? !f.o.goofy : f.o.goofy, noFx: 1, view, toCam }));
}
function drawRiderSprite(f) {
  const p = P[pal], RR = RAMP[pal], pr = proj(rider.X, rider.y, rider.z); if (!pr) return;
  const cv = RIG_OLD ? riderSprite(f) : rider3D(f, pr), cx = pr[0], cy = pr[1], depth = pr[2]; window.__rpx = [cx, cy];
  // the rider's outline joins the scene's outline family: deepest ocean navy instead of a separate near-black
  const OUT = mix(RR[0], [10, 14, 30], 0.35);
  // lowest board pixel per column: where the rail meets the water
  const railY = new Int16Array(cv.w).fill(-1);
  for (let y = 0; y < cv.h; y++) for (let x = 0; x < cv.w; x++) if (cv.part[y * cv.w + x] === 'board') railY[x] = y;
  for (let y = 0; y < cv.h; y++) for (let x = 0; x < cv.w; x++) {
    const part = cv.part[y * cv.w + x]; if (!part || part === 'shadow') continue;
    const X = Math.round(cx - cv.ox + x), Y = Math.round(cy - cv.oy + y);
    if (X < 0 || Y < 0 || X >= W || Y >= H) continue;
    if (zbuf[Y * W + X] < depth - 0.6) continue;
    let col;
    if (part === 'ink') col = OUT;
    else {
      const key = pal + part + cv.tone[y * cv.w + x];
      let base = tintCache.get(key);
      if (!base) {
        const c0 = hex(R1.color(part + ':' + cv.tone[y * cv.w + x], cv.look)), lum = (c0[0] * .3 + c0[1] * .59 + c0[2] * .11) / 255;
        // same world light: shadows pick up the deep water tone, everything gets a little ambient sea colour
        base = mix(mix(c0, RR[3], (1 - lum) * 0.26), RR[6], 0.07); tintCache.set(key, base);
      }
      col = base;
      // cool bounce light off the water onto the legs, board and underside
      const low = y / cv.h; if (low > 0.55 && !rider.air) col = mix(col, RR[9], (low - 0.55) * 0.42);
    }
    put(X, Y, col.map(Math.round));
  }
  // board set into the water: the rail's lowest pixels sit in a broken waterline of foam
  if (!rider.air) for (let x = 0; x < cv.w; x++) {
    const y = railY[x]; if (y < 0) continue;
    const X = Math.round(cx - cv.ox + x), Y = Math.round(cy - cv.oy + y);
    if (X < 0 || Y < 0 || X >= W || Y >= H - 1) continue;
    const h = hsh(x * 7 + Math.floor(tms / 110), 3);
    if (h > 0.35) put(X, Y, h > 0.75 ? p.foam[0] : p.foam[1]);
    if (h > 0.6) put(X, Y + 1, p.foam[2]);
  }
}

// where on the face each move travels: its own path if it has one, else its family's
const FAM = { bottom_turn: 'bottom_turn', top_turn: 'snap', cutback: 'cutback', carve: 'carve', floater: 'floater', air: 'air' };
const XPATH = {
  kick_out: u => [4 * u, -70 * Math.sin(Math.min(1, u * 1.3) * 1.57)], late_drop: u => [0, -55 * (1 - u)],
  straighten_out: u => [0, 30], bail: u => [0, 10 * u], tube_stall: u => [0, -4], deep_tube_spit: u => [0, -4],
  sketchy_landing: u => [0, -10 * (1 - u)], massive_carve: u => [-10 * Math.sin(u * 3.14), -34 * Math.sin(u * 3.14)],
  carve_360: u => [-12 * Math.sin(u * 3.14), -30 * Math.sin(u * 3.14)], foam_rebound: u => [-16 * Math.sin(u * 3.14), 20 * Math.sin(u * 3.14)],
  down_carve: u => [-4 * Math.sin(u * 3.14), 22 * Math.sin(u * 3.14)], drop_knee: u => [-10 * Math.sin(u * 3.14), -12 * Math.sin(u * 3.14)],
  tail_pivot: u => [-8 * Math.sin(u * 3.14), -10 * Math.sin(u * 3.14)],
};
function pathFor(m) { return PATH[m] || XPATH[m] || PATH[FAM[(MOVES[m] || {}).family]] || PATH.trim; }
let last = 0;
function frame(t) {
  const dt = Math.min(50, t - (last || t)) / 1000; last = t;
  const fr = frames(), f = fr[fi];
  const total = fr.reduce((a, q) => a + dur(q), 0); let done = 0; for (let i = 0; i < fi; i++) done += dur(fr[i]);
  const u = Math.min(1, (done + ft) / total), pt = pathFor(curMove())(u);
  if (playing) {
    tms += dt * 1000; stepRider(dt * 1000);
    Xb += PEEL * dt; flowT += dt * 1.5 * Math.sqrt(H0 / 3); propT += dt * 0.6; FWC.clear();
  }
  placeRider(dt, pt);
  // camera: behind and above, looking down the line. Follows height and line gently so the wave stays readable.
  const tx = rider.X - 7.5 * SZ, ty = 5.3 * SZ + rider.y * 0.3, tz = rider.z * 0.6 + 2.5 * SZ;
  const e = playing ? Math.min(1, dt * 2.2) : 1;
  cam.x = tx; cam.y += (ty - cam.y) * e; cam.z += (tz - cam.z) * e;
  camBasis();
  if (playing) { emitSpray(f); emitLip(dt); stepParts(dt); }
  drawSky(); drawWave(); drawContact(); drawWake(); drawRiderSprite(f); drawParts();
  const c = document.getElementById('scr'), x = c.getContext('2d');
  x.putImageData(new ImageData(buf, W, H), 0, 0);
  if (toast) { toast.t += dt * 1000; const a = Math.max(0, 1 - toast.t / 1300); x.globalAlpha = a; x.font = '8px Silkscreen, monospace'; x.textAlign = 'center'; x.fillStyle = '#0B2448'; x.fillText(toast.s, 66, 25); x.fillStyle = '#FCD265'; x.fillText(toast.s, 65, 24); x.globalAlpha = 1; if (a <= 0) toast = null; }
  window.__frameN = (window.__frameN || 0) + 1;
  requestAnimationFrame(frame);
}
