// In-water cosmetics for the gameplay rider: overlay sheets drawn by the same rig (rig.mjs) on the same cells as the
// base variant sheets, plus art/sprites/ride_cosmetics.json mapping every wearable to a base variant, ramps and overlays.
// Usage: node tools/art/sprites/overlays.mjs  (after build.mjs; the base sheets are not touched)
//
// Overlay index meaning (one strip per overlay, same 228-cell layout and pivot as rider_<variant>.png):
//   0          transparent: keep the base pixel
//   1..33      same parts and tones as the base sheet (recoloured by the same ramps)
//   34..36     'acc'  tones 0..2 (the item's main colour)
//   37..39     'acc2' tones 0..2 (the item's second colour)
//   40         ERASE: clear the base pixel (hair under a hood)
// Composite per cell before colouring: out = overlay == 0 ? base : overlay == 40 ? 0 : overlay.
import fs from 'node:fs';
import path from 'node:path';
import G from './rig.mjs';
import { SIDES, COLUMNS, poseFor, renderOpts } from './poses.mjs';
import { encodeIndexed, encodeRGB } from './png.mjs';
import { OUT, ROOT, S, CELL, PART_ORDER, HAIRS, VARIANTS, variantLook, defaultPalette } from './build.mjs';

export const ACC_BASE = 1 + PART_ORDER.length * 3;   // 34
export const ERASE = ACC_BASE + 6;                   // 40
const DIR = path.join(OUT, 'overlays');

// Default overlay colours (the app replaces 'acc'/'acc2' with the item's ramps).
const ACC_DEFAULT = ['#F2C47A', '#E59A5E', '#B8673E'];
const ACC2_DEFAULT = ['#FBF6EA', '#CFC3B0', '#968A7C'];

export const OVERLAYS = [
  ...HAIRS.map((h) => ({ id: `hood_${h}`, base: `${h}_shorts-long`, look: { hood: 1 }, hair: h })),
  ...['cord', 'chain', 'pendant'].map((k) => ({ id: `neck_${k}`, base: 'mop_shorts-long', look: { neck: k } })),
  ...['band', 'watch'].map((k) => ({ id: `wrist_${k}`, base: 'mop_shorts-long', look: { wrist: k } })),
  ...['low', 'split', 'high'].map((k) => ({ id: `booties_${k}`, base: 'mop_suit-full', look: { booties: k } })),
  ...['rash', 'vest', 'impact'].flatMap((k) => HAIRS.map((h) => ({ id: `top_${k}_${h}`, base: `${h}_shorts-long`, look: { top: k }, hair: h }))),
  ...['std', 'coil', 'thick'].map((k) => ({ id: `leash_${k}`, base: 'mop_shorts-long', look: { leash: k } })),
  ...['grid', 'lava', 'arch'].map((k) => ({ id: `pad_${k}`, base: 'mop_shorts-long', look: { padPat: k } })),
];

function idx(part, tone) {
  if (part === 'acc') return ACC_BASE + tone;
  if (part === 'acc2') return ACC_BASE + 3 + tone;
  return 1 + PART_ORDER.indexOf(part) * 3 + tone;
}

function overlayCell(ov, col, side) {
  const v = VARIANTS.find((x) => x.id === ov.base);
  const lookBase = variantLook(v.hair, v.lower);
  const a = G.sprite(poseFor(col, side), lookBase, S, renderOpts(col, side));
  const b = G.sprite(poseFor(col, side), Object.assign({}, lookBase, ov.look), S, renderOpts(col, side));
  const out = new Uint8Array(a.w * a.h);
  for (let i = 0; i < out.length; i++) {
    const pa = a.part[i], pb = b.part[i];
    if (pa === pb && a.tone[i] === b.tone[i]) continue;
    if (!pb) { out[i] = ERASE; continue; }
    out[i] = idx(pb, Math.min(2, b.tone[i]));
  }
  return out;
}

export function buildOverlays({ log = console.log } = {}) {
  const t0 = Date.now();
  fs.mkdirSync(DIR, { recursive: true });
  const [cw, ch] = CELL;
  const palette = [...defaultPalette(), ...ACC_DEFAULT, ...ACC2_DEFAULT, '#FF00FF'];
  const files = {};
  for (const ov of OVERLAYS) {
    const W = cw * COLUMNS.length, H = ch * SIDES.length, px = new Uint8Array(W * H);
    let used = 0;
    SIDES.forEach((side, r) => COLUMNS.forEach((col, c) => {
      const cell = overlayCell(ov, col, side);
      for (let y = 0; y < ch; y++) px.set(cell.subarray(y * cw, (y + 1) * cw), (r * ch + y) * W + c * cw);
      for (const x of cell) if (x) used++;
    }));
    const file = `overlays/${ov.id}.png`;
    fs.writeFileSync(path.join(OUT, file), encodeIndexed(W, H, px, palette));
    files[ov.id] = { file, base: ov.base, pixels: used };
  }
  log(`overlays: ${OVERLAYS.length} sheets, ${Date.now() - t0} ms`);
  return { files, palette };
}

// ---------------------------------------------------------------- wearable -> ride look

const HAIR_MAP = { buzz: 'crop', crop: 'crop', shaved: 'crop', bun: 'crop', mop: 'mop', curly: 'mop', afro: 'mop', mullet: 'long',
  long: 'long', dreads: 'long', ponytail: 'long', braids: 'long' };

