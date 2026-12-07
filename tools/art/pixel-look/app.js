// SURF.EXE pixel look v2: whole scene rendered at low resolution (130 x 282 art px, 3 pt each) with limited palettes.
const R1 = window.RIG1, MOVES = window.MOVES;
const W = 130, H = 282, PX = 3, S = 40;
const PAL = {
  day: { sky: ['#7EC8F0', '#9ED6F4', '#C2E6F8', '#E4F5FC'], cloud: ['#FFFFFF', '#D8EEF8'], sea: ['#2160A8', '#2C74BC', '#3B8ACB'],
    face: ['#0F2E5C', '#143E78', '#1A5194', '#2366AE', '#2F7EC4', '#4096D4', '#58AEE0'], dash: ['#6CC0EA', '#9AD8F2', '#2A6AB0'],
    flat: ['#3C9AD6', '#58B2E2', '#7CC8EC'], foam: ['#FFFFFF', '#E6FBFF', '#A8E8F8', '#5FB6E6'], ink: '#0B2448', sun: '#FFF6D0', glint: '#E6FBFF' },
  gold: { sky: ['#56688A', '#A8707A', '#E08A5C', '#F4B46A'], cloud: ['#F6C27A', '#D9806A'], sea: ['#2A3F66', '#34587A', '#3F6E86'],
    face: ['#132A44', '#183652', '#1F4762', '#285A72', '#346E80', '#46848C', '#5E9A98'], dash: ['#F4C47A', '#FFE6A8', '#2C4C66'],
    flat: ['#4A7E8C', '#5E9294', '#7AA8A0'], foam: ['#FFF4DC', '#F2E2C8', '#B8C8C8', '#7A98A4'], ink: '#101E34', sun: '#FFF2B0', glint: '#FFE6A8' },
};
let pal = 'day', speed = 0.7, playing = true, moveSel = null;
const hex = h => [parseInt(h.slice(1, 3), 16), parseInt(h.slice(3, 5), 16), parseInt(h.slice(5, 7), 16)];
const P = {}; for (const k in PAL) { P[k] = {}; for (const [n, v] of Object.entries(PAL[k])) P[k][n] = Array.isArray(v) ? v.map(hex) : hex(v); }
function rnd(s) { return () => { s = (s * 1103515245 + 12345) & 0x7fffffff; return s / 0x7fffffff; }; }
const hsh = (a, b) => { let h = (a * 374761393 + b * 668265263) | 0; h = (h ^ (h >>> 13)) * 1274126177 | 0; return ((h ^ (h >>> 16)) >>> 0) / 4294967296; };

// geometry: horizon, vanishing point down the line (upper right), crest and trough lines
const HOR = 70, VP = [150, 64];
const crestY = x => 112 + (VP[1] - 112) * (x / VP[0]) ** 1.0;          // lip line, rises toward VP
const troughY = x => 212 + (VP[1] - 212) * (x / VP[0]) ** 0.9;       // bottom of the face
let scroll = 0, tms = 0;
const FLOW = (x, y) => Math.log(Math.hypot(VP[0] - x, VP[1] - y) + 2) * 100; // grows toward the camera
const LANE = (x, y) => Math.atan2(y - VP[1], VP[0] - x);
const FD = [-0.5, -0.866];                                         // flow direction: up and to the left
const ALONG = (x, y) => x * FD[0] + y * FD[1], ACROSS = (x, y) => -x * FD[1] + y * FD[0];
// how hard the lip is breaking at x: full behind and around the surfer, fading to a clean shoulder down the line
const BRK = x => { const t = Math.max(0, Math.min(1, (118 - x) / 62)); return t * t * (3 - 2 * t); };
const buf = new Uint8ClampedArray(W * H * 4);
const mask = new Uint8Array(W * H);
const putF = (x, y, c) => { x |= 0; y |= 0; if (x < 0 || y < 0 || x >= W || y >= H) return; put(x, y, c); mask[y * W + x] = 1; };
const put = (x, y, c, a = 255) => { x |= 0; y |= 0; if (x < 0 || y < 0 || x >= W || y >= H) return; const i = (y * W + x) * 4; buf[i] = c[0]; buf[i + 1] = c[1]; buf[i + 2] = c[2]; buf[i + 3] = a; };

