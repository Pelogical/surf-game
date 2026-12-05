// data/lineup.json: the lineup's paddling numbers and the Newport waves that come through it (decisions brief 4a).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { validateLineup } from '../tools/validate-data.mjs';

const L = JSON.parse(readFileSync(new URL('../data/lineup.json', import.meta.url)));
const exists = (f) => existsSync(new URL('../data/waves/' + f, import.meta.url)) || existsSync(new URL('../data/waves/generated/' + f, import.meta.url));

test('the lineup data passes and every wave it names is a WaveRecord in data/waves', () => {
  assert.deepEqual(validateLineup(L, exists), []);
});

test('the lineup sizes are fairly consistent: no rare big wave in the rotation', () => {
  const heights = L.waves.map((f) => JSON.parse(readFileSync(new URL('../data/waves/' + (existsSync(new URL('../data/waves/' + f, import.meta.url)) ? '' : 'generated/') + f, import.meta.url))).heightMm);
  assert.ok(Math.max(...heights) - Math.min(...heights) <= 500, `heights ${heights}`);
});

test('the validator catches a missing wave, a window longer than the approach and a paddle-out other than 3 s', () => {
  assert.ok(validateLineup({ ...L, waves: ['nowhere.json'] }, exists).some((e) => e.includes('nowhere.json')));
  assert.ok(validateLineup({ ...L, catchWindowMs: L.approachMs + 1 }, exists).some((e) => e.includes('catchWindowMs')));
  assert.ok(validateLineup({ ...L, missPaddleOutMs: 2000 }, exists).some((e) => e.includes('missPaddleOutMs')));
});