function hexRamp(name, ramps) {
  const r = ramps[name];
  return r ? [r[0], r[1], r[2]] : null;
}

// Patterns are too fine to read on the 76 px rider: at ride scale an item shows its main colour plus its accent
// (panel / acc) colour; Legendary items also palette-cycle their accent ramp (the app animates `cycle`).
export function rideLook(item, ramps) {
  const lk = item.look || {};
  const out = { overlays: [], ramps: {}, hairRule: null };
  const set = (part, col) => { const r = hexRamp(col, ramps); if (r) out.ramps[part] = r; };
  if (lk.suit) { out.lower = `suit:${lk.suit === 'spring' ? 'spring' : 'full'}`; set('suit', lk.suitCol); set('panel', lk.panelCol || lk.suitCol); }
  if (lk.shorts) { out.lower = `shorts:${lk.shorts === 'short' ? 'short' : 'long'}`; set('shorts', lk.shortsCol); }
  if (lk.top) { out.overlays.push({ id: `top_${lk.top === 'impact' ? 'impact' : lk.top === 'vest' ? 'vest' : 'rash'}_{hair}`, acc: lk.topCol, acc2: lk.accCol || 'white' }); }
  if (lk.head === 'hood') { out.overlays.push({ id: 'hood_{hair}', acc: lk.hatCol || 'black', acc2: lk.accCol || 'black' }); out.hairRule = 'hidden by hood'; }
  if (lk.booties) out.overlays.push({ id: `booties_${lk.booties}`, acc: lk.bootCol || 'black', acc2: 'slate' });
  if (lk.neck) {
    const k = lk.neck === 'cord' ? 'cord' : lk.neck === 'chain' ? 'chain' : 'pendant';
    out.overlays.push({ id: `neck_${k}`, acc: lk.neckCol || 'gold', acc2: lk.neckCol === 'cream' ? 'sand' : 'cream', hiddenWith: ['suit:full'] });
  }
  if (lk.wrist) out.overlays.push({ id: `wrist_${lk.wrist}`, acc: lk.wristCol || 'black', acc2: 'white' });
  if (lk.leash) out.overlays.push({ id: `leash_${lk.leash}`, acc: lk.leashCol || 'black', acc2: 'grey' });
  if (lk.pad) {
    set('pad', lk.padCol || 'black');
    const pat = lk.padPat === 'grid' ? 'grid' : lk.padPat === 'lava' ? 'lava' : lk.pad === 'arch' ? 'arch' : null;
    if (pat) out.overlays.push({ id: `pad_${pat}`, acc: pat === 'lava' ? 'lava' : lk.padCol || 'black', acc2: pat === 'lava' ? 'orange' : 'grey' });
  }
  if (item.rarity === 'legendary') {
    const rn = ramps[lk.accCol] ? lk.accCol : ramps[lk.leashCol] ? lk.leashCol : 'aurora';
    // palette cycle: every 1/fps s, shift the part's 3 tones one step along this 4-colour loop
    out.cycle = { part: out.overlays.length ? 'acc' : (lk.suit ? 'panel' : 'shorts'), ramp: rn, loop: ramps[rn], fps: 6 };
  }
  for (const o of out.overlays) { o.accRamp = hexRamp(o.acc, ramps); o.acc2Ramp = hexRamp(o.acc2, ramps); }
  return out;
}

export function buildMapping({ files, palette }, { log = console.log } = {}) {
  const collPath = fs.existsSync(path.join(ROOT, 'data/collection.json')) ? 'data/collection.json' : 'art/cosmetics/collection_snapshot.json';
  const items = JSON.parse(fs.readFileSync(path.join(ROOT, collPath), 'utf8')).cosmetics;
  const ramps = JSON.parse(fs.readFileSync(path.join(ROOT, 'art/production/hero/hero.json'), 'utf8')).ramps;
  const wear = {};
  for (const it of items) {
    if (!(it.surfaces || ['ride', 'menu']).includes('ride')) continue;
    wear[it.id] = rideLook(it, ramps);
  }
  const doc = {
    note: 'In-water (gameplay rider) cosmetics. Pick the base variant from hair + lower, colour it with `ramps` (part -> 3 tones), ' +
      'then composite each overlay strip cell-by-cell before colouring: overlay 0 = keep base, 40 = clear, else overlay index. ' +
      'Overlay indices 34-36 are `acc` (accRamp), 37-39 `acc2` (acc2Ramp); 1-33 are the base parts. Replace `{hair}` in an overlay id ' +
      'with the variant hair (crop/mop/long). Draw order: lower (from the variant), then overlays in the listed order. Skip an overlay ' +
      'whose `hiddenWith` names the current lower. Generated by tools/art/sprites/overlays.mjs; drawn by rig.mjs (same cells, same pivot).',
    source: collPath,
    hairFromAppearance: HAIR_MAP,
    lowerDefault: 'shorts:long',
    indices: { accBase: ACC_BASE, erase: ERASE, paletteSize: palette.length },
    overlays: files,
    wearables: wear,
  };
  fs.writeFileSync(path.join(OUT, 'ride_cosmetics.json'), JSON.stringify(doc, null, 1));
  log(`ride_cosmetics.json: ${Object.keys(wear).length} wearables`);
  return doc;
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const r = buildOverlays();
  buildMapping(r);
}
