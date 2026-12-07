// SURF.EXE base look. Renders the rider live with the code rig (current approved RIG1, final candidate RIG2).
const MOVES = window.MOVES, R1 = window.RIG1, R2 = window.RIG2;
const S = 76;
const hex = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16));
const cache = new Map();
function render(G, pose, look, opts, key) {
  if (key && cache.has(key)) return cache.get(key);
  if (G === R1) { look = Object.assign({}, look); for (const k of ['shortsCol', 'suitCol', 'panelCol', 'gfxCol', 'gfx2Col']) if (look[k] && !R1.RAMP[look[k]]) look[k] = 'coral'; if (look.skin && !R1.RAMP[look.skin]) look.skin = 'skinTan'; }
  const cv = G.sprite(pose, look, S, Object.assign({ noFx: 1 }, opts));
  const c = document.createElement('canvas'); c.width = cv.w; c.height = cv.h;
  const x = c.getContext('2d'), im = x.createImageData(cv.w, cv.h);
  for (let i = 0; i < cv.part.length; i++) {
    const p = cv.part[i]; if (!p) continue;
    const [r, g, b] = hex(G.color(p + ':' + cv.tone[i], cv.look));
    im.data.set([r, g, b, p === 'shadow' ? 110 : 255], i * 4);
  }
  x.putImageData(im, 0, 0);
  let bx0 = cv.w, by0 = cv.h, bx1 = 0, by1 = 0;
  for (let i = 0; i < cv.part.length; i++) if (cv.part[i]) { const X = i % cv.w, Y = (i / cv.w) | 0; if (X < bx0) bx0 = X; if (X > bx1) bx1 = X; if (Y < by0) by0 = Y; if (Y > by1) by1 = Y; }
  const out = { c, ox: cv.ox, oy: cv.oy, tail: cv.tail, bb: [bx0, by0, bx1 + 1, by1 + 1] };
  if (key) cache.set(key, out);
  return out;
}

// ---------- outfits ----------
const BASE = { anat: 1, skin: 'skinTan', hair: 'mop', hairCol: 'hairBrown' };
const RAR = { Common: '#B9C2CF', Uncommon: '#5FD38A', Rare: '#4DA3FF', Epic: '#B66BFF', Legendary: '#FFB23F' };
const ITEMS = [
  { cat: 'Boardshorts', name: 'Classic long cut', rar: 'Common', look: { shorts: 'long', shortsCol: 'red' }, note: 'Shape only. Any colour.' },
  { cat: 'Boardshorts', name: 'Short cut', rar: 'Common', look: { shorts: 'short', shortsCol: 'navy' }, note: 'Shape only. Any colour.' },
  { cat: 'Boardshorts', name: 'Side piping', rar: 'Uncommon', look: { shorts: 'long', shortsCol: 'navy', pat: 'piping', accCol: 'white', acc2Col: 'red' }, note: 'Small design. Any colour.' },
  { cat: 'Boardshorts', name: 'Hibiscus', rar: 'Rare', look: { shorts: 'long', shortsCol: 'teal', pat: 'hibiscus', accCol: 'white', acc2Col: 'gold' }, note: 'Full print. Any colour.' },
  { cat: 'Boardshorts', name: 'Golden hour', rar: 'Epic', look: { shorts: 'long', shortsCol: 'violet', pat: 'sunset', accCol: 'orange', acc2Col: 'gold' }, note: 'Fixed colours.' },
  { cat: 'Boardshorts', name: 'Mainframe', rar: 'Legendary', look: { shorts: 'long', shortsCol: 'black', pat: 'circuit', accCol: 'cyan' }, anim: 1, note: 'Fixed colours. Animated glow.' },
  { cat: 'Wetsuit', name: 'Full suit', rar: 'Common', look: { suit: 'full', suitCol: 'black', panelCol: 'black' }, note: 'Shape only. Any colour.' },
  { cat: 'Wetsuit', name: 'Springsuit, colour arms', rar: 'Uncommon', look: { suit: 'spring', suitCol: 'navy', panelCol: 'coral' }, note: 'Small design. Any colour.' },
  { cat: 'Wetsuit', name: 'Reef camo', rar: 'Rare', look: { suit: 'full', suitCol: 'teal', panelCol: 'navy', suitPat: 'camo', accCol: 'navy', acc2Col: 'sand' }, note: 'Full print. Any colour.' },
  { cat: 'Head', name: 'Wetsuit hood', rar: 'Uncommon', look: { suit: 'full', suitCol: 'black', panelCol: 'black', head: 'hood' }, note: 'Goes with any suit.' },
  { cat: 'Board', name: 'Shortboard', rar: 'Common', look: { board: 'short', gfx: 'stripe' }, pose: 'carve', note: 'Free class. Quickest turns.' },
  { cat: 'Board', name: 'Midlength', rar: 'Common', look: { board: 'mid', gfx: 'dip', gfxCol: 'teal', gfx2Col: 'navy' }, pose: 'carve', note: 'Free class. Drawn-out lines.' },
  { cat: 'Board', name: 'Gun', rar: 'Common', look: { board: 'gun', gfx: 'slash', gfxCol: 'gold', gfx2Col: 'red' }, pose: 'carve', note: 'Free class. Big waves.' },
  { cat: 'Board', name: 'Longboard', rar: 'Common', look: { board: 'long', gfx: 'stripe', gfxCol: 'navy' }, pose: 'carve', note: 'Free class. Glide and nose.' },
];
let outfit = 0, model = 'final', tier = 1, stance = 'goofy-left', playing = true;