function drawWorld() {
  const p = P[pal]; mask.fill(0);
  // sky with blocky cloud clusters
  for (let y = 0; y < HOR; y++) for (let x = 0; x < W; x++) {
    const b = Math.min(3, Math.floor((y + (hsh(x >> 2, y >> 1) > .7 ? 2 : 0)) / HOR * 4));
    let c = p.sky[3 - b];
    const cl = hsh((x + (tms / 400 | 0)) >> 3, y >> 2) + hsh(x >> 4, y >> 3) * .6;
    if (y > 10 && y < HOR - 14 && cl > 1.3) c = p.cloud[cl > 1.48 ? 0 : 1];
    put(x, y, c);
  }
  if (pal === 'gold') for (let y = HOR - 9; y < HOR; y++) for (let x = 70; x < 92; x++) if (Math.hypot(x - 81, (y - HOR + 1) * 1.3) < 9) put(x, y, p.sun);
  // far sea: horizontal dash rows
  for (let y = HOR; y < H; y++) for (let x = 0; x < W; x++) {
    const r = (y - HOR) / (H - HOR), base = p.sea[Math.min(2, Math.floor(r * 3))];
    const d = hsh(((x + (y * 7)) / (3 + r * 6)) | 0, y);
    put(x, y, d > .86 ? p.dash[0] : d < .08 ? p.dash[2] : base);
    if (pal === 'gold' && Math.abs(x - 81) < 6 + r * 10 && d > .6) put(x, y, p.glint);
  }
  // flat water in front of the face (lower area), dashes scroll toward the camera with speed
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    if (y < troughY(x)) continue;
    const r = Math.min(1, (y - troughY(x)) / 60), base = p.flat[Math.min(2, Math.floor(r * 3))];
    const row = Math.floor((y - scroll * .5) / 3), d = hsh(Math.floor((x + row * 5) / (5 + r * 6)), row);
    put(x, y, (y - scroll * .5 | 0) % 3 === 0 && d > .9 ? p.dash[1] : (y - scroll * .5 | 0) % 3 === 0 && d < .05 ? p.face[5] : base);
  }
  // ---- the wave, built from its anatomy (your references, mirrored: curl behind the surfer on the left, shoulder right) ----
  // XC: where the lip starts to pitch. Left of it the lip has thrown out and hangs as a curtain (the barrel);
  // right of it the crest is still standing and gets lower and cleaner toward the shoulder.
  const XC = 40;
  const pitch = x => Math.max(0, Math.min(1, (XC - x) / XC));
  const drop = x => { const q = pitch(x); return 62 * (1 - (1 - q) * (1 - q)) * (.85 + .15 * Math.sin(q * 3)); }; // C-shaped hook                  // how far the thrown lip has fallen
  const roll = x => { const t = Math.max(0, Math.min(1, (120 - x) / (120 - XC))); return t * t * (3 - 2 * t); }; // breaking energy
  // face: one flow. Water draws up from the trough and curls into the lip, so the face lines start long and flat
  // down the line and bend up toward the curl; their dashes slide along the lines up and to the left.
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const c0 = crestY(x), t0 = troughY(x);
    if (y < c0 || y >= t0) continue;
    const f = (y - c0) / (t0 - c0);                                // 0 at the crest, 1 at the trough
    const near = Math.max(0, 1 - Math.hypot((x - XC) / 50, f * 1.6)); // pocket under the lip, near the curl
    let bi = Math.min(6, Math.floor(Math.pow(f, .7) * 5 + 1.5) - Math.round(near * 2.5));
    bi = Math.max(0, bi);
    let c = p.face[bi];
    const bend = .62 * Math.pow((W + 30 - x) / (W + 30), 2.2);
    const L = f + bend, lf = L * 24, band = Math.floor(lf), fr = lf - band;
    if (fr < .26 + f * .12) {
      const len = 12 + f * 16, seg = Math.floor((x + scroll * (1.1 + f)) / len);
      const h = hsh(band, seg);
      if (h > .66) c = f > .62 ? p.foam[h > .85 ? 0 : 2] : p.face[Math.min(6, bi + 2)];
    }
    put(x, y, c);
  }
  // standing crest and lip roll (right of the curl): a rising band of water, white roll on top where it is breaking
  for (let x = XC - 2; x < W + 4; x++) {
    const c0 = crestY(x), br = roll(x);
    const hw = 2 + Math.round(4 * br);
    for (let k = 1; k <= hw; k++) put(x, c0 - k, p.face[k > hw - 1 ? 4 : 2]);
    put(x, c0 - hw - 1, p.ink);
    if (br < .05) continue;
    const th = 2 + 9 * br;
    for (let k = -hw - th; k < -hw + 3; k++) {
      const y = c0 + k, up = (-hw - k) / th;
      const sx = Math.floor(x + scroll * 1.3), sy = Math.floor(y + scroll * .8);
      const n = hsh(sx >> 3, sy >> 3) * .7 + hsh(sx >> 2, sy >> 2) * .5;
      if (n > .5 + up * .8 + (1 - br) * .5) putF(x, y, n > 1 ? p.foam[0] : n > .8 ? p.foam[1] : p.foam[2]);
    }
  }
  // the thrown lip (barrel curtain) left of XC: hangs from the crest, light where the sun comes through,
  // streaks falling with the water, a white roll on top and the impact foam where it lands
  for (let x = -2; x < XC; x++) {
    const c0 = crestY(x), d = drop(x), lead = c0 + d;
    for (let y = Math.floor(c0 - 6); y < lead; y++) {
      const g = (y - c0) / Math.max(1, d);                         // 0 top of curtain, 1 leading edge
      let c = p.face[g < .15 ? 5 : g < .6 ? 4 : 3];
      const st = hsh(x, Math.floor((y - scroll * 1.6) / 14));  // falling streaks
      if (st > .86) c = p.face[6]; else if (st < .05) c = p.face[3];
      if (y < c0) { const n = hsh(Math.floor(x + scroll * 1.3) >> 1, (y | 0) >> 1); if (n < .45) continue; putF(x, y, n > .8 ? p.foam[0] : p.foam[1]); continue; }
      put(x, y, c);
    }
    // inside edge of the curtain: dark shadow line where the tube opens
    put(x + 1, lead - 1, p.face[0]); put(x + 1, lead, p.face[0]);
  }
  // explosion + whitewater: the lip lands, blows foam up and rolls toward the camera behind the surfer
  for (let y = 40; y < H; y++) for (let x = -2; x < 60; x++) {
    const lead = crestY(Math.min(x, XC)) + drop(Math.min(x, XC));
    const wob = 4 * Math.sin(y * .09 - tms / 300);
    const edgeX = XC - 4 + (y - 170) * .12 + wob;                  // right edge of the whitewater
    const inBlast = x < XC - 2 && y > lead - 10 && y < lead + 16;  // impact zone right under the curtain
    const inWash = y > 168 && x < edgeX - (y > 215 ? 0 : (215 - y) * .2);
    // spray blown up over the top near the curl
    const inPuff = x < XC + 4 && y < crestY(x) - 1 && y > crestY(x) - 40 * Math.pow(Math.max(0, 1 - x / (XC + 4)), .7);
    if (!inBlast && !inWash && !inPuff) continue;
    const sx = x + (scroll * .3 | 0), sy = y - (scroll * (inPuff ? -.9 : .6) | 0);
    const n = hsh(sx >> 3, sy >> 3) * .7 + hsh(sx >> 2, sy >> 2) * .5;
    const cut = inPuff ? .55 + (crestY(x) - y) / 40 * .6 : inBlast ? .35 + Math.abs(y - lead) / 30 : (edgeX - x < 5 ? .3 : -1);
    if (n < cut && x > 2) continue;
    putF(x, y, n > .78 ? p.foam[0] : n > .55 ? p.foam[1] : p.foam[2]);
  }
  // same rule as the rider: every foam cluster gets the dark ink outline where it meets water (not against sky)
  for (let y = HOR + 1; y < H - 1; y++) for (let x = 1; x < W - 1; x++) {
    const i = y * W + x; if (mask[i]) continue;
    if (mask[i - 1] || mask[i + 1] || mask[i - W] || mask[i + W]) put(x, y, p.ink);
  }
  // lip line: a 1 px ink edge under the crest where the face starts, like the rider's outline
}

