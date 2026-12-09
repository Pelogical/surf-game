// Golden cases for the Swift port (game/SurfCore WaveDesign.swift).
// Usage: node tools/wavedesign/make-swift-fixtures.mjs  -> tests/fixtures/wavedesign/cases.json
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { ROOT, readJson } from '../load-content.mjs';
import { compose, curated, sectionMs, makeDirector, directorPlan, keysOf, withBreaks } from './wavedesign.mjs';

const D = withBreaks(readJson('data/wave_design.json'), readJson('data/breaks.json'));
const cases = [];
const conds = keysOf(D.conditions), tiers = ['ordinary', 'set', 'exceptional'];
let k = 0;
for (const condition of conds) for (const tier of tiers) for (const h of [1300, 2100, 3400]) {
  const seed = [1, 7, 34, 99, 1001, 4242, 77777, 2147480000, -5][k++ % 9];
  cases.push({ seed, heightMm: h, tier, condition, wave: compose(D, { seed, heightMm: h, tier, condition }) });
}
for (const seed of [3, 11]) cases.push({ seed, heightMm: 1800, tier: 'ordinary', condition: 'clean_overhead', closeout: true, peelPermille: 900,
  wave: compose(D, { seed, heightMm: 1800, tier: 'ordinary', condition: 'clean_overhead', closeout: true, peelPermille: 900 }) });
const cur = {};
for (const id of keysOf(D.curated)) cur[id] = curated(D, id);
const ms = cases.map(c => c.wave.sections.map(sectionMs));
const director = [];
for (const seed of [1, 2, 99]) {
  const st = makeDirector(D, seed);
  const plans = [];
  for (let i = 1; i <= 40; i++) plans.push(directorPlan(D, st, i % 5 === 0, i % 7 === 0));
  director.push({ seed, plans });
}
writeFileSync(join(ROOT, 'tests/fixtures/wavedesign/cases.json'), JSON.stringify({ version: D.version, cases, sectionMs: ms, curated: cur, director }) + '\n');
console.log('cases', cases.length, 'curated', Object.keys(cur).length);