// ---------- ride reel ----------
const TIERS = [
  { name: 'Small', t: 1.0, spray: 10, shake: 1, lift: 0.8 },
  { name: 'Medium', t: 1.2, spray: 22, shake: 2, lift: 1.0 },
  { name: 'Large', t: 1.45, spray: 40, shake: 4, lift: 1.25 },
];
const NAMES = {
  bottom_turn: ['Bottom turn', 'Drawn bottom turn', 'Deep bottom turn'],
  snap: ['Re-entry', 'Snap', 'Layback hack'],
  cutback: ['Cutback', 'Roundhouse', 'Foam rebound'],
  carve: ['Rail carve', 'Power carve', 'Down carve'],
  floater: ['Foam climb', 'Floater', 'Long floater'],
  air: ['Straight air', 'Grab air', 'Tweaked air'],
  air_spin: ['Air reverse', 'Air reverse', 'Full rotation'],
  held_wrap: ['Wrap', 'Roundhouse wrap', 'Full roundhouse'],
  hand_drag: ['Hand drag', 'Hand drag', 'Hand drag'],
  tube: ['Tube ride', 'Deep tube', 'Deep tube'],
};
const PH = { trim: 600, swing: 420, regather: 180, boost: 300, pump: 300, hold: 1300, fall: 320, gone: 700, paddle: 350 };
// screen path per move: y offset (up is negative), x offset, in points, as a function of progress 0..1
const PATH = {
  trim: u => [0, 0], pump: u => [Math.sin(u * 6.28) * 6, -Math.sin(u * 6.28) * 14],
  bottom_turn: u => [-10 * Math.sin(u * 3.14), 70 * Math.sin(u * 3.14)],
  snap: u => [8 * Math.sin(u * 3.14), -150 * Math.sin(Math.min(1, u * 1.4) * 3.14 * 0.5) * (1 - Math.max(0, u - .55) / .45)],
  cutback: u => [-40 * Math.sin(u * 3.14), -40 * Math.sin(u * 3.14)],
  held_wrap: u => [-60 * Math.sin(u * 3.14), -30 * Math.sin(u * 3.14)],
  carve: u => [-25 * Math.sin(u * 3.14), -70 * Math.sin(u * 3.14)],
  floater: u => [20 * u, -170 * Math.sin(Math.min(1, u * 1.2) * 1.57) * (1 - Math.max(0, u - .7) / .3)],
  air: u => [10 * u, -230 * Math.sin(u * 3.14)],
  air_spin: u => [10 * u, -240 * Math.sin(u * 3.14)],
  hand_drag: u => [0, -20], tube: u => [0, -60], wipeout_over_top: u => [10 * u, -200 * u],
  wipeout_whitewater: u => [0, 0], takeoff: u => [0, 40 * (1 - u)], lineup_paddle: u => [0, 0],
};
const REEL = ['trim', 'bottom_turn', 'snap', 'trim', 'pump', 'bottom_turn', 'cutback', 'trim', 'carve', 'bottom_turn', 'air', 'trim', 'bottom_turn', 'floater', 'trim', 'bottom_turn', 'air_spin', 'trim', 'hand_drag'];
let reelMove = null; // when set, loop this move instead of the reel
let reelI = 0, frameI = 0, frameT = 0, last = 0, toast = null, shake = 0;
const particles = [];
const bg = new Image(); bg.src = window.BG;