// ---------- rider ----------
const cache = new Map();
function riderSprite(f) {
  const key = f.c + '|' + f.o.goofy;
  if (cache.has(key)) return cache.get(key);
  const cv = R1.sprite(f.p, { skin: 'skinTan', hair: 'mop', hairCol: 'hairBrown', shortsCol: 'coral' }, S, Object.assign({}, f.o, { noFx: 1 }));
  cache.set(key, cv); return cv;
}
const PH = { trim: 700, swing: 420, regather: 180, boost: 300, pump: 300, hold: 1300, fall: 320, gone: 700 };
const PATH = {
  trim: u => [0, 0], bottom_turn: u => [-6 * Math.sin(u * 3.14), 26 * Math.sin(u * 3.14)],
  snap: u => [4 * Math.sin(u * 3.14), -58 * Math.sin(Math.min(1, u * 1.4) * 1.57) * (1 - Math.max(0, u - .55) / .45)],
  cutback: u => [-14 * Math.sin(u * 3.14), -16 * Math.sin(u * 3.14)], carve: u => [-8 * Math.sin(u * 3.14), -28 * Math.sin(u * 3.14)],
  air: u => [4 * u, -84 * Math.sin(u * 3.14)], floater: u => [6 * u, -62 * Math.sin(Math.min(1, u * 1.2) * 1.57) * (1 - Math.max(0, u - .7) / .3)],
  pump: u => [0, -6 * Math.sin(u * 6.28)], hand_drag: u => [0, -6],
};
const REEL = ['trim', 'pump', 'bottom_turn', 'snap', 'trim', 'bottom_turn', 'cutback', 'trim', 'carve', 'bottom_turn', 'air', 'trim', 'bottom_turn', 'floater', 'trim', 'hand_drag'];
let ri = 0, fi = 0, ft = 0, toast = null;
const parts = []; let emit = 0;
// spray heading per move (radians, screen space, up = negative): trail and snaps throw up and back toward the camera,
// bottom turns throw out toward the flats, cutbacks and carves throw toward the open face
const SPRAY_DIR = { snap: -2.2, floater: -2.3, air: -2.4, bottom_turn: 2.55, cutback: -0.9, carve: -1.1, pump: -2.55, hand_drag: -2.7, trim: -2.55 };
function curMove() { return moveSel || REEL[ri % REEL.length]; }
function frames() { return MOVES[curMove()].FS; }
function dur(f) { const n = frames().filter(q => q.ph === f.ph).length; return (PH[f.ph] || 300) / n; }
function stepRider(dt) {
  ft += dt; const fr = frames();
  if (ft >= dur(fr[fi])) { ft = 0; fi++; if (fi >= fr.length) { fi = 0; if (!moveSel) ri++; const m = curMove(); if (NAMES[m]) toast = { t: 0, s: NAMES[m] }; } }
}
const NAMES = { snap: 'SNAP', cutback: 'CUTBACK', carve: 'POWER CARVE', air: 'STRAIGHT AIR', floater: 'FLOATER', bottom_turn: 'BOTTOM TURN' };
function drawRider() {
  const p = P[pal], fr = frames(), f = fr[fi];
  const total = fr.reduce((a, q) => a + dur(q), 0); let done = 0; for (let i = 0; i < fi; i++) done += dur(fr[i]);
  const u = Math.min(1, (done + ft) / total), pt = (PATH[curMove()] || PATH.trim)(u);
  const cx = 58 + pt[0] * .7, cy = 178 + pt[1] * .7, cv = riderSprite(f);
  // tail position in art px
  const tx = cx + cv.tail[0] * S, ty = cy + cv.tail[1] * S;
  // board spray: continuous, rate and size scale with speed; burst on the swing
  if (playing) {
    const swing = f.ph === 'swing' || f.ph === 'regather';
    emit += speed * speed * 9 + (swing ? speed * 16 : 0);
    const n = Math.floor(emit); emit -= n;
    const R = Math.random, dirA = swing ? (SPRAY_DIR[curMove()] ?? -2.5) : -2.55;
    for (let i = 0; i < n; i++) {
      const a = dirA + (R() - .5) * (swing ? .55 : .3);          // always the same way for a given move
      const v = (.4 + R() * 1.1) * (0.6 + speed * 1.6);
      parts.push({ x: tx + (R() - .5) * 2, y: ty + (R() - .5) * 2, vx: Math.cos(a) * v, vy: Math.sin(a) * v * (swing ? 1.5 : .8), a: 0, life: 12 + R() * 26 * speed, big: R() < (swing ? .3 : .12) });
    }
  }
  // shadow + sprite
  for (let y = 0; y < cv.h; y++) for (let x = 0; x < cv.w; x++) {
    const part = cv.part[y * cv.w + x]; if (!part) continue;
    const X = Math.round(cx - cv.ox + x), Y = Math.round(cy - cv.oy + y);
    if (part === 'shadow') { put(X, Y, p.face[0]); continue; }
    put(X, Y, hex(R1.color(part + ':' + cv.tone[y * cv.w + x], cv.look)));
  }
  for (const q of parts) { if (playing) { q.x += q.vx; q.y += q.vy; q.vy += .12; q.vx *= .94; q.x -= speed * .7; q.y += speed * .45; q.a++; } }
  for (let i = parts.length - 1; i >= 0; i--) if (parts[i].a > parts[i].life) parts.splice(i, 1);
  for (const q of parts) { const c = q.a > q.life * .6 ? p.foam[2] : q.a > q.life * .3 ? p.foam[1] : p.foam[0]; put(q.x, q.y, c); if (q.big && q.a < 6) { put(q.x + 1, q.y, c); put(q.x, q.y + 1, c); put(q.x + 1, q.y + 1, c); } }
}

