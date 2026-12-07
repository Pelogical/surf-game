// SURF.EXE cosmetics catalogue: every wearable as data (shape + pattern + colours), drawn by the rider rig.
// Usage: node tools/art/cosmetics/catalog.mjs   -> art/cosmetics/catalog.json, art/cosmetics/sheets/*.png
// Rarity rules (decisions brief s9): Common = shape; Uncommon = small design; Rare = full print; colours free on
// Common to Rare; Epic = fixed colour scheme; Legendary = fixed, moving/glowing (palette cycle, look.phase).
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import G from '../sprites/rig2.mjs';
import { MOVES, poseFor, renderOpts } from '../sprites/poses.mjs';
import { encodeRGB } from '../sprites/png.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '../../..');
const OUT = path.join(ROOT, 'art/cosmetics');

// [id, name, rarity, look]  (look keys are rig2 look fields)
const SHORTS = [
  ['shorts-long', 'Classic long', 'common', { shorts: 'long', shortsCol: 'red' }],
  ['shorts-mid', 'Mid cut', 'common', { shorts: 'mid', shortsCol: 'navy' }],
  ['shorts-short', 'Short cut', 'common', { shorts: 'short', shortsCol: 'teal' }],
  ['shorts-pro', 'Pro fit', 'common', { shorts: 'pro', shortsCol: 'black' }],
  ['shorts-piping', 'Side piping', 'uncommon', { shorts: 'long', shortsCol: 'navy', pat: 'piping', accCol: 'white', acc2Col: 'red' }],
  ['shorts-hipstripe', 'Hip stripe', 'uncommon', { shorts: 'long', shortsCol: 'red', pat: 'stripe', accCol: 'white' }],
  ['shorts-sidepanel', 'Side panel', 'uncommon', { shorts: 'mid', shortsCol: 'black', pat: 'sidepanel', accCol: 'lime' }],
  ['shorts-hem', 'Contrast hem', 'uncommon', { shorts: 'long', shortsCol: 'sky', pat: 'hem', accCol: 'navy', acc2Col: 'white' }],
  ['shorts-twin', 'Twin stripe', 'uncommon', { shorts: 'pro', shortsCol: 'white', pat: 'twin', accCol: 'red' }],
  ['shorts-waist', 'Contrast waist', 'uncommon', { shorts: 'mid', shortsCol: 'olive', pat: 'waist', accCol: 'sand' }],
  ['shorts-patch', 'Back patch', 'uncommon', { shorts: 'long', shortsCol: 'slate', pat: 'patch', accCol: 'gold' }],
  ['shorts-chevron', 'Chevron hem', 'uncommon', { shorts: 'long', shortsCol: 'purple', pat: 'chevron', accCol: 'white' }],
  ['shorts-piping-sun', 'Sun piping', 'uncommon', { shorts: 'short', shortsCol: 'orange', pat: 'piping', accCol: 'white', acc2Col: 'navy' }],
  ['shorts-sidepanel-reef', 'Reef panel', 'uncommon', { shorts: 'long', shortsCol: 'teal', pat: 'sidepanel', accCol: 'navy' }],
  ['shorts-hem-dusk', 'Dusk hem', 'uncommon', { shorts: 'mid', shortsCol: 'violet', pat: 'hem', accCol: 'coral', acc2Col: 'gold' }],
  ['shorts-twin-lane', 'Lane lines', 'uncommon', { shorts: 'long', shortsCol: 'navy', pat: 'twin', accCol: 'gold' }],
  ['shorts-stripe-lime', 'Lime band', 'uncommon', { shorts: 'pro', shortsCol: 'black', pat: 'stripe', accCol: 'lime' }],
  ['shorts-patch-coral', 'Coral patch', 'uncommon', { shorts: 'long', shortsCol: 'sand', pat: 'patch', accCol: 'coral' }],
  ['shorts-hibiscus', 'Hibiscus', 'rare', { shorts: 'long', shortsCol: 'teal', pat: 'hibiscus', accCol: 'white', acc2Col: 'gold' }],
  ['shorts-palms', 'Palm shade', 'rare', { shorts: 'long', shortsCol: 'sand', pat: 'palms', accCol: 'olive' }],
  ['shorts-check', 'Checkerboard', 'rare', { shorts: 'mid', shortsCol: 'black', pat: 'check', accCol: 'white' }],
  ['shorts-plaid', 'Beach plaid', 'rare', { shorts: 'long', shortsCol: 'red', pat: 'plaid', accCol: 'navy', acc2Col: 'gold' }],
  ['shorts-waves', 'Set waves', 'rare', { shorts: 'long', shortsCol: 'navy', pat: 'waves', accCol: 'sky' }],
  ['shorts-polka', 'Polka', 'rare', { shorts: 'short', shortsCol: 'red', pat: 'polka', accCol: 'white' }],
  ['shorts-pinstripe', 'Pinstripe', 'rare', { shorts: 'pro', shortsCol: 'slate', pat: 'pinstripe', accCol: 'white' }],
  ['shorts-tiedye', 'Tie-dye', 'rare', { shorts: 'long', shortsCol: 'magenta', pat: 'tiedye', accCol: 'sky', acc2Col: 'gold' }],
  ['shorts-leopard', 'Leopard', 'rare', { shorts: 'mid', shortsCol: 'gold2', pat: 'leopard', accCol: 'orange', acc2Col: 'black' }],
  ['shorts-camo', 'Reef camo', 'rare', { shorts: 'long', shortsCol: 'olive', pat: 'camo', accCol: 'slate', acc2Col: 'sand' }],
  ['shorts-hibiscus-night', 'Night hibiscus', 'rare', { shorts: 'long', shortsCol: 'black', pat: 'hibiscus', accCol: 'red', acc2Col: 'gold' }],
  ['shorts-palms-dusk', 'Dusk palms', 'rare', { shorts: 'mid', shortsCol: 'violet', pat: 'palms', accCol: 'orange' }],
  ['shorts-sunset', 'Golden hour', 'epic', { shorts: 'long', shortsCol: 'violet', pat: 'sunset', accCol: 'orange', acc2Col: 'gold' }],
  ['shorts-split', 'Two-face', 'epic', { shorts: 'long', shortsCol: 'black', pat: 'split', accCol: 'white' }],
  ['shorts-retro', 'Retro bands', 'epic', { shorts: 'mid', shortsCol: 'sand', pat: 'bands3', accCol: 'orange', acc2Col: 'red' }],
  ['shorts-bolt', 'Lightning', 'epic', { shorts: 'long', shortsCol: 'navy', pat: 'bolt', accCol: 'gold2' }],
  ['shorts-teeth', 'Shark bite', 'epic', { shorts: 'long', shortsCol: 'slate', pat: 'teeth', accCol: 'white' }],
  ['shorts-flames', 'Hot rod', 'epic', { shorts: 'long', shortsCol: 'black', pat: 'flames', accCol: 'orange', acc2Col: 'gold' }],
  ['shorts-koi', 'Koi', 'epic', { shorts: 'long', shortsCol: 'sky', pat: 'koi', accCol: 'orange', acc2Col: 'white' }],
  ['shorts-tiedye-acid', 'Acid wash', 'epic', { shorts: 'short', shortsCol: 'acid', pat: 'tiedye', accCol: 'magenta', acc2Col: 'cyan' }],
  ['shorts-circuit', 'Mainframe', 'legendary', { shorts: 'long', shortsCol: 'black', pat: 'circuit', accCol: 'cyan' }],
  ['shorts-lava', 'Magma', 'legendary', { shorts: 'long', shortsCol: 'black', pat: 'lava', accCol: 'lava' }],
  ['shorts-aurora', 'Aurora', 'legendary', { shorts: 'long', shortsCol: 'navy', pat: 'aurora', accCol: 'aurora' }],
  ['shorts-stars', 'Night sky', 'legendary', { shorts: 'long', shortsCol: 'navy', pat: 'stars', accCol: 'white' }],
];
const SUITS = [
  ['suit-full', 'Full suit', 'common', { suit: 'full', suitCol: 'black', panelCol: 'black' }],
  ['suit-spring', 'Springsuit', 'common', { suit: 'spring', suitCol: 'black', panelCol: 'black' }],
  ['suit-full-navy', 'Full suit, navy', 'common', { suit: 'full', suitCol: 'navy', panelCol: 'navy' }],
  ['suit-arms', 'Colour arms', 'uncommon', { suit: 'spring', suitCol: 'navy', panelCol: 'coral' }],
  ['suit-arms-lime', 'Lime arms', 'uncommon', { suit: 'full', suitCol: 'black', panelCol: 'lime' }],
  ['suit-panel', 'Side panel', 'uncommon', { suit: 'full', suitCol: 'black', panelCol: 'black', suitPat: 'sidepanel', accCol: 'sky' }],
  ['suit-hem', 'Ankle band', 'uncommon', { suit: 'full', suitCol: 'slate', panelCol: 'slate', suitPat: 'hem', accCol: 'black', acc2Col: 'gold' }],
  ['suit-waist', 'Belt line', 'uncommon', { suit: 'spring', suitCol: 'teal', panelCol: 'teal', suitPat: 'waist', accCol: 'navy' }],
  ['suit-twin', 'Racer stripes', 'uncommon', { suit: 'full', suitCol: 'navy', panelCol: 'navy', suitPat: 'twin', accCol: 'white' }],
  ['suit-arms-red', 'Red arms', 'uncommon', { suit: 'full', suitCol: 'black', panelCol: 'red' }],
  ['suit-chevron', 'Chevron', 'uncommon', { suit: 'full', suitCol: 'black', panelCol: 'black', suitPat: 'chevron', accCol: 'orange' }],
  ['suit-camo', 'Reef camo', 'rare', { suit: 'full', suitCol: 'teal', panelCol: 'navy', suitPat: 'camo', accCol: 'navy', acc2Col: 'sand' }],
  ['suit-check', 'Checker', 'rare', { suit: 'spring', suitCol: 'black', panelCol: 'black', suitPat: 'check', accCol: 'white' }],
  ['suit-waves', 'Wave print', 'rare', { suit: 'full', suitCol: 'navy', panelCol: 'navy', suitPat: 'waves', accCol: 'sky' }],
  ['suit-palms', 'Palm print', 'rare', { suit: 'spring', suitCol: 'sand', panelCol: 'sand', suitPat: 'palms', accCol: 'olive' }],
  ['suit-leopard', 'Leopard', 'rare', { suit: 'full', suitCol: 'gold2', panelCol: 'black', suitPat: 'leopard', accCol: 'orange', acc2Col: 'black' }],
  ['suit-pinstripe', 'Pinstripe', 'rare', { suit: 'full', suitCol: 'slate', panelCol: 'slate', suitPat: 'pinstripe', accCol: 'white' }],
  ['suit-sunset', 'Golden hour', 'epic', { suit: 'full', suitCol: 'violet', panelCol: 'violet', suitPat: 'sunset', accCol: 'orange', acc2Col: 'gold' }],
  ['suit-split', 'Two-face', 'epic', { suit: 'full', suitCol: 'black', panelCol: 'white', suitPat: 'split', accCol: 'white' }],
  ['suit-flames', 'Hot rod', 'epic', { suit: 'full', suitCol: 'black', panelCol: 'black', suitPat: 'flames', accCol: 'orange', acc2Col: 'gold' }],
  ['suit-bolt', 'Lightning', 'epic', { suit: 'full', suitCol: 'navy', panelCol: 'gold2', suitPat: 'bolt', accCol: 'gold2' }],
  ['suit-circuit', 'Mainframe', 'legendary', { suit: 'full', suitCol: 'black', panelCol: 'black', suitPat: 'circuit', accCol: 'cyan' }],
  ['suit-aurora', 'Aurora', 'legendary', { suit: 'full', suitCol: 'navy', panelCol: 'navy', suitPat: 'aurora', accCol: 'aurora' }],
];
const TOPS = [
  ['top-rash', 'Rashguard', 'common', { top: 'rash', topCol: 'white', shorts: 'long', shortsCol: 'navy' }],
  ['top-vest', 'Contest vest', 'common', { top: 'vest', topCol: 'red', shorts: 'long', shortsCol: 'navy' }],
  ['top-rash-short', 'Short-sleeve rash', 'uncommon', { top: 'tee', topCol: 'sky', topPat: 'waist', accCol: 'navy', shorts: 'long', shortsCol: 'navy' }],
  ['top-rash-twin', 'Racer rash', 'uncommon', { top: 'rash', topCol: 'black', topPat: 'twin', accCol: 'lime', shorts: 'pro', shortsCol: 'black' }],
  ['top-vest-yellow', 'Heat vest, yellow', 'uncommon', { top: 'vest', topCol: 'gold2', shorts: 'long', shortsCol: 'navy' }],
  ['top-vest-blue', 'Heat vest, blue', 'uncommon', { top: 'vest', topCol: 'sky', shorts: 'long', shortsCol: 'navy' }],
  ['top-rash-chevron', 'Chevron rash', 'uncommon', { top: 'rash', topCol: 'navy', topPat: 'chevron', accCol: 'white', shorts: 'long', shortsCol: 'navy' }],
  ['top-rash-hem', 'Banded rash', 'uncommon', { top: 'tee', topCol: 'white', topPat: 'hem', accCol: 'red', acc2Col: 'navy', shorts: 'long', shortsCol: 'red' }],
  ['top-rash-hibiscus', 'Hibiscus rash', 'rare', { top: 'tee', topCol: 'teal', topPat: 'hibiscus', accCol: 'white', acc2Col: 'gold', shorts: 'long', shortsCol: 'navy' }],
  ['top-rash-waves', 'Wave rash', 'rare', { top: 'rash', topCol: 'navy', topPat: 'waves', accCol: 'sky', shorts: 'long', shortsCol: 'navy' }],
  ['top-rash-camo', 'Camo rash', 'rare', { top: 'rash', topCol: 'olive', topPat: 'camo', accCol: 'slate', acc2Col: 'sand', shorts: 'long', shortsCol: 'olive' }],
  ['top-rash-check', 'Checker rash', 'rare', { top: 'tee', topCol: 'black', topPat: 'check', accCol: 'white', shorts: 'mid', shortsCol: 'black' }],
  ['top-rash-tiedye', 'Tie-dye rash', 'rare', { top: 'tee', topCol: 'magenta', topPat: 'tiedye', accCol: 'sky', acc2Col: 'gold', shorts: 'long', shortsCol: 'navy' }],
  ['top-rash-polka', 'Polka rash', 'rare', { top: 'tee', topCol: 'red', topPat: 'polka', accCol: 'white', shorts: 'long', shortsCol: 'navy' }],
  ['top-rash-sunset', 'Golden hour rash', 'epic', { top: 'rash', topCol: 'violet', topPat: 'sunset', accCol: 'orange', acc2Col: 'gold', shorts: 'long', shortsCol: 'violet' }],
  ['top-rash-koi', 'Koi rash', 'epic', { top: 'tee', topCol: 'sky', topPat: 'koi', accCol: 'orange', acc2Col: 'white', shorts: 'long', shortsCol: 'navy' }],
  ['top-rash-flames', 'Hot rod rash', 'epic', { top: 'rash', topCol: 'black', topPat: 'flames', accCol: 'orange', acc2Col: 'gold', shorts: 'long', shortsCol: 'black' }],
  ['top-rash-holo', 'Hologram rash', 'legendary', { top: 'rash', topCol: 'magenta', topPat: 'holo', accCol: 'cyan', acc2Col: 'gold2', shorts: 'long', shortsCol: 'black' }],
];
const HEAD = [
  ['head-hood', 'Wetsuit hood', 'common', { suit: 'full', suitCol: 'black', panelCol: 'black', head: 'hood' }],
  ['head-cap', 'Surf cap', 'common', { head: 'cap', hatCol: 'navy', shorts: 'long', shortsCol: 'navy' }],
  ['head-band', 'Headband', 'common', { head: 'band', hatCol: 'red', shorts: 'long', shortsCol: 'navy' }],
  ['head-cap-red', 'Surf cap, red', 'uncommon', { head: 'cap', hatCol: 'red', shorts: 'long', shortsCol: 'navy' }],
  ['head-band-sweat', 'Sweatband', 'uncommon', { head: 'band', hatCol: 'white', shorts: 'long', shortsCol: 'red' }],
  ['head-cap-lime', 'Surf cap, lime', 'uncommon', { head: 'cap', hatCol: 'lime', shorts: 'long', shortsCol: 'black' }],
  ['head-band-sky', 'Headband, sky', 'uncommon', { head: 'band', hatCol: 'sky', shorts: 'long', shortsCol: 'navy' }],
  ['head-cap-gold', 'Gold cap', 'rare', { head: 'cap', hatCol: 'gold2', shorts: 'long', shortsCol: 'navy' }],
  ['head-band-purple', 'Purple band', 'rare', { head: 'band', hatCol: 'purple', shorts: 'long', shortsCol: 'navy' }],
  ['head-hood-teal', 'Teal hood', 'rare', { suit: 'full', suitCol: 'teal', panelCol: 'teal', head: 'hood' }],
  ['head-cap-magenta', 'Magenta cap', 'epic', { head: 'cap', hatCol: 'magenta', shorts: 'long', shortsCol: 'black' }],
  ['head-band-lava', 'Lava band', 'epic', { head: 'band', hatCol: 'lava', shorts: 'long', shortsCol: 'black' }],
  ['head-cap-aurora', 'Aurora cap', 'legendary', { head: 'cap', hatCol: 'aurora', shorts: 'long', shortsCol: 'navy' }],
];
const HAIR = ['buzz', 'crop', 'mop', 'long', 'curly', 'bun', 'mullet', 'dreads'];
const HAIR_COLS = ['hairBrown', 'hairBlond', 'hairBlack', 'hairAuburn', 'hairPlatinum', 'hairPink'];
const SKINS = ['skinFair', 'skinLight', 'skinTan', 'skinOlive', 'skinBrown', 'skinDeep'];
const FIXED = r => r === 'epic' || r === 'legendary';
const ANIM = ['circuit', 'lava', 'aurora', 'stars', 'holo'];

