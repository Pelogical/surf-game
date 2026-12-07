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
  if (ft >= dur(fr[fi])) { ft = 0; fi++; if (fi >= fr.length) { fi = 0; if (!moveSel) ri++; const m = curMove(); if (NAMES[m] || (MOVES[m] && MOVES[m].trick)) toast = { t: 0, s: NAMES[m] || MOVES[m].name.toUpperCase() }; } }
}
const NAMES = { snap: 'SNAP', cutback: 'CUTBACK', carve: 'POWER CARVE', air: 'STRAIGHT AIR', floater: 'FLOATER', bottom_turn: 'BOTTOM TURN' };