function sideFor() { return stance === 'goofy-left' || stance === 'regular-right' ? 'FS' : 'BS'; }
function mirrored() { return stance.endsWith('right'); }
function curMove() { return reelMove || REEL[reelI % REEL.length]; }
function frames() { return MOVES[curMove()][sideFor()]; }
function frameDur(f) {
  const fr = frames(), n = fr.filter(q => q.ph === f.ph).length;
  const T = TIERS[tier];
  return (PH[f.ph] || 300) / n * (f.ph === 'trim' || f.ph === 'hold' ? 1 : T.t);
}
function look() { return Object.assign({}, BASE, model === 'final' ? {} : { anat: 0, skin: 'skinLight' }, ITEMS[outfit].look, ITEMS[outfit].anim ? { phase: (performance.now() / 1400) % 1 } : {}); }

function step(dt) {
  if (!playing) return;
  frameT += dt;
  const fr = frames();
  if (frameT >= frameDur(fr[frameI])) {
    frameT = 0; frameI++;
    const f = fr[frameI - 1];
    if (f && f.ph === 'swing' && (!fr[frameI] || fr[frameI].ph !== 'swing')) { shake = TIERS[tier].shake; }
    if (frameI >= fr.length) {
      frameI = 0;
      if (!reelMove) reelI++;
      const m = curMove(); if (NAMES[m]) toast = { text: NAMES[m][tier], t: 0 };
    }
  }
}