const cat = (category, list) => list.map(([id, name, rarity, look]) => ({
  id, name, category, rarity, look,
  recolourable: !FIXED(rarity),
  animated: ANIM.includes(look.pat || look.suitPat || look.topPat || '') || ['lava', 'aurora'].includes(look.hatCol || ''),
}));
const items = [...cat('boardshorts', SHORTS), ...cat('wetsuit', SUITS), ...cat('rashguard', TOPS), ...cat('head', HEAD)];

// ---------- contact sheets: each item on the rider in 4 poses (trim BS, bottom turn FS, snap pause BS, air FS) ----------
const S = 76, BASE = { anat: 1, skin: 'skinTan', hair: 'mop', hairCol: 'hairBrown' };
const POSES = [['trim', 'BS', 0], ['bottom_turn', 'FS', 2], ['snap', 'BS', 2], ['air', 'FS', 2]];
const hex = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16));
function renderItem(look, mv, side, fi, phase) {
  const col = MOVES[mv].frames[Math.min(fi, MOVES[mv].frames.length - 1)];
  return G.sprite(poseFor(col, side), Object.assign({}, BASE, look, phase != null ? { phase } : {}), S, renderOpts(col, side));
}
function sheet(file, rows, cell = [130, 140], sc = 2) {
  const cols = rows[0].length, W = cols * cell[0] * sc, H = rows.length * cell[1] * sc, buf = Buffer.alloc(W * H * 3);
  const bg = [28, 106, 120];
  for (let i = 0; i < W * H; i++) buf.set(bg, i * 3);
  rows.forEach((row, r) => row.forEach((cv, c) => {
    if (!cv) return;
    let x0 = cv.w, y0 = cv.h, x1 = 0, y1 = 0;
    for (let i = 0; i < cv.part.length; i++) if (cv.part[i]) { const x = i % cv.w, y = (i / cv.w) | 0; x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y); }
    const ox = c * cell[0] + Math.floor((cell[0] - (x1 - x0)) / 2) - x0, oy = r * cell[1] + Math.floor((cell[1] - (y1 - y0)) / 2) - y0;
    for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) {
      const p = cv.part[y * cv.w + x]; if (!p || p === 'shadow' || p === 'fx') continue;
      const X = ox + x, Y = oy + y; if (X < c * cell[0] || X >= (c + 1) * cell[0] || Y < r * cell[1] || Y >= (r + 1) * cell[1]) continue;
      const rgb = hex(G.color(p + ':' + cv.tone[y * cv.w + x], cv.look));
      for (let a = 0; a < sc; a++) for (let b = 0; b < sc; b++) buf.set(rgb, (((Y * sc + a) * W) + X * sc + b) * 3);
    }
  }));
  fs.writeFileSync(file, encodeRGB(W, H, buf));
}
fs.mkdirSync(path.join(OUT, 'sheets'), { recursive: true });
for (const category of ['boardshorts', 'wetsuit', 'rashguard', 'head']) {
  const list = items.filter(i => i.category === category);
  for (let k = 0; k < list.length; k += 12) {
    const chunk = list.slice(k, k + 12);
    // rows = items, columns = poses (+ 2 extra phases for animated items)
    const rows = chunk.map(it => [...POSES.map(([mv, side, fi]) => renderItem(it.look, mv, side, fi, it.animated ? 0 : null)),
      it.animated ? renderItem(it.look, 'trim', 'BS', 0, .33) : null, it.animated ? renderItem(it.look, 'trim', 'BS', 0, .66) : null]);
    sheet(path.join(OUT, 'sheets', `${category}-${String(k / 12 + 1).padStart(2, '0')}.png`), rows);
  }
}
// free appearance sheet: hair x colour, skins
{
  const rows = [HAIR.map(h => renderItem({ hair: h, shorts: 'long', shortsCol: 'navy' }, 'trim', 'BS', 0)),
    HAIR.map((h, i) => renderItem({ hair: h, hairCol: HAIR_COLS[i % HAIR_COLS.length], shorts: 'long', shortsCol: 'red' }, 'snap', 'BS', 2)),
    SKINS.map(sk => renderItem({ skin: sk, shorts: 'long', shortsCol: 'navy' }, 'trim', 'BS', 0)).concat([null, null])];
  sheet(path.join(OUT, 'sheets', 'appearance-free.png'), rows);
}
const counts = {};
for (const i of items) { counts[i.category] = counts[i.category] || {}; counts[i.category][i.rarity] = (counts[i.category][i.rarity] || 0) + 1; }
fs.writeFileSync(path.join(OUT, 'catalog.json'), JSON.stringify({
  status: 'generated, awaiting owner veto',
  note: 'Wearables as data for the rider rig (tools/art/sprites/rig2.mjs). look = rig2 look fields. recolourable follows decisions brief s9. Free appearance: hair styles and skins.',
  rig: 'rig2', counts, freeAppearance: { hair: HAIR, hairColours: HAIR_COLS, skins: SKINS }, items,
}, null, 1));
console.log(JSON.stringify(counts), items.length);
