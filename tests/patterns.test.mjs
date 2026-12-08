// Garment pattern rules (tools/art/sprites/patterns.mjs) against their cross-language fixtures.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { pattern, PATTERN_IDS } from '../tools/art/sprites/patterns.mjs';

const fx = JSON.parse(fs.readFileSync(new URL('../art/cosmetics/pattern_fixtures.json', import.meta.url), 'utf8'));
const CODE = { base: '012', acc: 'abc', acc2: 'xyz' };

test('every pattern id used by collection.json has a rule', () => {
  const items = JSON.parse(fs.readFileSync(new URL('../data/collection.json', import.meta.url), 'utf8')).cosmetics;
  for (const it of items) for (const k of ['pat', 'suitPat', 'topPat'])
    if (it.look && it.look[k]) assert.ok(PATTERN_IDS.includes(it.look[k]), `${it.id}: ${k} ${it.look[k]}`);
});

test('patterns.mjs reproduces pattern_fixtures.json', () => {
  for (const c of fx.cases) c.rows.forEach((row, i) => {
    let got = '';
    for (let j = 0; j < row.length; j++) { const d = pattern(c.id, c.kind, i / 16, -1 + j / 8, { phase: c.phase, x: j, y: i }); got += d ? CODE[d.part][d.tone] : '.'; }
    assert.equal(got, row, `${c.id} ${c.kind} phase ${c.phase} row ${i}`);
  });
});
