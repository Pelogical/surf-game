// Builds data/collection.json: every collectible in SURF.EXE (boards and wearables) and the rules for the
// procedural Epic/Legendary boards. Run: node tools/economy/make-collection.mjs
//
// Sources:
// - tools/economy/base-catalog.json: the 96 owner-approved wearables (art/cosmetics/catalog.json on art/base-look,
//   bulk run approved 2026-12-07). Copied verbatim; only `slot`, `surfaces`, `sources` and `art` are added.
// - The 32 fixed Common-Rare boards that were in data/packs.json, kept with the same designs and given stable ids.
// - Additions written here (fish class boards, land fits, accessories, booties, board accessories, contest prizes,
//   level and Legend exclusives). Every addition is an original design: no real brands, logos or surfers.
// Output is deterministic (no randomness, sorted where order does not matter) so a re-run gives the same file.
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const here = dirname(fileURLToPath(import.meta.url));
const repo = join(here, '..', '..');
const base = JSON.parse(readFileSync(join(here, 'base-catalog.json'), 'utf8'));

// ---------------------------------------------------------------- boards

// Five classes (owner 2026-12-08: shortboard, fish and longboard are free starters, midlength is the first earned
// class, the Common gun is a Career reward). Shapes per class follow real boards: guns are pinned, fish are
// split-tailed, logs are round-nosed. Noses and tails are looks only; only the class changes how a board rides.
const classes = [
  { id: 'shortboard', label: 'Shortboard', access: 'starter', noses: ['pointed', 'semi'], tails: ['squash', 'swallow', 'round', 'round_pin', 'diamond'] },
  { id: 'fish', label: 'Fish', access: 'starter', noses: ['semi', 'rounded'], tails: ['fish', 'swallow'] },
  { id: 'longboard', label: 'Longboard', access: 'starter', noses: ['full', 'rounded'], tails: ['square', 'round', 'squash'] },
  { id: 'midlength', label: 'Midlength', access: 'career', how: 'Clear Career Tier 1 (Newport and Malibu contests)', noses: ['rounded', 'semi'], tails: ['round_pin', 'round', 'square', 'fish', 'diamond'] },
  { id: 'gun', label: 'Gun', access: 'level', level: 13, how: 'Level 13 milestone, before the big-wave tier', noses: ['pointed', 'semi'], tails: ['pin', 'round_pin'] },
];