function draw() {
  const cvs = document.getElementById('phone'), x = cvs.getContext('2d');
  x.imageSmoothingEnabled = false;
  const sx = (Math.random() - .5) * shake * 2, sy = (Math.random() - .5) * shake * 2; shake *= 0.85; if (shake < .3) shake = 0;
  x.save(); x.translate(sx, sy);
  if (mirrored()) { x.save(); x.translate(390, 0); x.scale(-1, 1); x.drawImage(bg, 0, 0); x.restore(); } else x.drawImage(bg, 0, 0);
  const fr = frames(), f = fr[frameI], G = model === 'final' ? R2 : R1, lk = look();
  const total = fr.reduce((a, q) => a + frameDur(q), 0); let done = 0; for (let i = 0; i < frameI; i++) done += frameDur(fr[i]);
  const u = Math.min(1, (done + frameT) / total), pth = (PATH[curMove()] || PATH.trim)(u), L = TIERS[tier].lift;
  const key = [model, curMove(), sideFor(), frameI, outfit, lk.phase ? Math.floor(lk.phase * 12) : 0].join('|');
  const spr = render(G, f.p, lk, f.o, key);
  const m = mirrored(), cx = 205 + pth[0] * (m ? -1 : 1), cy = 470 + pth[1] * L;
  // particles from the tail during the swing
  if (playing && (f.ph === 'swing' || f.ph === 'regather') && f.c !== 'trim') {
    const n = Math.round(TIERS[tier].spray / 6);
    const tx = cx + (m ? -1 : 1) * spr.tail[0] * S * 2 * (f.o.goofy ? 1 : 1), ty = cy + spr.tail[1] * S * 2;
    for (let i = 0; i < n; i++) particles.push({ x: tx, y: ty, vx: (Math.random() - .5) * 6 + (m ? 2 : -2), vy: -Math.random() * 6 - 2, a: 0, big: Math.random() < .3 });
  }
  if (playing && (f.ph === 'trim' || f.ph === 'hold')) {
    const tx = cx + (m ? -1 : 1) * spr.tail[0] * S * 2, ty = cy + spr.tail[1] * S * 2;
    if (Math.random() < .6) particles.push({ x: tx, y: ty, vx: (m ? 1 : -1) * (1 + Math.random()), vy: Math.random() * .6, a: 0, big: 0 });
  }
  x.save(); x.translate(cx, cy); if (m) x.scale(-1, 1);
  x.drawImage(spr.c, -spr.ox * 2, -spr.oy * 2, spr.c.width * 2, spr.c.height * 2); x.restore();
  for (const p of particles) { p.x += p.vx; p.y += p.vy; p.vy += .35; p.vx *= .95; p.a++; }
  for (let i = particles.length - 1; i >= 0; i--) if (particles[i].a > 22) particles.splice(i, 1);
  for (const p of particles) { x.fillStyle = p.a > 12 ? '#BFF3E0' : '#F4FFF9'; const z = p.big && p.a < 10 ? 4 : 2; x.fillRect(Math.round(p.x / 2) * 2, Math.round(p.y / 2) * 2, z, z); }
  if (toast) {
    toast.t += 16; const a = Math.max(0, 1 - toast.t / 1400);
    x.globalAlpha = a; x.font = 'bold 22px "Press Start 2P", ui-monospace, monospace'; x.textAlign = 'center';
    x.fillStyle = '#1A1F3A'; x.fillText(toast.text.toUpperCase(), 197, 162); x.fillStyle = '#FCD265'; x.fillText(toast.text.toUpperCase(), 195, 160);
    x.globalAlpha = 1; if (a <= 0) toast = null;
  }
  x.restore();
  document.getElementById('nowmove').textContent = (NAMES[curMove()] ? NAMES[curMove()][tier] : curMove().replace('_', ' ')) + ' · ' + f.c.replace(/__/g, ' → ').replace(/_/g, ' ') + ' (' + f.ph + ')';
}

function loop(t) { const dt = Math.min(50, t - (last || t)); last = t; step(dt); draw(); requestAnimationFrame(loop); }

