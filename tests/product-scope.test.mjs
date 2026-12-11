// data/product_scope.json (owner 2026-12-11: free surf at Lower Trestles; career, XP, coins, packs, shop paused).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readJson } from '../tools/load-content.mjs';
import { validateProductScope } from '../tools/validate-data.mjs';

const P = readJson('data/product_scope.json'), B = readJson('data/breaks.json'), C = readJson('data/campaign.json');

test('the shipped scope is free surf at Lower Trestles with every paused system off', () => {
  assert.deepEqual(validateProductScope(P, B, C), []);
  assert.equal(P.playBreak, 'lower_trestles');
  assert.ok(P.allContentFree);
  for (const [k, v] of Object.entries(P.systems)) assert.equal(v, false, `${k} is paused`);
  assert.ok(P.hiddenBreaks.includes('newport'), 'Newport is kept for regression, hidden from players');
});

test('the validator catches a deleted hidden break, an unknown system and a fallback with no waves', () => {
  const bad = structuredClone(P);
  bad.hiddenBreaks = ['nowhere'];
  bad.systems.leaderboards = true;
  bad.fallbackBreak = 'malibu';
  const errs = validateProductScope(bad, B, C);
  assert.ok(errs.some(e => e.includes('nowhere')));
  assert.ok(errs.some(e => e.includes('leaderboards')));
  assert.ok(errs.some(e => e.includes('malibu')));
});