const legacyFixed = [
  ['common', 'shortboard', 'pointed', 'squash', 'solid', 0], ['common', 'shortboard', 'semi', 'swallow', 'rails', 1],
  ['common', 'midlength', 'rounded', 'round_pin', 'solid', 2], ['common', 'midlength', 'semi', 'fish', 'rails', 3],
  ['common', 'gun', 'pointed', 'pin', 'solid', 4], ['common', 'gun', 'semi', 'round_pin', 'rails', 5],
  ['common', 'longboard', 'full', 'square', 'solid', 0], ['common', 'longboard', 'rounded', 'round', 'rails', 1],
  ['uncommon', 'shortboard', 'pointed', 'squash', 'stripes', 2], ['uncommon', 'shortboard', 'semi', 'swallow', 'nose_dip', 3],
  ['uncommon', 'shortboard', 'pointed', 'squash', 'tail_dip', 4], ['uncommon', 'midlength', 'rounded', 'round_pin', 'stripes', 5],
  ['uncommon', 'midlength', 'semi', 'fish', 'nose_dip', 0], ['uncommon', 'midlength', 'rounded', 'round_pin', 'tail_dip', 1],
  ['uncommon', 'gun', 'pointed', 'pin', 'stripes', 2], ['uncommon', 'gun', 'semi', 'round_pin', 'nose_dip', 3],
  ['uncommon', 'gun', 'pointed', 'pin', 'tail_dip', 4], ['uncommon', 'longboard', 'full', 'square', 'stripes', 5],
  ['uncommon', 'longboard', 'rounded', 'round', 'nose_dip', 0], ['uncommon', 'longboard', 'full', 'square', 'tail_dip', 1],
  ['rare', 'shortboard', 'pointed', 'squash', 'panel', 2], ['rare', 'shortboard', 'semi', 'swallow', 'slash', 3],
  ['rare', 'shortboard', 'pointed', 'squash', 'split', 4], ['rare', 'midlength', 'rounded', 'round_pin', 'panel', 5],
  ['rare', 'midlength', 'semi', 'fish', 'slash', 0], ['rare', 'midlength', 'rounded', 'round_pin', 'split', 1],
  ['rare', 'gun', 'pointed', 'pin', 'panel', 2], ['rare', 'gun', 'semi', 'round_pin', 'slash', 3],
  ['rare', 'gun', 'pointed', 'pin', 'split', 4], ['rare', 'longboard', 'full', 'square', 'panel', 5],
  ['rare', 'longboard', 'rounded', 'round', 'slash', 0], ['rare', 'longboard', 'full', 'square', 'split', 1],
];
const fishFixed = [
  ['common', 'fish', 'semi', 'fish', 'solid', 2], ['common', 'fish', 'rounded', 'swallow', 'rails', 5],
  ['uncommon', 'fish', 'semi', 'fish', 'stripes', 0], ['uncommon', 'fish', 'rounded', 'swallow', 'nose_dip', 1],
  ['uncommon', 'fish', 'semi', 'fish', 'tail_dip', 3],
  ['rare', 'fish', 'semi', 'swallow', 'panel', 4], ['rare', 'fish', 'rounded', 'fish', 'slash', 2],
  ['rare', 'fish', 'semi', 'fish', 'split', 5],
];
const graphicName = { solid: 'Clean', rails: 'Rail Line', stripes: 'Pinline', nose_dip: 'Nose Dip', tail_dip: 'Tail Dip', panel: 'Panel', slash: 'Slash', split: 'Split' };
const tailName = { squash: 'Squash', swallow: 'Swallow', round: 'Round', round_pin: 'Round Pin', pin: 'Pin', fish: 'Twin Fish', square: 'Square', diamond: 'Diamond' };
const order = ['common', 'uncommon', 'rare'];
const counters = {};
const fixedBoards = [...legacyFixed, ...fishFixed]
  .sort((a, b) => classes.findIndex(c => c.id === a[1]) - classes.findIndex(c => c.id === b[1]) || order.indexOf(a[0]) - order.indexOf(b[0]))
  .map(([rarity, cls, nose, tail, graphic, scheme]) => {
    const k = `${cls}-${rarity}`;
    counters[k] = (counters[k] || 0) + 1;
    return {
      id: `board-${cls}-${rarity[0]}${String(counters[k]).padStart(2, '0')}`,
      name: `${tailName[tail]} ${graphicName[graphic]}`,
      rarity, board: { cls, nose, tail, graphic, scheme },
      sources: ['pack', 'store'],
      art: cls === 'fish' ? 'production' : 'drawn',
    };
  });

const generated = {
  note: 'Epic and Legendary boards are random combinations (decided), drawn from the class shapes above. A design is identified by class, nose, tail, graphic and scheme (their colour is fixed), so its id is stable and a player never pulls one they already own while unowned ones remain.',
  graphics: { epic: ['checker', 'sunburst', 'split', 'slash'], legendary: ['sunburst', 'checker', 'panel'] },
  schemes: 6,
  legendaryAnimated: true,
};

const setRewards = [
  ...classes.map(c => ({ id: `set-boards-${c.id}`, label: `${c.label} collector`, kind: 'boards', cls: c.id, coins: 1500, title: `${c.label} Collector` })),
  { id: 'set-boards-all', label: 'Full quiver', kind: 'boards', cls: null, coins: 6000, title: 'Shaper' },
  { id: 'set-epic-five', label: 'Five Epic designs', kind: 'generated', rarity: 'epic', count: 5, coins: 1000, title: null },
  { id: 'set-legendary-one', label: 'First Legendary', kind: 'generated', rarity: 'legendary', count: 1, coins: 1000, title: 'Glow Rider' },
];

