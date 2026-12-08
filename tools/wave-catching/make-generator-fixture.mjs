// Golden wave records from genWave, so the Swift generator draws the same waves seed for seed.
// Regenerate after a generator change: node tools/wave-catching/make-generator-fixture.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import { genWave, rngFrom } from './sim.mjs';

const ROOT = new URL('../../', import.meta.url);
const cfg = JSON.parse(readFileSync(new URL('data/wave_catching.json', ROOT)));
const cases = [];
for (const kind of ['point', 'reef', 'beach']) for (const seed of [1, 7, 42, 1001]) for (const set of [false, true]) {
  const rng = rngFrom(seed); const waves = [];
  for (let i = 0; i < 6; i++) waves.push(genWave(cfg, kind, 6, rng, set));
  cases.push({ kind, seed, set, swellFt: 6, waves });
}
writeFileSync(new URL('tests/fixtures/wave-catching/generator.json', ROOT), JSON.stringify({ configVersion: cfg.version, cases }) + '\n');
console.log(cases.length, 'cases');
