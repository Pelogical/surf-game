// Golden cases for the Swift port of generateWave (game/SurfCore WaveGen.swift).
// Usage: node tools/wavegen/make-swift-fixtures.mjs  -> tests/fixtures/wavegen/cases.json
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { ROOT, loadContent } from '../load-content.mjs';
import { generateWave, minSweetGapMm, GENERATOR_VERSION } from './wavegen.mjs';

const content = loadContent();
// minSweetGapMm is ceil(ticks / tickHz * peel * 1.2) with ticks fixed by the move data; Swift takes the ticks as data.
const ticks = Math.round(minSweetGapMm(content, 6000) / 1.2 / 6000 * content.sim.tickHz);
for (const p of [5000, 6000, 6500, 7000, 12000]) if (minSweetGapMm(content, p) !== Math.ceil(ticks / content.sim.tickHz * p * 1.2)) throw new Error('ticks ' + p);
const cases = [];
for (const seed of [1, 2, 3, 7, 34, 99, 1001, 4242, 77777, 2147480000]) cases.push({ seed, heightMm: null, wave: generateWave(content, 'newport', seed) });
for (const [seed, h] of [[5, 900], [6, 1500], [8, 1700], [9, 1600], [10, 1200]]) cases.push({ seed, heightMm: h, wave: generateWave(content, 'newport', seed, h) });
writeFileSync(join(ROOT, 'tests/fixtures/wavegen/cases.json'), JSON.stringify({ generatorVersion: GENERATOR_VERSION, sweetGapTicks: ticks, tickHz: content.sim.tickHz, cases }, null, 1) + '\n');
console.log('ticks', ticks, 'cases', cases.length);