// ---------------------------------------------------------------- wearables

// Slots. A wetsuit covers the body (it replaces boardshorts and a top on the water fit). Land fits are menu-only
// beach clothes: the surfer changes into the water fit to ride. Accessories show in both places.
const slots = {
  water_bottom: { label: 'Boardshorts', surfaces: ['ride', 'menu'], fit: 'water' },
  water_full: { label: 'Wetsuit', surfaces: ['ride', 'menu'], fit: 'water', replaces: ['water_bottom', 'water_top'] },
  water_top: { label: 'Rashguard', surfaces: ['ride', 'menu'], fit: 'water' },
  head: { label: 'Head', surfaces: ['ride', 'menu'], fit: 'water' },
  feet_water: { label: 'Booties', surfaces: ['ride', 'menu'], fit: 'water' },
  land_top: { label: 'Top', surfaces: ['menu'], fit: 'land' },
  land_bottom: { label: 'Bottoms', surfaces: ['menu'], fit: 'land' },
  land_head: { label: 'Hat', surfaces: ['menu'], fit: 'land' },
  land_feet: { label: 'Footwear', surfaces: ['menu'], fit: 'land' },
  neck: { label: 'Necklace', surfaces: ['ride', 'menu'], fit: 'any' },
  face: { label: 'Face', surfaces: ['menu'], fit: 'any' },
  wrist: { label: 'Wrist', surfaces: ['ride', 'menu'], fit: 'any' },
  leash: { label: 'Leash', surfaces: ['ride', 'menu'], fit: 'board' },
  traction: { label: 'Traction pad', surfaces: ['ride', 'menu'], fit: 'board' },
};
const slotOfCategory = { boardshorts: 'water_bottom', wetsuit: 'water_full', rashguard: 'water_top', head: 'head' };

const cosmetics = base.items.map(i => ({
  ...i,
  slot: slotOfCategory[i.category],
  surfaces: slots[slotOfCategory[i.category]].surfaces,
  sources: ['pack', 'store'],
  art: 'approved',
}));

// Additions: [id, name, category, slot, rarity, look, extra]
// Art state of the additions (WS05, art/production/hero/hero.json on PR 8): every item has menu-avatar art; these
// still need gameplay-rider frames.
const ridePending = new Set(['feet-booties', 'feet-booties-split', 'feet-booties-high', 'acc-shell-necklace', 'acc-cord-necklace',
  'acc-tooth-necklace', 'acc-puka-beads', 'acc-chain-gold', 'acc-pendant-pixel', 'acc-wristband', 'acc-watch', 'acc-watch-gold',
  'leash-black', 'leash-coil', 'leash-bigwave', 'leash-glow', 'pad-black', 'pad-grid', 'pad-arch', 'pad-lava', 'head-bigwave-hood',
  'top-impact-vest', 'contest-malibu', 'contest-lower_trestles', 'contest-snapper_rocks', 'contest-jeffreys_bay', 'contest-uluwatu',
  'contest-pipeline', 'contest-teahupoo', 'contest-waimea', 'contest-jaws', 'contest-mavericks', 'legend-shorts-prism', 'legend-suit-void']);
const R = { c: 'common', u: 'uncommon', r: 'rare', e: 'epic', l: 'legendary' };
const add = [];
function item(id, name, category, slot, r, look, extra = {}) {
  const rarity = R[r];
  add.push({
    id, name, category, rarity, look,
    recolourable: rarity === 'common' || rarity === 'uncommon' || rarity === 'rare',
    animated: rarity === 'legendary',
    slot, surfaces: slots[slot].surfaces,
    sources: extra.sources || ['pack', 'store'],
    art: ridePending.has(id) ? 'menu' : 'drawn',
    ...(extra.break ? { break: extra.break } : {}),
    ...(extra.set ? { set: extra.set } : {}),
    ...(extra.minLevel ? { minLevel: extra.minLevel } : {}),
  });
}

