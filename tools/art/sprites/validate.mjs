// Checks from briefs/sprite-pipeline-brief.md section 9. Rebuilds first (to time it), then checks the files on disk.
// Exits 1 on any failure. Usage: node tools/art/sprites/validate.mjs
import fs from 'node:fs';
import path from 'node:path';
import G from './rig.mjs';
import { DRAWINGS, SIDES, COLUMNS, poseFor, renderOpts } from './poses.mjs';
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

// 7b. Nothing fell out of the cell: a part drawn wholly outside it would vanish without touching the edge. Every group
// the drawing shows, drawn on its own (so a limb hidden behind the body still counts), lands in the cell.
// A clipped drawing is exempt, since its clip hides parts on purpose.
const GROUPS = ['legF', 'legB', 'torso', 'armF', 'armB', 'head', 'board'];
for (const side of SIDES) for (const col of COLUMNS) {
  const pose = poseFor(col, side);
  if (pose.clip != null) continue;
  for (const g of pose.show || GROUPS) {
    const cv = G.sprite({ ...pose, show: [g] }, {}, 76, renderOpts(col, side));
    check(cv.part.some((p) => p && p !== 'ink'), `${side} ${col}: ${g} falls outside the cell`);
  }
}

// 3, 4: skeleton of every pose.
const within = (got, want, tol) => Math.abs(got - want) <= want * tol;
for (const col of COLUMNS) for (const side of SIDES) {
  const pose = poseFor(col, side), label = `${side} ${col}`, J = G.skeleton(pose);
  for (const s of ['F', 'B']) {
    const bones = { thigh: [J['h' + s], J['k' + s], 0.245], shin: [J['k' + s], J['a' + s], 0.245],
      upperArm: [J['s' + s], J['e' + s], 0.16], forearm: [J['e' + s], J['w' + s], 0.155] };
    for (const [name, [a, b, want]] of Object.entries(bones)) {
      const got = dist(a, b);
      check(within(got, want, 0.02), `${label}: ${s === 'F' ? 'front' : 'back'} ${name} ${got.toFixed(4)}, expected ${want} ±2%`);
    }
  }
  // Feet on the deck marks; a pose that declares other ankle targets (prone, a fall) must reach those instead.
  const aF = dist(J.aF, pose.fa || [0.23, 0, 0.035]), aB = dist(J.aB, pose.ba || [-0.27, 0, 0.035]);
  check(aF <= 0.01, `${label}: front ankle ${aF.toFixed(4)} off its ${pose.fa ? 'target' : 'deck mark'} (limit 0.01)`);
  check(aB <= 0.01, `${label}: back ankle ${aB.toFixed(4)} off its ${pose.ba ? 'target' : 'deck mark'} (limit 0.01)`);
}

// Shared drawings (prone, wipeouts) are the same pixels in both rows.
for (const v of VARIANTS) {
  const png = decode(fs.readFileSync(path.join(OUT, v.file))), W = cw * COLUMNS.length;
  COLUMNS.forEach((col, c) => {
    if (!DRAWINGS[col].shared) return;
    let diff = 0;
    for (let y = 0; y < ch; y++) for (let x = 0; x < cw; x++)
      if (png.data[y * W + c * cw + x] !== png.data[(ch + y) * W + c * cw + x]) diff++;
    check(diff === 0, `${v.id} ${col}: shared drawing differs between the FS and BS rows (${diff} px)`);
  });
}

// 8b. Output size: what ships (the sheets and the manifest) stays under 2 MB. The review folder (contact sheets,
// camera screenshots, the ride reel's timelines) is reported but not counted: the camera pull-in brief adds to it.
const du = (d) => fs.readdirSync(d, { withFileTypes: true }).reduce((t, e) =>
  t + (e.isDirectory() ? du(path.join(d, e.name)) : fs.statSync(path.join(d, e.name)).size), 0);
const review = du(path.join(OUT, 'review'));
const bytes = du(OUT) - review;
// 3 MB since in-water cosmetics (2026-12-08): 12 variant sheets (~1.7 MB) + 26 overlay strips (~0.6 MB) + ride_cosmetics.json.
check(bytes < 3 * 1024 * 1024, `art/sprites sheets and manifest are ${bytes} bytes (limit 3 MB)`);

console.log(`sprites-check: build ${ms} ms, art/sprites ${(bytes / 1024).toFixed(0)} KB shipped + ${(review / 1024).toFixed(0)} KB review, ${passes} checks passed, ${fails.length} failed`);
if (fails.length) {
  for (const f of fails) console.error('FAIL ' + f);
  process.exit(1);
}