// ---------- cards ----------
function fit(x, spr, W, H, top, bottom, cut) {
  const [a, b, c, d0] = spr.bb, d = cut ? Math.round(d0 - (d0 - b) * cut) : d0, w = c - a, h = d - b, sc = Math.max(1, Math.floor(Math.min(W * 0.9 / w, (H - top - bottom) / h) * 2) / 2);
  x.imageSmoothingEnabled = false;
  x.drawImage(spr.c, a, b, w, h, Math.round((W - w * sc) / 2), Math.round(top + (H - top - bottom - h * sc) / 2), w * sc, h * sc);
}
function cardCanvas(item, model, phase) {
  const G = model === 'final' ? R2 : R1;
  const f = item.pose === 'carve' ? MOVES.bottom_turn.FS[2] : MOVES.trim.BS[0];
  const pose = f.p, opts = f.o;
  const lk = Object.assign({}, BASE, item.look, phase != null ? { phase } : {});
  return render(G, pose, lk, Object.assign({}, opts, { noShadow: 0 }), null);
}
function buildCards() {
  const wrap = document.getElementById('cards'); wrap.innerHTML = '';
  ITEMS.forEach((it, i) => {
    const d = document.createElement('button'); d.className = 'card' + (i === outfit ? ' on' : ''); d.style.setProperty('--rc', RAR[it.rar]);
    const c = document.createElement('canvas'); c.width = 150; c.height = 150; d.appendChild(c);
    d.insertAdjacentHTML('beforeend', `<div class="rar">${it.rar}</div><div class="nm">${it.name}</div><div class="ct">${it.cat}</div><div class="nt">${it.note}</div>`);
    d.onclick = () => { outfit = i; buildCards(); };
    wrap.appendChild(d); it._c = c;
  });
}
function drawCards(t) {
  for (const it of ITEMS) {
    if (!it._c) continue; if (it._drawn && !it.anim) continue;
    const spr = cardCanvas(it, 'final', it.anim ? (t / 1400) % 1 : null), x = it._c.getContext('2d');
    x.imageSmoothingEnabled = false; x.clearRect(0, 0, 150, 150);
    fit(x, spr, 150, 150, 6, 0, it.pose ? 0 : 0.3); it._drawn = 1;
  }
  requestAnimationFrame(drawCards);
}
// ---------- model sheet ----------
function buildSheet() {
  const keys = [['trim', 0, 'Trim'], ['bottom_turn', 1, 'Bottom turn'], ['snap', 2, 'Top turn pause'], ['carve', 2, 'Carve'], ['air', 2, 'Air'], ['tube', 0, 'Tube']];
  for (const [id, row] of [['sheetOld', 'current'], ['sheetNew', 'final']]) {
    const el = document.getElementById(id); el.innerHTML = '';
    for (const side of ['FS', 'BS']) for (const [mv, fi, label] of keys) {
      const f = MOVES[mv][side][Math.min(fi, MOVES[mv][side].length - 1)];
      const G = row === 'final' ? R2 : R1, lk = Object.assign({}, BASE, row === 'final' ? {} : { anat: 0, skin: 'skinLight' }, { shorts: 'long', shortsCol: 'red' });
      const spr = render(G, f.p, lk, f.o, null);
      const c = document.createElement('canvas'); c.width = 130; c.height = 150; const x = c.getContext('2d');
      fit(x, spr, 130, 150, 6, 6);
      const fig = document.createElement('figure'); fig.appendChild(c); fig.insertAdjacentHTML('beforeend', `<figcaption>${label}<br><span>${side === 'FS' ? 'frontside' : 'backside'}</span></figcaption>`); el.appendChild(fig);
    }
  }
}
// ---------- controls ----------
function seg(id, opts, get, set) {
  const el = document.getElementById(id); el.innerHTML = '';
  for (const [v, label] of opts) { const b = document.createElement('button'); b.textContent = label; if (get() === v) b.className = 'on'; b.onclick = () => { set(v); seg(id, opts, get, set); frameI = 0; frameT = 0; }; el.appendChild(b); }
}
function controls() {
  seg('ctlModel', [['final', 'Final model'], ['current', 'Current (approved Dec 4)']], () => model, v => model = v);
  seg('ctlTier', [[0, 'Small'], [1, 'Medium'], [2, 'Large']], () => tier, v => tier = v);
  seg('ctlStance', [['goofy-left', 'Goofy · left'], ['regular-left', 'Regular · left'], ['regular-right', 'Regular · right'], ['goofy-right', 'Goofy · right']], () => stance, v => stance = v);
  seg('ctlMove', [[null, 'Ride reel'], ['snap', 'Top turn'], ['cutback', 'Cutback'], ['carve', 'Carve'], ['held_wrap', 'Roundhouse'], ['floater', 'Floater'], ['air', 'Air'], ['air_spin', 'Air reverse'], ['tube', 'Tube'], ['hand_drag', 'Hand drag'], ['wipeout_over_top', 'Wipeout: over top'], ['wipeout_whitewater', 'Wipeout: white water']], () => reelMove, v => { reelMove = v; reelI = 0; });
  const pb = document.getElementById('pause'); pb.onclick = () => { playing = !playing; pb.textContent = playing ? 'Pause' : 'Play'; };
}
window.addEventListener('load', () => { controls(); buildCards(); buildSheet(); requestAnimationFrame(loop); requestAnimationFrame(drawCards); });