// Land tops (menu avatar; the reference look is a tank, camo cargos, beanie and a necklace).
item('land-tank', 'Tank top', 'land_top', 'land_top', 'c', { landTop: 'tank', landTopCol: 'white' });
item('land-tee', 'Tee', 'land_top', 'land_top', 'c', { landTop: 'tee', landTopCol: 'sky' });
item('land-longsleeve', 'Long sleeve', 'land_top', 'land_top', 'c', { landTop: 'longsleeve', landTopCol: 'navy' });
item('land-tank-stripe', 'Stripe tank', 'land_top', 'land_top', 'u', { landTop: 'tank', landTopCol: 'white', landTopPat: 'stripe', accCol: 'red' });
item('land-tee-pocket', 'Pocket tee', 'land_top', 'land_top', 'u', { landTop: 'tee', landTopCol: 'sand', landTopPat: 'pocket', accCol: 'teal' });
item('land-hoodie', 'Hoodie', 'land_top', 'land_top', 'u', { landTop: 'hoodie', landTopCol: 'grey' });
item('land-flannel', 'Flannel', 'land_top', 'land_top', 'u', { landTop: 'shirt', landTopCol: 'red', landTopPat: 'check', accCol: 'black' });
item('land-camp-shirt', 'Camp shirt', 'land_top', 'land_top', 'r', { landTop: 'shirt', landTopCol: 'teal', landTopPat: 'hibiscus', accCol: 'cream' });
item('land-hoodie-wave', 'Set wave hoodie', 'land_top', 'land_top', 'r', { landTop: 'hoodie', landTopCol: 'navy', landTopPat: 'wave', accCol: 'white' });
item('land-poncho', 'Change poncho', 'land_top', 'land_top', 'r', { landTop: 'poncho', landTopCol: 'sky', landTopPat: 'stripe', accCol: 'white' });
item('land-tee-sunset', 'Sunset tee', 'land_top', 'land_top', 'r', { landTop: 'tee', landTopCol: 'coral', landTopPat: 'sunset', accCol: 'gold' });
item('land-jacket-coach', 'Coach jacket', 'land_top', 'land_top', 'e', { landTop: 'jacket', landTopCol: 'black', landTopPat: 'tide-chart', accCol: 'mint' });
item('land-poncho-tiger', 'Tiger stripe poncho', 'land_top', 'land_top', 'e', { landTop: 'poncho', landTopCol: 'orange', landTopPat: 'tiger', accCol: 'black' });
item('land-hoodie-pixel', 'Pixel storm hoodie', 'land_top', 'land_top', 'e', { landTop: 'hoodie', landTopCol: 'purple', landTopPat: 'pixel', accCol: 'cyan' });
item('land-jacket-holo', 'Hologram jacket', 'land_top', 'land_top', 'l', { landTop: 'jacket', landTopCol: 'magenta', landTopPat: 'holo', accCol: 'cyan' });
item('land-poncho-aurora', 'Aurora poncho', 'land_top', 'land_top', 'l', { landTop: 'poncho', landTopCol: 'navy', landTopPat: 'aurora', accCol: 'aurora' });
// Land bottoms.
item('land-walkshorts', 'Walkshorts', 'land_bottom', 'land_bottom', 'c', { landBottom: 'walkshorts', landBottomCol: 'sand' });
item('land-chinos', 'Chinos', 'land_bottom', 'land_bottom', 'c', { landBottom: 'pants', landBottomCol: 'khaki' });
item('land-cargos-camo', 'Camo cargos', 'land_bottom', 'land_bottom', 'u', { landBottom: 'cargos', landBottomCol: 'olive', landBottomPat: 'camo', accCol: 'khaki' });
item('land-sweats', 'Sweatpants', 'land_bottom', 'land_bottom', 'u', { landBottom: 'sweats', landBottomCol: 'grey' });
item('land-cords', 'Cords', 'land_bottom', 'land_bottom', 'r', { landBottom: 'pants', landBottomCol: 'rust', landBottomPat: 'cord' });
item('land-cargos-night', 'Night camo cargos', 'land_bottom', 'land_bottom', 'r', { landBottom: 'cargos', landBottomCol: 'navy', landBottomPat: 'camo', accCol: 'black' });
item('land-pants-patch', 'Patchwork pants', 'land_bottom', 'land_bottom', 'e', { landBottom: 'pants', landBottomCol: 'denim', landBottomPat: 'patchwork', accCol: 'coral' });
item('land-pants-circuit', 'Mainframe pants', 'land_bottom', 'land_bottom', 'l', { landBottom: 'pants', landBottomCol: 'black', landBottomPat: 'circuit', accCol: 'cyan' });
// Land hats.
item('land-beanie', 'Beanie', 'land_head', 'land_head', 'c', { landHead: 'beanie', hatCol: 'navy' });
item('land-trucker', 'Trucker cap', 'land_head', 'land_head', 'c', { landHead: 'trucker', hatCol: 'white', accCol: 'navy' });
item('land-bucket', 'Bucket hat', 'land_head', 'land_head', 'u', { landHead: 'bucket', hatCol: 'sand' });
item('land-beanie-stripe', 'Stripe beanie', 'land_head', 'land_head', 'u', { landHead: 'beanie', hatCol: 'red', landHeadPat: 'stripe', accCol: 'white' });
item('land-visor', 'Visor', 'land_head', 'land_head', 'r', { landHead: 'visor', hatCol: 'mint' });
item('land-straw', 'Straw hat', 'land_head', 'land_head', 'r', { landHead: 'straw', hatCol: 'straw' });
item('land-beanie-shark', 'Shark beanie', 'land_head', 'land_head', 'e', { landHead: 'shark', hatCol: 'grey', accCol: 'white' });
// Footwear (menu only).
item('feet-bare', 'Barefoot', 'land_feet', 'land_feet', 'c', { landFeet: 'bare' }, { sources: ['starter'] });
item('feet-sandals', 'Sandals', 'land_feet', 'land_feet', 'c', { landFeet: 'sandals', feetCol: 'black' });
item('feet-sneakers', 'Canvas sneakers', 'land_feet', 'land_feet', 'u', { landFeet: 'sneakers', feetCol: 'white' });
item('feet-boots', 'Desert boots', 'land_feet', 'land_feet', 'r', { landFeet: 'boots', feetCol: 'tan' });
// Booties and gloves for cold water.
item('feet-booties', 'Booties', 'booties', 'feet_water', 'c', { booties: 'low', bootCol: 'black' });
item('feet-booties-split', 'Split-toe booties', 'booties', 'feet_water', 'u', { booties: 'split', bootCol: 'black' });
item('feet-booties-high', 'High booties', 'booties', 'feet_water', 'r', { booties: 'high', bootCol: 'navy' });
// Accessories.
item('acc-shell-necklace', 'Shell necklace', 'accessory', 'neck', 'c', { neck: 'shell', neckCol: 'cream' });
item('acc-cord-necklace', 'Cord necklace', 'accessory', 'neck', 'c', { neck: 'cord', neckCol: 'black' });
item('acc-tooth-necklace', 'Shark tooth', 'accessory', 'neck', 'u', { neck: 'tooth', neckCol: 'white' });
item('acc-puka-beads', 'Puka beads', 'accessory', 'neck', 'u', { neck: 'beads', neckCol: 'cream' });
item('acc-chain-gold', 'Gold chain', 'accessory', 'neck', 'r', { neck: 'chain', neckCol: 'gold' });
item('acc-pendant-pixel', 'Pixel pendant', 'accessory', 'neck', 'e', { neck: 'pendant', neckCol: 'cyan', neckPat: 'pixel' });
item('acc-sunnies', 'Sunglasses', 'accessory', 'face', 'c', { face: 'shades', faceCol: 'black' });
item('acc-sunnies-mirror', 'Mirror shades', 'accessory', 'face', 'u', { face: 'shades', faceCol: 'mirror' });
item('acc-zinc', 'Zinc stripe', 'accessory', 'face', 'u', { face: 'zinc', faceCol: 'white' });
item('acc-zinc-neon', 'Neon zinc', 'accessory', 'face', 'r', { face: 'zinc', faceCol: 'neon' });
item('acc-visor-holo', 'Holo visor shades', 'accessory', 'face', 'l', { face: 'visor', faceCol: 'holo' });
item('acc-wristband', 'Wristband', 'accessory', 'wrist', 'c', { wrist: 'band', wristCol: 'red' });
item('acc-watch', 'Tide watch', 'accessory', 'wrist', 'u', { wrist: 'watch', wristCol: 'black' });
item('acc-watch-gold', 'Gold tide watch', 'accessory', 'wrist', 'r', { wrist: 'watch', wristCol: 'gold' });
// Board accessories (seen on the board in the water and in the menu).
item('leash-black', 'Leash', 'board_accessory', 'leash', 'c', { leash: 'std', leashCol: 'black' });
item('leash-coil', 'Coil leash', 'board_accessory', 'leash', 'u', { leash: 'coil', leashCol: 'sky' });
item('leash-bigwave', 'Big-wave leash', 'board_accessory', 'leash', 'r', { leash: 'thick', leashCol: 'orange' });
item('leash-glow', 'Glow leash', 'board_accessory', 'leash', 'l', { leash: 'std', leashCol: 'glow' });
item('pad-black', 'Tail pad', 'board_accessory', 'traction', 'c', { pad: 'tail', padCol: 'black' });
item('pad-grid', 'Grid pad', 'board_accessory', 'traction', 'u', { pad: 'tail', padCol: 'grey', padPat: 'grid' });
item('pad-arch', 'Arch bar pad', 'board_accessory', 'traction', 'r', { pad: 'arch', padCol: 'mint' });
item('pad-lava', 'Magma pad', 'board_accessory', 'traction', 'e', { pad: 'arch', padCol: 'black', padPat: 'lava' });

