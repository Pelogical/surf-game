// Pixel-art over-the-shoulder renderer (3/4 third-person, looking down the line).
// Draws into a low-resolution buffer and scales it up with nearest-neighbour sampling.
// Reads simulation state only. All art here is procedural placeholder.
import { MODE } from '../sim/sim.js';
import { derivedFree, normAng } from '../sim/free.js';
import { Renderer } from './render.js';

let BW = 384, BH = 216;   // low-res buffer; swapped to 216 x 384 when the screen is portrait
// Camera: metres behind the surfer, metres above, how far toward the shore (as a fraction of face width),
// and how much it turns back to look at the wave (radians). Tuned by eye; change freely.
export const CAM = { back: 15, backBig: 6, up: 5.6, upBig: 3, shore: 0.62, yaw: 0.2, follow: 0.5 };
const PAL = {
  sky: ['#2b1055', '#4a1a6b', '#7b2b7f', '#b8407a', '#e8615f', '#f79a4b', '#fcd265'],
  sun: '#ffe9a3', sunBand: '#f79a4b',
  seaFar: '#1c6a78', sea: ['#17525f', '#1b6470'],
  face: [['#bff3e0', '#a9ead6'], ['#63d6c0', '#55c8b4'], ['#2bb3a6', '#25a399'], ['#1b8c93', '#187f88'], ['#17687f', '#145d74'], ['#164a6b', '#134160']],
  lip: '#f4fff9', foam: '#f4fff9', foamShade: '#bfe6dc', foamDark: '#8fcfc6',
  sand: '#f2c58a', palm: '#1d4d3a', trunk: '#5a3a2a', hut: '#e8615f',
  board: '#ffd23f', boardEdge: '#c9951f', suit: '#1a1f3a', skin: '#f0b890', hair: '#3a2416', accent: '#ff5d7a',
};
const lerp = (a, b, t) => a + (b - a) * t;

export class PixelOTS {
  constructor(canvas) {
    this.cv = canvas; this.ctx = canvas.getContext('2d');
    this.buf = document.createElement('canvas');
    this.b = this.buf.getContext('2d');
    this.opts = { ring: false, diag: false, reduced: false };
    this.parts = []; this.pops = []; this.trail = []; this.camX = 0; this.camY = 3; this.shake = 0; this.lastAng = 0;
    this.resize();
  }
  resize() {
    const dpr = Math.min(2, window.devicePixelRatio || 1);
    this.W = this.cv.clientWidth; this.H = this.cv.clientHeight;
    this.cv.width = Math.round(this.W * dpr); this.cv.height = Math.round(this.H * dpr);
    this.ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    this.portrait = this.H > this.W;
    BW = this.portrait ? 216 : 384; BH = this.portrait ? 384 : 216;
    this.buf.width = BW; this.buf.height = BH;
  }
  reset() { this.parts = []; this.pops = []; this.trail = []; this.camX = 0; this.camY = 3; }

