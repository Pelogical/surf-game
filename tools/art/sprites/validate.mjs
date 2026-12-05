// Checks from briefs/sprite-pipeline-brief.md section 9. Rebuilds first (to time it), then checks the files on disk.
// Exits 1 on any failure. Usage: node tools/art/sprites/validate.mjs
import fs from 'node:fs';
import path from 'node:path';
import G from './rig.mjs';
import { DRAWINGS, SIDES, COLUMNS } from './poses.mjs';
import { decode } from './png.mjs';
import { build, OUT, CELL, N_INDICES, PART_ORDER, VARIANTS, renderCell } from './build.mjs';

const fails = [];
let passes = 0;
const check = (ok, msg) => { if (ok) passes++; else fails.push(msg); };
const dist = (a, b) => Math.hypot(...a.map((v, i) => v - b[i]));
const INK = PART_ORDER.indexOf('ink');

// 8a. Build time.
const { ms } = build({ log: () => {} });
check(ms < 60000, `build took ${ms} ms (limit 60000)`);

const manifest = JSON.parse(fs.readFileSync(path.join(OUT, 'manifest.json'), 'utf8'));
const [cw, ch] = CELL;

// 1, 5, 7: sheets on disk.
for (const v of VARIANTS) {
  const png = decode(fs.readFileSync(path.join(OUT, v.file)));
  const W = cw * COLUMNS.length, H = ch * SIDES.length;
  check(png.w === W && png.h === H, `${v.file}: size ${png.w}x${png.h}, expected ${W}x${H}`);
  check(png.colourType === 3 && png.bitDepth === 8, `${v.file}: not 8-bit indexed`);
  let maxIdx = 0;
  for (const x of png.data) if (x > maxIdx) maxIdx = x;
  check(maxIdx < N_INDICES, `${v.file}: uses index ${maxIdx} (allowed 0..${N_INDICES - 1})`);
  SIDES.forEach((side, r) => COLUMNS.forEach((col, c) => {
    const label = `${v.id} ${side} ${col}`;
    const at = (x, y) => (x < 0 || y < 0 || x >= cw || y >= ch) ? 0 : png.data[(r * ch + y) * W + c * cw + x];
    let filled = 0, edge = false, open = 0;
    for (let y = 0; y < ch; y++) for (let x = 0; x < cw; x++) {
      const k = at(x, y);
      if (!k) continue;
      filled++;
      if (x === 0 || y === 0 || x === cw - 1 || y === ch - 1) edge = true;
      const ink = Math.floor((k - 1) / 3) === INK;
      if (!ink && (!at(x - 1, y) || !at(x + 1, y) || !at(x, y - 1) || !at(x, y + 1))) open++;
    }
    check(filled > 0, `${label}: cell is empty`);
    check(!edge, `${label}: drawing touches the cell edge`);
    check(open === 0, `${label}: outline not closed (${open} non-ink pixels touch empty)`);
  }));
}

// 2, 6: pivot and mirror, from fresh canvases.
for (const v of VARIANTS) for (const side of SIDES) for (const col of COLUMNS) {
  const label = `${v.id} ${side} ${col}`;
  const cv = renderCell(v, col, side);
  check(cv.ox === manifest.pivot[0] && cv.oy === manifest.pivot[1], `${label}: pivot ${cv.ox},${cv.oy} != manifest ${manifest.pivot}`);
  const m = G.mirror(cv), n = (c) => c.part.filter(Boolean).length;
  check(n(m) === n(cv), `${label}: mirror has ${n(m)} filled pixels, original ${n(cv)}`);
  check(m.ox === cv.w - 1 - cv.ox && m.oy === cv.oy, `${label}: mirror pivot ${m.ox},${m.oy}, expected ${cv.w - 1 - cv.ox},${cv.oy}`);
}

// 3, 4: skeleton of every pose.
const within = (got, want, tol) => Math.abs(got - want) <= want * tol;
for (const col of COLUMNS) for (const side of SIDES) {
  const label = `${side} ${col}`, J = G.skeleton(DRAWINGS[col][side]);
  for (const s of ['F', 'B']) {
    const bones = { thigh: [J['h' + s], J['k' + s], 0.245], shin: [J['k' + s], J['a' + s], 0.245],
      upperArm: [J['s' + s], J['e' + s], 0.16], forearm: [J['e' + s], J['w' + s], 0.155] };
    for (const [name, [a, b, want]] of Object.entries(bones)) {
      const got = dist(a, b);
      check(within(got, want, 0.02), `${label}: ${s === 'F' ? 'front' : 'back'} ${name} ${got.toFixed(4)}, expected ${want} ±2%`);
    }
  }
  const aF = dist(J.aF, [0.23, 0, 0.035]), aB = dist(J.aB, [-0.27, 0, 0.035]);
  check(aF <= 0.01, `${label}: front ankle ${aF.toFixed(4)} off the deck mark (limit 0.01)`);
  check(aB <= 0.01, `${label}: back ankle ${aB.toFixed(4)} off the deck mark (limit 0.01)`);
}

// 8b. Output size.
const du = (d) => fs.readdirSync(d, { withFileTypes: true }).reduce((t, e) =>
  t + (e.isDirectory() ? du(path.join(d, e.name)) : fs.statSync(path.join(d, e.name)).size), 0);
const bytes = du(OUT);
check(bytes < 2 * 1024 * 1024, `art/sprites is ${bytes} bytes (limit 2 MB)`);

console.log(`sprites-check: build ${ms} ms, art/sprites ${(bytes / 1024).toFixed(0)} KB, ${passes} checks passed, ${fails.length} failed`);
if (fails.length) {
  for (const f of fails) console.error('FAIL ' + f);
  process.exit(1);
}