// Level-track exclusives (the progression thread's level track names these rewards; they are never in packs).
item('head-bigwave-hood', 'Big-wave hood', 'head', 'head', 'r', { head: 'hood', hatCol: 'orange' }, { sources: ['level'], set: 'set-bigwave', minLevel: 19 });
item('top-impact-vest', 'Impact vest', 'rashguard', 'water_top', 'r', { top: 'impact', topCol: 'orange', accCol: 'black', shorts: 'long', shortsCol: 'black' }, { sources: ['level'], set: 'set-bigwave', minLevel: 19 });

// Contest prizes: one break-themed wearable per break, first clear (progression proposal v2). Only Newport is
// playable this sprint; the rest are ready for when their breaks are built.
const breaks = [
  ['newport', 'Newport', 'Pier stripe tee', 'land_top', { landTop: 'tee', landTopCol: 'white', landTopPat: 'pier', accCol: 'navy' }],
  ['malibu', 'Malibu', 'Point log shorts', 'water_bottom', { shorts: 'long', shortsCol: 'cream', pat: 'pinline', accCol: 'teal' }],
  ['lower_trestles', 'Lower Trestles', 'Cobblestone rash', 'water_top', { top: 'rash', topCol: 'grey', topPat: 'cobble', accCol: 'white', shorts: 'long', shortsCol: 'navy' }],
  ['snapper_rocks', 'Snapper Rocks', 'Superbank shorts', 'water_bottom', { shorts: 'mid', shortsCol: 'sky', pat: 'sandbar', accCol: 'gold' }],
  ['jeffreys_bay', 'Jeffreys Bay', 'Cape wetsuit', 'water_full', { suit: 'full', suitCol: 'black', panelCol: 'teal', suitPat: 'cape', accCol: 'teal' }],
  ['uluwatu', 'Uluwatu', 'Temple cliff shorts', 'water_bottom', { shorts: 'long', shortsCol: 'coral', pat: 'cliff', accCol: 'cream' }],
  ['pipeline', 'Pipeline', 'Second reef rash', 'water_top', { top: 'rash', topCol: 'red', topPat: 'reef', accCol: 'white', shorts: 'long', shortsCol: 'black' }],
  ['teahupoo', "Teahupo'o", 'Heavy water hood', 'head', { head: 'hood', hatCol: 'black', accCol: 'cyan' }],
  ['waimea', 'Waimea', 'Bay sentinel vest', 'water_top', { top: 'vest', topCol: 'yellow', topPat: 'bay', accCol: 'black', shorts: 'long', shortsCol: 'navy' }],
  ['jaws', 'Jaws', 'Tow-in wetsuit', 'water_full', { suit: 'full', suitCol: 'black', panelCol: 'red', suitPat: 'tow', accCol: 'red' }],
  ['mavericks', 'Mavericks', 'Cold monster suit', 'water_full', { suit: 'full', suitCol: 'navy', panelCol: 'navy', suitPat: 'fog', accCol: 'white' }],
];
const catOfSlot = { land_top: 'land_top', water_bottom: 'boardshorts', water_top: 'rashguard', water_full: 'wetsuit', head: 'head' };
for (const [id, , name, slot, look] of breaks) {
  item(`contest-${id}`, name, catOfSlot[slot], slot, 'e', look, { sources: ['contest'], break: id });
}