  draw(sim, content, view, dt) {
    const b = this.b, st = sim.st, d = derivedFree(sim);
    const faceLen = sim.faceLen / 65536, Wf = faceLen * 0.85, Hw = faceLen * 0.5;
    const big = Math.min(1, Math.max(0, (sim.wave.heightMm - 1400) / 3200));
    const lipAt = sv => Renderer.prototype.lipFrac.call(null, sim, content, sv, view.foam);
    // world position of a point on the wave: across (X, + = out toward the flats), up (Y)
    const P = (sv, hq) => { const up = hq > 0 ? Math.pow(Math.min(hq, 1.1), 1.8) * Hw * lipAt(sv) : 0; return [(0.5 - hq) * Wf, up]; };
    const hq = view.h / 1024, sp = P(view.s, hq);
    const pt = this.portrait;
    const back = CAM.back + CAM.backBig * big + (pt ? 5 : 0), f = pt ? BW * 1.5 : BW * 0.82, cx = BW * (pt ? 0.56 : 0.5), horizon = BH * (pt ? 0.26 : 0.36);
    this.camX += ((sp[0] * CAM.follow + Wf * CAM.shore) - this.camX) * Math.min(1, dt * 5);
    this.camY += ((sp[1] * 0.55 + CAM.up + CAM.upBig * big + (pt ? 3.2 : 0)) - this.camY) * Math.min(1, dt * 5);
    const camS = view.s - back, camX = this.camX, camY = this.camY;
    const sh = this.opts.reduced ? 0 : (Math.random() - 0.5) * this.shake; this.shake *= 0.85;
    const cy = Math.cos(CAM.yaw), sy = Math.sin(CAM.yaw);
    const proj = (sv, X, Y) => { const dx = X - camX, dz0 = sv - camS; const xr = dx * cy + dz0 * sy; const dz = Math.max(0.7, -dx * sy + dz0 * cy); return [cx + xr * f / dz + sh, horizon + (camY - Y) * f / dz, f / dz]; };

    // ---- sky
    const bandH = horizon / PAL.sky.length;
    PAL.sky.forEach((c, i) => { b.fillStyle = c; b.fillRect(0, Math.floor(i * bandH), BW, Math.ceil(bandH) + 1); });
    for (let i = 0; i < PAL.sky.length - 1; i++) { b.fillStyle = PAL.sky[i + 1]; const y = Math.floor((i + 1) * bandH) - 2; for (let x = (i * 3) % 4; x < BW; x += 4) b.fillRect(x, y, 2, 1); for (let x = (i * 5 + 2) % 6; x < BW; x += 6) b.fillRect(x, y - 2, 1, 1); }
    const sunX = Math.round(BW * (pt ? 0.66 : 0.7)), sunY = Math.round(horizon - 20), R = 17;
    for (let y = -R; y <= R; y++) { const w = Math.round(Math.sqrt(R * R - y * y)); if (y > 3 && (y % 4 === 0)) continue; b.fillStyle = y > 6 ? PAL.sunBand : PAL.sun; b.fillRect(sunX - w, sunY + y, w * 2, 1); }
    // ---- far ocean and the shore on the right, with palms scrolling by for speed
    b.fillStyle = PAL.seaFar; b.fillRect(0, horizon, BW, BH - horizon);
    b.fillStyle = '#fcd265'; for (let i = 0; i < 9; i++) b.fillRect(sunX - 14 + ((i * 7) % 11), Math.round(horizon + 1 + i * 2), 28 - i * 3 > 2 ? 28 - i * 3 : 2, 1);
    const shoreX = Wf * 0.5 + 34 + 30 * big;
    for (let k = 14; k >= 0; k--) {
      const sv = (Math.floor(camS / 22) + k + 1) * 22; const p = proj(sv, shoreX, 0); if (p[2] <= 0) continue;
      const u = p[2], x = Math.round(p[0]), y = Math.round(p[1]);
      if (x < -40 || x > BW + 40) continue;
      b.fillStyle = PAL.sand; b.fillRect(x - Math.round(9 * u), y - 1, Math.round(60 * u) + 2, Math.max(1, Math.round(0.6 * u)));
      const th = Math.max(2, Math.round(7 * u)), tw = Math.max(1, Math.round(0.5 * u));
      b.fillStyle = PAL.trunk; b.fillRect(x, y - th, tw, th);
      b.fillStyle = PAL.palm; const fr = Math.max(2, Math.round(3 * u));
      b.fillRect(x - fr, y - th - 1, fr * 2 + tw, Math.max(1, Math.round(0.7 * u))); b.fillRect(x - Math.round(fr * 0.6), y - th - Math.round(0.9 * u) - 1, Math.round(fr * 1.2) + tw, Math.max(1, Math.round(0.7 * u)));
      b.fillRect(x - fr, y - th, Math.max(1, tw), Math.max(1, Math.round(1.2 * u))); b.fillRect(x + fr, y - th, Math.max(1, tw), Math.max(1, Math.round(1.2 * u)));
      if ((Math.floor(sv / 22) % 4) === 0) { b.fillStyle = PAL.hut; b.fillRect(x + Math.round(4 * u), y - Math.round(2.4 * u), Math.max(2, Math.round(2.4 * u)), Math.max(1, Math.round(2.4 * u))); }
    }

    // ---- the wave: slices far to near, banded across the face, striped along the line
    const edges = [-3.2, -1.4, -0.5, 0, 0.18, 0.36, 0.54, 0.72, 0.88, 1.0];
    const slices = []; for (let dz = 1.2; dz < 150; dz *= 1.11) slices.push(camS + dz);
    const quad = (a, c, e, g, col) => { b.fillStyle = col; b.beginPath(); b.moveTo(Math.round(a[0]), Math.round(a[1])); b.lineTo(Math.round(c[0]), Math.round(c[1])); b.lineTo(Math.round(e[0]), Math.round(e[1])); b.lineTo(Math.round(g[0]), Math.round(g[1])); b.closePath(); b.fill(); };
    const rowAt = sv => edges.map(e => { const w = P(sv, e); return proj(sv, w[0], w[1]); });
    let far = rowAt(slices[slices.length - 1]);
    const barrelLen = d.barrelMm / 1000, mouth = view.foam + barrelLen;
    for (let i = slices.length - 2; i >= 0; i--) {
      const sv = slices[i], near = rowAt(sv), stripe = (Math.floor(sv / 3) & 1);
      const white = sv < view.foam;
      for (let k = 0; k < edges.length - 1; k++) {
        let col;
        if (edges[k] < 0) col = PAL.sea[stripe];
        else if (white) col = (k + Math.floor(sv * 1.3)) % 3 === 0 ? PAL.foamShade : PAL.foam;
        else col = PAL.face[Math.min(PAL.face.length - 1, k - 3)][stripe];
        quad(far[k], far[k + 1], near[k + 1], near[k], col);
      }
      // lip: bright edge, thicker when near; feathering spray off the top
      const L0 = far[edges.length - 1], L1 = near[edges.length - 1], th = Math.max(1, Math.round(0.16 * L1[2]));
      if (!white) { quad([L0[0], L0[1]], [L0[0], L0[1] - Math.max(1, Math.round(0.16 * L0[2]))], [L1[0], L1[1] - th], [L1[0], L1[1]], PAL.lip);
        // back of the wave falling away behind the lip
        quad([L0[0], L0[1] - 1], [L0[0] - 3 * L0[2], L0[1] + 1.2 * L0[2]], [L1[0] - 3 * L1[2], L1[1] + 1.2 * L1[2]], [L1[0], L1[1] - 1], '#123a58'); }
      else { b.fillStyle = PAL.foam; for (let q = 0; q < 3; q++) b.fillRect(Math.round(lerp(L1[0], near[4][0], q / 3) + Math.sin(sv * 3 + q + st.tick * 0.2) * 2), Math.round(lerp(L1[1], near[4][1], q / 3)) - Math.round(1.4 * L1[2]), Math.min(9, Math.max(2, Math.round(1.6 * L1[2]))), Math.min(7, Math.max(2, Math.round(1.4 * L1[2])))); }
      far = near;
    }
    // barrel: the lip thrown out over the face between the foam and the mouth, drawn after the face so it
    // sits on top of it; the camera is on the shore side, so you look in under it
    if (barrelLen > 0.5) {
      const roofPt = (sv, t) => { const top = P(sv, 1.0); return proj(sv, top[0] + Wf * 0.5 * t, top[1] * (1 + 0.1 * Math.sin(t * Math.PI) - 0.42 * t * t)); };
      const rs = slices.filter(sv => sv >= view.foam - 0.5 && sv <= mouth + 0.5);
      for (let i = rs.length - 2; i >= 0; i--) {
        for (let k = 0; k < 4; k++) quad(roofPt(rs[i + 1], k / 4), roofPt(rs[i + 1], (k + 1) / 4), roofPt(rs[i], (k + 1) / 4), roofPt(rs[i], k / 4), ['#1b8c93', '#17687f', '#164a6b', '#123a58'][k]);
        const e0 = roofPt(rs[i + 1], 1), e1 = roofPt(rs[i], 1); quad(e0, [e0[0], e0[1] + Math.max(1, 0.25 * e0[2])], [e1[0], e1[1] + Math.max(1, 0.25 * e1[2])], e1, PAL.lip);
      }
      if (rs.length) { const m = rs[rs.length - 1]; b.fillStyle = PAL.lip; for (let q = 0; q <= 8; q++) { const p = roofPt(m, q / 8); b.fillRect(Math.round(p[0]), Math.round(p[1]), Math.max(1, Math.round(0.3 * p[2])), Math.max(1, Math.round(0.3 * p[2]))); } }
    }
    // the curl pitching at the foam front
    if (view.foam > camS + 1.5) { const c0 = P(view.foam, 1), p0 = proj(view.foam + 0.3, c0[0], c0[1]), p1 = proj(view.foam + 0.3, c0[0] + Wf * 0.3, c0[1] * 0.55);
      b.fillStyle = PAL.lip; const n = 7; for (let q = 0; q <= n; q++) { const t = q / n, x = lerp(p0[0], p1[0], t), y = lerp(p0[1], p1[1], t) - Math.sin(t * Math.PI) * 1.6 * p0[2]; b.fillRect(Math.round(x), Math.round(y), Math.max(2, Math.round(0.7 * p0[2])), Math.max(2, Math.round(0.7 * p0[2]))); } }

    // ---- wake trail: where the board has carved
    this.trail.push({ s: view.s, h: hq, z: view.z }); if (this.trail.length > 46) this.trail.shift();
    for (let i = 0; i < this.trail.length - 2; i++) { const t = this.trail[i]; if (t.z > 0.05) continue; const w = P(t.s, t.h), p = proj(t.s, w[0], w[1] + 0.03); if (p[2] <= 0 || t.s - camS < 1) continue;
      b.fillStyle = i % 2 ? PAL.foam : PAL.foamShade; const sz = Math.max(1, Math.round(0.28 * p[2] * (0.4 + i / this.trail.length))); b.fillRect(Math.round(p[0]) - (sz >> 1), Math.round(p[1]), sz, Math.max(1, sz >> 1)); }

    // ---- surfer
    const g = proj(view.s, sp[0], sp[1] + view.z * 1.4), u = g[2], gx = Math.round(g[0]), gy = Math.round(g[1]);
    if (view.z > 0.05) { const s0 = proj(view.s, sp[0], sp[1]); b.fillStyle = 'rgba(10,30,50,0.45)'; b.fillRect(Math.round(s0[0] - 0.9 * u), Math.round(s0[1]), Math.round(1.8 * u), Math.max(1, Math.round(0.25 * u))); }
    const a = normAng(st.ang) / 1024 * 6.2832 + (st.mode === MODE.AIR ? view.rot / 10 * Math.PI / 180 : 0);
    const bx = -Math.sin(a), by = -Math.cos(a) * 0.5, L = 1.05 * u;          // heading 0 points into the screen; + turns left, up the face
    const nx = by * 0.55, ny = -bx * 0.28;
    const poly = (pts, col) => { b.fillStyle = col; b.beginPath(); pts.forEach((q, i) => i ? b.lineTo(Math.round(q[0]), Math.round(q[1])) : b.moveTo(Math.round(q[0]), Math.round(q[1]))); b.closePath(); b.fill(); };
    const W2 = 0.3 * u;
    poly([[gx + bx * L, gy + by * L], [gx + bx * L * 0.5 + nx * W2 * 2, gy + by * L * 0.5 + ny * W2 * 2 + 0], [gx - bx * L + nx * W2 * 1.6, gy - by * L + ny * W2 * 1.6], [gx - bx * L - nx * W2 * 1.6, gy - by * L - ny * W2 * 1.6], [gx + bx * L * 0.5 - nx * W2 * 2, gy + by * L * 0.5 - ny * W2 * 2]], PAL.boardEdge);
    poly([[gx + bx * L * 0.9, gy + by * L * 0.9 - 1], [gx + bx * L * 0.45 + nx * W2 * 1.5, gy + by * L * 0.45 + ny * W2 * 1.5 - 1], [gx - bx * L * 0.9 + nx * W2 * 1.2, gy - by * L * 0.9 + ny * W2 * 1.2 - 1], [gx - bx * L * 0.9 - nx * W2 * 1.2, gy - by * L * 0.9 - ny * W2 * 1.2 - 1], [gx + bx * L * 0.45 - nx * W2 * 1.5, gy + by * L * 0.45 - ny * W2 * 1.5 - 1]], PAL.board);
    const turnRate = normAng(st.ang - this.lastAng); this.lastAng = st.ang;
    const lean = Math.max(-1, Math.min(1, Math.sin(a) * 0.9 + turnRate * 0.05));
    const crouch = st.dragging ? 0.5 : st.inTube || st.floatT > 0 ? 0.55 : st.mode === MODE.MOVE ? 0.68 : 0.88;
    const px = Math.max(1, Math.round(0.2 * u));
    const pline = (x0, y0, x1, y1, w, col) => { b.fillStyle = col; const n = Math.max(1, Math.ceil(Math.max(Math.abs(x1 - x0), Math.abs(y1 - y0)))); for (let i = 0; i <= n; i++) b.fillRect(Math.round(lerp(x0, x1, i / n) - w / 2), Math.round(lerp(y0, y1, i / n) - w / 2), w, w); };
    // surf stance: feet along the board, hips above its middle, upper body leaning into the turn
    const ffx = gx + bx * L * 0.32, ffy = gy + by * L * 0.32 - 1, bfx = gx - bx * L * 0.42, bfy = gy - by * L * 0.42 - 1;
    const hipX = gx + lean * -0.25 * u, hipY = gy - 0.62 * u * crouch, shX = hipX - lean * 0.45 * u, shY = hipY - 0.62 * u * crouch;
    pline(bfx, bfy, hipX, hipY, px + 1, PAL.suit); pline(ffx, ffy, hipX, hipY, px + 1, PAL.suit);
    pline(hipX, hipY, shX, shY, px * 2 + 1, PAL.suit);
    pline(hipX - px, hipY, hipX + px, hipY, px, PAL.accent);
    const armOut = 0.55 * u, armDrop = st.dragging ? 0.5 * u : -0.05 * u;
    pline(shX, shY, shX - armOut, shY + 0.18 * u + (lean > 0 ? armDrop : 0) + lean * 0.2 * u, px, PAL.skin); pline(shX, shY, shX + armOut, shY + 0.18 * u + (lean < 0 ? armDrop : 0) - lean * 0.2 * u, px, PAL.skin);
    b.fillStyle = PAL.skin; b.fillRect(Math.round(shX - px), Math.round(shY - px * 2.6), px * 2, px * 2);
    b.fillStyle = PAL.hair; b.fillRect(Math.round(shX - px), Math.round(shY - px * 2.6) - 1, px * 2, Math.max(1, px));
    // continuous rail spray while the board is turning hard or dragging
    if (!this.opts.reduced && st.mode !== MODE.AIR && (Math.abs(turnRate) > 5 || st.dragging) && this.parts.length < 400) for (let q = 0; q < 4; q++) this.emit(gx - bx * L * 0.8, gy - by * L * 0.8, turnRate > 0 ? 1 : -1, 40 + Math.abs(turnRate) * 3, u);
    this.gpos = { x: gx, y: gy, u, bx, by, L };

    // ---- spray particles (buffer space)
    for (const p of this.parts) { p.t += dt; p.x += p.vx * dt; p.y += p.vy * dt; p.vy += 170 * dt; b.fillStyle = p.t > p.life * 0.6 ? PAL.foamDark : p.t > p.life * 0.3 ? PAL.foamShade : PAL.foam; b.fillRect(Math.round(p.x), Math.round(p.y), p.sz, p.sz); }
    this.parts = this.parts.filter(p => p.t < p.life);

    // ---- blit, crisp
    const ctx = this.ctx, W = this.W, H = this.H, sc = Math.max(W / BW, H / BH), dw = BW * sc, dh = BH * sc, ox = (W - dw) / 2, oy = (H - dh) / 2;
    ctx.imageSmoothingEnabled = false; ctx.drawImage(this.buf, ox, oy, dw, dh);
    // ---- HUD
    const fpx = Math.max(12, Math.round(H * 0.05));
    ctx.font = `900 ${fpx * 1.5}px "Courier New", monospace`; ctx.textAlign = 'left';
    ctx.fillStyle = '#2b1055'; ctx.fillText((d.score / 1000).toFixed(1), 20, fpx * 2 + 3); ctx.fillStyle = '#fcd265'; ctx.fillText((d.score / 1000).toFixed(1), 17, fpx * 2);
    const bw = Math.min(240, W * (pt ? 0.6 : 0.28)), bxh = W - bw - 20, byh = H - 30, fr = Math.min(1, d.trackMmps / d.vCap);
    ctx.fillStyle = '#2b1055'; ctx.fillRect(bxh - 3, byh - 3, bw + 6, 18); ctx.fillStyle = ['#63d6c0', '#fcd265', '#ff5d7a'][d.tier]; ctx.fillRect(bxh, byh, Math.round(bw * fr), 12);
    ctx.fillStyle = '#f4fff9'; for (const t of d.tierSpeeds.slice(1)) ctx.fillRect(bxh + bw * t / d.vCap - 1, byh - 3, 3, 18);
    ctx.fillStyle = ['#63d6c0', '#fcd265', '#ff5d7a'][d.tier]; ctx.fillRect(bxh + bw * Math.min(1, d.carryMmps / d.vCap) - 2, byh - 7, 4, 26);   // the speed you are carrying into the next trick
    ctx.textAlign = 'center';
    for (const p of this.pops) { p.t += dt; const y = oy + (p.y - p.t * 26) * sc, x = ox + p.x * sc; ctx.globalAlpha = Math.max(0, 1 - p.t / 1.2); ctx.font = `900 ${Math.round(fpx * p.size)}px "Courier New", monospace`; ctx.fillStyle = '#2b1055'; ctx.fillText(p.text, x + 3, y + 3); ctx.fillStyle = p.color; ctx.fillText(p.text, x, y); }
    ctx.globalAlpha = 1; this.pops = this.pops.filter(p => p.t < 1.2);
  }

