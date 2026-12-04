import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { buildContent, SIM_FILES } from '../prototype/sim/content.js';

export const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
export const readJson = rel => JSON.parse(readFileSync(join(ROOT, rel), 'utf8'));

export function loadContent() {
  const files = {};
  for (const f of [...SIM_FILES, 'free.json', 'trig_q10.json']) files[f] = readJson('data/' + f);
  return buildContent(files);
}
export const loadWave = name => readJson('data/waves/' + name + '.json');