// Legend-level exclusives (after level 25: coins, exclusive boards, cosmetics; never tokens).
item('legend-shorts-prism', 'Prism', 'boardshorts', 'water_bottom', 'l', { shorts: 'long', shortsCol: 'white', pat: 'prism', accCol: 'aurora' }, { sources: ['legend'], minLevel: 25 });
item('legend-suit-void', 'Void', 'wetsuit', 'water_full', 'l', { suit: 'full', suitCol: 'black', panelCol: 'black', suitPat: 'stars', accCol: 'magenta' }, { sources: ['legend'], minLevel: 25 });
item('legend-hoodie-crown', 'Crown swell hoodie', 'land_top', 'land_top', 'l', { landTop: 'hoodie', landTopCol: 'gold', landTopPat: 'crown', accCol: 'white' }, { sources: ['legend'], minLevel: 25 });

const ids = new Set();
for (const c of [...cosmetics, ...add]) {
  if (ids.has(c.id)) throw new Error(`duplicate id ${c.id}`);
  ids.add(c.id);
}

const sets = [
  { id: 'set-bigwave', label: 'Big-wave kit', items: ['head-bigwave-hood', 'top-impact-vest'] },
  { id: 'set-reference', label: 'Lineup local', items: ['land-tank', 'land-cargos-camo', 'land-beanie', 'acc-shell-necklace'] },
];