  emit(x, y, side, power, u) {
    const ang = -Math.PI / 2 + side * (0.5 + Math.random() * 0.7), v = power * (0.5 + Math.random());
    this.parts.push({ x, y, vx: Math.cos(ang) * v, vy: Math.sin(ang) * v, t: 0, life: 0.35 + Math.random() * 0.45, sz: Math.random() < 0.3 ? 3 : Math.random() < 0.6 ? 2 : 1 });
  }
  fan(n, power, side) { const g = this.gpos; if (!g) return; for (let i = 0; i < n; i++) this.emit(g.x - g.bx * g.L * 0.6 + (Math.random() - 0.5) * 4, g.y - g.by * g.L * 0.6, side * (0.3 + Math.random()), power, g.u); }
  pop(text, color, size = 1) { const g = this.gpos; if (g) this.pops.push({ x: g.x, y: g.y - 34 - this.pops.length * 9, t: 0, text, color, size }); }

  onEvents(events) {
    for (const e of events) {
      if (e.type === 'trick_hit') { this.fan(130 + e.tier * 70, 120 + e.tier * 35, -1); this.fan(30, 70, 1); this.pop(e.name.toUpperCase(), ['#bff3e0', '#fcd265', '#ff5d7a'][e.tier], 1.1); this.shake = 2 + e.tier * 2; }
      else if (e.type === 'trick_scored') this.pop(e.name.toUpperCase() + ' +' + (e.pointsMilli / 1000).toFixed(1), '#f4fff9', 0.9);
      else if (e.type === 'trick_extended') this.pop(e.name.toUpperCase(), '#ff5d7a', 1);
      else if (e.type === 'air_started') { this.fan(60, 110, -1); this.pop(e.name.toUpperCase(), ['#bff3e0', '#fcd265', '#ff5d7a'][e.tier], 1.1); }
      else if (e.type === 'air_landed') { this.fan(50, 80, 1); this.fan(50, 80, -1); this.shake = 4; }
      else if (e.type === 'animation_too_big') this.pop('WAVE TOO SMALL', '#bff3e0', 0.8);
      else if (e.type === 'swipe_missed') this.pop('CLIMB FIRST', '#bff3e0', 0.8);
      else if (e.type === 'tube_entered') this.pop('BARRELED', '#fcd265', 1.1);
      else if (e.type === 'tube_exited') this.pop('+' + (e.pointsMilli / 1000).toFixed(1), '#fcd265', 1);
      else if (e.type === 'fell') { this.fan(160, 120, 1); this.fan(160, 120, -1); this.pop('WIPEOUT', '#ff5d7a', 1.3); this.shake = 8; }
    }
  }
}
