// Contact sheet of moves: one row per move, FS row then BS row, every frame (keys and in-betweens).
import fs from 'node:fs';
import G from '/home/user/surf-game/tools/art/sprites/rig.mjs';
import { MOVES, poseFor, renderOpts } from '/home/user/surf-game/tools/art/sprites/poses.mjs';
import { encodeRGB } from '/home/user/surf-game/tools/art/sprites/png.mjs';
const ids = process.argv[3] ? process.argv[3].split(',') : Object.keys(MOVES).filter(k => MOVES[k].opportunity >= 100);
const S = 64, CW = 104, CH = 96, LOOK = { ...G.LOOK };
const maxF = Math.max(...ids.map(i => MOVES[i].kinds.filter(k=>k==='key').length));
const W = CW * maxF, H = CH * ids.length * 2;
const rgb = new Uint8Array(W * H * 3);
for (let i = 0; i < W * H; i++) { rgb[i * 3] = 0x1C; rgb[i * 3 + 1] = 0x6A; rgb[i * 3 + 2] = 0x78; }
const hex = h => [parseInt(h.slice(1, 3), 16), parseInt(h.slice(3, 5), 16), parseInt(h.slice(5, 7), 16)];
ids.forEach((id, r) => ['FS', 'BS'].forEach((side, si) => MOVES[id].frames.filter((f,i)=>MOVES[id].kinds[i]==='key').forEach((col, c) => {
  const cv = G.sprite(poseFor(col, side), LOOK, S, renderOpts(col, side));
  const ox = c * CW + CW / 2, oy = (r * 2 + si) * CH + CH * 0.62;
  const key = true;
  for (let y = 0; y < cv.h; y++) for (let x = 0; x < cv.w; x++) {
    const part = cv.part[y * cv.w + x]; if (!part || part === 'shadow' || part === 'fx') continue;
    const X = Math.round(ox - cv.ox + x), Y = Math.round(oy - cv.oy + y); if (X < c * CW || X >= (c + 1) * CW || Y < (r * 2 + si) * CH || Y >= (r * 2 + si + 1) * CH) continue;
    const k = (Y * W + X) * 3, col2 = hex(G.color(part + ':' + cv.tone[y * cv.w + x], LOOK));
    rgb[k] = col2[0]; rgb[k + 1] = col2[1]; rgb[k + 2] = col2[2];
  }
  if (key) for (let x = c * CW; x < (c + 1) * CW; x++) { const k = (((r * 2 + si) * CH) * W + x) * 3; rgb[k] = 255; rgb[k + 1] = 210; rgb[k + 2] = 90; }
})));
fs.writeFileSync(process.argv[2], encodeRGB(W, H, rgb));
console.log(ids.join(' '));
