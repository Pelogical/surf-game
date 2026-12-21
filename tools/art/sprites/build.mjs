// Renders the rider sprite sheets, manifest, contact sheets and viewer data. Usage: node tools/art/sprites/build.mjs
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import G from './rig.mjs';
import { SIDES, COLUMNS, MOVES, BRIDGES, PROVISIONAL, SMOOTH_KEY_COLUMNS, SMOOTH_IB_COLUMNS, TUBECAM_KEY_COLUMNS, TUBECAM_IB_COLUMNS, poseFor, renderOpts } from './poses.mjs';
import { encodeIndexed, encodeRGB } from './png.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
export const ROOT = path.resolve(HERE, '../../..');
// SPRITE_VIEW=side: the side-on camera's sheets go in their own folder with their own manifest (rig.mjs reads the same
// variable for the view angle).
export const SIDE_VIEW = process.env.SPRITE_VIEW === 'side';
export const OUT = path.join(ROOT, SIDE_VIEW ? 'art/sprites/side' : 'art/sprites');
export const VIEWER = path.join(HERE, 'viewer');

// The side-on camera sees more of the wave, so its rider is drawn smaller (owner 2026-12-20, Ski Safari feel).
export const S = SIDE_VIEW ? 40 : 76;
export const CELL = SIDE_VIEW ? [92, 84] : [175, 160];
export const PART_ORDER = ['skin', 'hair', 'shorts', 'suit', 'panel', 'deck', 'gfx', 'gfx2', 'pad', 'bottom', 'ink'];
export const N_INDICES = 1 + PART_ORDER.length * 3; // 34
export const HAIRS = ['crop', 'mop', 'long'];
export const LOWERS = ['shorts:long', 'shorts:short', 'suit:spring', 'suit:full'];
// Contact-sheet background: the Newport sea colour, not the outline colour (#1A1F3A).
export const BACKGROUND = '#1C6A78';
// Fixed viewer backdrop position (brief is silent): mid-face on the Newport wave, medium camera.
export const SCENE_V = { s: 60, h: 0.62, foam: 52 };

export function paletteIndex(part, tone) {
  const pi = PART_ORDER.indexOf(part);
  if (pi < 0) throw new Error(`part "${part}" is not in the palette order`);
  if (tone < 0 || tone > 2) throw new Error(`tone ${tone} out of range`);
  return 1 + pi * 3 + tone;
}

export const variantId = (hair, lower) => `${hair}_${lower.replace(':', '-')}`;
export function variantLook(hair, lower) {
  const [kind, shape] = lower.split(':');
  return kind === 'suit' ? { hair, suit: shape } : { hair, suit: null, shorts: shape };
}
export const VARIANTS = HAIRS.flatMap((hair) => LOWERS.map((lower) => ({
  id: variantId(hair, lower), file: `rider_${variantId(hair, lower)}.png`, hair, lower,
})));

// Viewer encoding: palette entry i is rgb(i,0,0), so the browser reads the palette index back from the red channel.
const INDEX_CODE = Array.from({ length: N_INDICES }, (_, i) => '#' + i.toString(16).padStart(2, '0') + '0000');

export function defaultPalette() {
  const pal = ['#00000000'];
  for (const part of PART_ORDER) for (let t = 0; t < 3; t++) pal.push(G.color(`${part}:${t}`, G.LOOK).toUpperCase());
  return pal;
}

export function renderCell(variant, column, side) {
  return G.sprite(poseFor(column, side), variantLook(variant.hair, variant.lower), S, renderOpts(column, side));
}

// Canvas -> Uint8Array of palette indices.
export function toIndices(cv, label) {
  const out = new Uint8Array(cv.w * cv.h);
  for (let i = 0; i < out.length; i++) {
    const p = cv.part[i];
    if (!p) continue;
    if (p === 'fx' || p === 'shadow') throw new Error(`${label}: baked "${p}" pixel; spray and shadow belong to the game`);
    out[i] = paletteIndex(p, cv.tone[i]);
  }
  return out;
}

const hexRGB = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16));

// Lay cells (Uint8Array, CELL size, or {px, flip}) into an RGB image, scaled k x, on a background.
function contactSheet(rows, palette, k) {
  const [cw, ch] = CELL, cols = Math.max(...rows.map((r) => r.length));
  const W = cols * cw * k, H = rows.length * ch * k, rgb = new Uint8Array(W * H * 3), bg = hexRGB(BACKGROUND);
  const pal = palette.map(hexRGB);
  for (let i = 0; i < W * H; i++) rgb.set(bg, i * 3);
  rows.forEach((row, r) => row.forEach((cell, c) => {
    for (let y = 0; y < ch; y++) for (let x = 0; x < cw; x++) {
      const v = cell.px[y * cw + (cell.flip ? cw - 1 - x : x)];
      if (!v) continue;
      for (let dy = 0; dy < k; dy++) for (let dx = 0; dx < k; dx++) {
        const X = (c * cw + x) * k + dx, Y = (r * ch + y) * k + dy;
        rgb.set(pal[v], (Y * W + X) * 3);
      }
    }
  }));
  return encodeRGB(W, H, rgb);
}

function sceneData(mirrored) {
  const sc = G.scene(SCENE_V, G.CAM.medium, mirrored);
  const codes = [...new Set(sc.g)];
  return {
    w: sc.w, h: sc.h, rider: sc.rider,
    colors: codes.map((c) => G.sceneColor(c)),
    data: sc.g.map((c) => codes.indexOf(c)),
  };
}