let last = 0;
function frame(t) {
  const dt = Math.min(50, t - (last || t)); last = t;
  if (playing) { tms += dt; scroll += dt * .03 * (0.3 + speed * 1.7); stepRider(dt); }
  drawWorld(); drawRider();
  const c = document.getElementById('scr'), x = c.getContext('2d');
  x.putImageData(new ImageData(buf, W, H), 0, 0);
  if (toast) { toast.t += dt; const a = Math.max(0, 1 - toast.t / 1300); x.globalAlpha = a; x.font = '8px Silkscreen, monospace'; x.textAlign = 'center'; x.fillStyle = '#0B2448'; x.fillText(toast.s, 66, 25); x.fillStyle = '#FCD265'; x.fillText(toast.s, 65, 24); x.globalAlpha = 1; if (a <= 0) toast = null; }
  requestAnimationFrame(frame);
}
function seg(id, opts, get, set) {
  const el = document.getElementById(id); el.innerHTML = '';
  for (const [v, l] of opts) { const b = document.createElement('button'); b.textContent = l; if (get() === v) b.className = 'on'; b.onclick = () => { set(v); fi = 0; ft = 0; seg(id, opts, get, set); }; el.appendChild(b); }
}
window.addEventListener('load', () => {
  seg('ctlPal', [['day', 'Daytime blue'], ['gold', 'Golden hour']], () => pal, v => pal = v);
  seg('ctlMove', [[null, 'Ride reel'], ['trim', 'Trim'], ['bottom_turn', 'Bottom turn'], ['snap', 'Snap'], ['cutback', 'Cutback'], ['carve', 'Carve'], ['air', 'Air'], ['floater', 'Floater']], () => moveSel, v => moveSel = v);
  const sp = document.getElementById('speed'), so = document.getElementById('speedOut');
  sp.oninput = () => { speed = sp.value / 100; so.textContent = Math.round(speed * 100) + '%'; }; sp.oninput();
  const pb = document.getElementById('pause'); pb.onclick = () => { playing = !playing; pb.textContent = playing ? 'Pause' : 'Play'; };
  requestAnimationFrame(frame);
});