const appearance = {
  ...base.freeAppearance,
  hair: [...base.freeAppearance.hair, 'afro', 'ponytail', 'shaved', 'braids'],
  note: 'Every hairstyle, hair colour and skin tone is free (decided). Menu-avatar art for all of them is in art/production/hero.',
};

const out = {
  status: 'provisional',
  note: 'Every collectible in SURF.EXE. Generated by tools/economy/make-collection.mjs; edit that script, not this file. Boards: what is collected is the design; only the class changes how a board rides. Wearables: `surfaces` says where an item shows (ride = gameplay sprite, menu = menu avatar). `art` is approved (owner-approved bulk run), drawn (menu avatar and gameplay rider), menu (menu avatar drawn, gameplay rider frames pending: show the base outfit while riding), production (drawn in art/production) or pending (no art yet). `sources` limits where an item can come from (pack, store, level, contest, legend, starter).',
  version: 1,
  boards: { classes, fixed: fixedBoards, generated, setRewards },
  slots,
  appearance,
  cosmetics: [...cosmetics, ...add],
  sets,
};
writeFileSync(join(repo, 'data', 'collection.json'), JSON.stringify(out, null, 1) + '\n');
const count = (f) => out.cosmetics.filter(f).length;
console.log(`boards: ${fixedBoards.length} fixed over ${classes.length} classes; wearables: ${out.cosmetics.length} (${count(c => c.art === 'menu')} awaiting ride frames, ${count(c => c.surfaces.includes('ride'))} on the gameplay sprite, ${count(c => c.surfaces.includes('menu'))} on the menu avatar)`);