export function build({ log = console.log } = {}) {
  const t0 = Date.now();
  const [cw, ch] = CELL;
  fs.mkdirSync(path.join(OUT, 'review'), { recursive: true });
  const palette = defaultPalette();
  if (palette.length !== N_INDICES) throw new Error(`palette has ${palette.length} entries, expected ${N_INDICES}`);

  let pivot = null;
  const sheets = {}, cellsByVariant = {};
  for (const v of VARIANTS) {
    const W = cw * COLUMNS.length, H = ch * SIDES.length, px = new Uint8Array(W * H);
    cellsByVariant[v.id] = {};
    SIDES.forEach((side, r) => COLUMNS.forEach((col, c) => {
      const label = `${v.id} ${side} ${col}`;
      const cv = renderCell(v, col, side);
      if (cv.w !== cw || cv.h !== ch) throw new Error(`${label}: canvas ${cv.w}x${cv.h}, expected ${cw}x${ch}`);
      if (!pivot) pivot = [cv.ox, cv.oy];
      if (cv.ox !== pivot[0] || cv.oy !== pivot[1]) throw new Error(`${label}: pivot ${cv.ox},${cv.oy} differs from ${pivot}`);
      const idx = toIndices(cv, label);
      cellsByVariant[v.id][`${side}:${col}`] = idx;
      for (let y = 0; y < ch; y++) px.set(idx.subarray(y * cw, (y + 1) * cw), (r * ch + y) * W + c * cw);
    }));
    fs.writeFileSync(path.join(OUT, v.file), encodeIndexed(W, H, px, palette));
    sheets[v.id] = 'data:image/png;base64,' + encodeIndexed(W, H, px, INDEX_CODE).toString('base64');
  }

  const manifest = {
    tool: 'sprite-tool v2',
    cell: CELL,
    pivot,
    pixelsPerBodyHeight: S,
    authoredOn: 'left',
    sides: SIDES,
    columns: COLUMNS,
    partOrder: PART_ORDER,
    defaultPalette: palette,
    variants: VARIANTS.map(({ id, file, hair, lower }) => ({ id, file, hair, lower })),
    moves: MOVES,
    bridges: BRIDGES,
    provisional: PROVISIONAL,
    mirrorRule: 'rights are the lefts flipped horizontally; FS on a left is goofy, BS on a left is regular',
    ...(SIDE_VIEW ? { view: 'side' } : {}),
  };
  fs.writeFileSync(path.join(OUT, 'manifest.json'), JSON.stringify(manifest, null, 2) + '\n');

  // Contact sheets, default look (LOOK = mop hair, long shorts).
  const def = cellsByVariant[variantId(G.LOOK.hair, `shorts:${G.LOOK.shorts}`)];
  const cell = (side, col, flip) => ({ px: def[`${side}:${col}`], flip: !!flip });
  const seq = ['trim', 'snap_whip', 'snap_pause', 'C', 'trim'];
  fs.writeFileSync(path.join(OUT, 'review/contact_snap.png'),
    contactSheet(SIDES.map((s) => seq.map((c) => cell(s, c))), palette, 3));
  // Four cases: goofy left (FS), regular left (BS), regular right (FS mirrored), goofy right (BS mirrored).
  fs.writeFileSync(path.join(OUT, 'review/contact_cases.png'),
    contactSheet([[cell('FS', 'snap_pause'), cell('BS', 'snap_pause'), cell('FS', 'snap_pause', 1), cell('BS', 'snap_pause', 1)]], palette, 3));
  // One per move: FS row then BS row, the move's frames in order, 2x.
  for (const [id, mv] of Object.entries(MOVES)) {
    const name = `review/move_${String(mv.opportunity).padStart(2, '0')}_${id}.png`;
    fs.writeFileSync(path.join(OUT, name), contactSheet(SIDES.map((s) => mv.frames.map((c) => cell(s, c))), palette, 2));
  }

  // The camera pull-in set: every new key and in-between, FS row then BS row, 2x, in two sheets so each stays narrow.
  fs.writeFileSync(path.join(OUT, 'review/new_keys.png'),
    contactSheet(SIDES.map((s) => SMOOTH_KEY_COLUMNS.map((c) => cell(s, c))), palette, 2));
  fs.writeFileSync(path.join(OUT, 'review/new_inbetweens.png'),
    contactSheet(SIDES.map((s) => SMOOTH_IB_COLUMNS.map((c) => cell(s, c))), palette, 1));

  // The barrel camera set (sprint A): keys, then in-betweens, FS row then BS row, 2x.
  fs.writeFileSync(path.join(OUT, 'review/barrel_keys.png'),
    contactSheet(SIDES.map((s) => TUBECAM_KEY_COLUMNS.map((c) => cell(s, c))), palette, 2));
  fs.writeFileSync(path.join(OUT, 'review/barrel_inbetweens.png'),
    contactSheet(SIDES.map((s) => TUBECAM_IB_COLUMNS.map((c) => cell(s, c))), palette, 1));

  if (SIDE_VIEW) { log(`sprites (side view): ${VARIANTS.length} sheets`); return { ms: Date.now() - t0, manifest }; }
  // Viewer data: a classic script so the page works from file:// with no network.
  const ramps = {};
  for (const k of ['skinLight', 'skinTan', 'skinDeep', 'pink', 'violet', 'teal', 'navy']) ramps[k] = G.RAMP[k];
  const data = { manifest, sheets, scene: { left: sceneData(false), right: sceneData(true) }, ramps };
  fs.mkdirSync(VIEWER, { recursive: true });
  fs.writeFileSync(path.join(VIEWER, 'sheets.js'),
    '// Generated by tools/art/sprites/build.mjs. Do not edit.\nwindow.SHEETS = ' + JSON.stringify(data) + ';\n');

  const ms = Date.now() - t0;
  log(`sprites: ${VARIANTS.length} sheets, ${SIDES.length * COLUMNS.length} cells each, pivot ${pivot}, ${ms} ms`);
  return { ms, manifest };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) build();
