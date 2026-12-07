import fs from 'node:fs';
import { MOVES, poseFor, renderOpts } from '/home/user/surf-game/tools/art/sprites/poses.mjs';
const lib = JSON.parse(fs.readFileSync('/home/user/surf-game/data/trick_library.json', 'utf8')).tricks;
const out = {};
for (const [id, mv] of Object.entries(MOVES)) {
  if (id.startsWith('lineup')) continue;
  const t = lib.find(x => x.id === id) || lib.find(x => x.move === id);
  out[id] = { name: t ? t.name : id.replace(/_/g, ' '), family: t ? t.family : 'other', trick: !!lib.find(x => x.id === id && mv.opportunity >= 100) };
  for (const s of ['FS', 'BS']) out[id][s] = mv.frames.map((c, i) => ({ p: poseFor(c, s), o: renderOpts(c, s), ph: mv.phases[i], c }));
}
fs.writeFileSync('/tmp/bl/moves.json', JSON.stringify(out));
console.log(Object.keys(out).length, (fs.statSync('/tmp/bl/moves.json').size / 1024 | 0) + ' KB');
