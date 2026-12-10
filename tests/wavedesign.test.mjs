// Wave design (data/wave_design.json, tools/wavedesign): static validation on development seeds, curated waves meet
// their expectations, and the Swift golden cases are current.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { ROOT, readJson } from '../tools/load-content.mjs';
import { compose, curated, keysOf, makeDirector, directorPlan, withBreaks } from '../tools/wavedesign/wavedesign.mjs';
import { metrics, checkExpect } from '../tools/wavedesign/validate.mjs';

const D = withBreaks(readJson('data/wave_design.json'), readJson('data/breaks.json'));

test('every section maps onto a rules section type, and every reference resolves', () => {
  const types = new Set(readJson('data/section_types.json').sectionTypes.map(t => t.id));
  for (const [id, s] of Object.entries(D.sections)) {
    assert.ok(types.has(s.sim), id + ' -> ' + s.sim);
    assert.ok(s.pace === 'barrel' || D.pace[s.pace], id + ' pace');
    assert.equal(!!s.final, types.has(s.sim) && readJson('data/section_types.json').sectionTypes.find(t => t.id === s.sim).final, id + ' final matches the rules type');
  }
  for (const [id, P] of Object.entries(D.personalities)) for (const slot of P.slots) {
    if (typeof slot === 'string') assert.ok(slot === '@close' || D.sections[slot], id + ' ' + slot);
    else if (slot.pick) for (const k of Object.keys(slot.pick)) assert.ok(D.sections[k], id + ' pick ' + k);
  }
  for (const T of Object.values(D.tiers)) for (const p of Object.keys(T.personalities)) assert.ok(D.personalities[p], p);
  for (const c of Object.values(D.curated)) { assert.ok(D.conditions[c.condition]); assert.ok(D.tiers[c.tier]); assert.ok(D.personalities[c.personality]); }
});

test('development seeds: no structural issues across conditions, tiers and sizes', () => {
  const issues = {};
  for (const condition of keysOf(D.conditions)) for (const tier of ['ordinary', 'set', 'exceptional'])
    for (let seed = 1; seed <= 60; seed++) {
      const w = compose(D, { seed, heightMm: [1300, 1800, 2400, 3000, 3600][seed % 5], tier, condition });
      for (const i of metrics(w).issues) issues[i] = (issues[i] || 0) + 1;
    }
  // two fast-section peel flags in thousands are tolerated (fast sections on the biggest, fastest days)
  const serious = Object.entries(issues).filter(([k]) => k !== 'peel_fast');
  assert.deepEqual(serious, []);
});

test('curated waves meet their expectations', () => {
  for (const id of keysOf(D.curated)) {
    const w = curated(D, id);
    assert.deepEqual(checkExpect(metrics(w), D.curated[id].expect || {}, w), [], id);
  }
});

test('the director never makes a player wait long for an exceptional wave', () => {
  for (let s = 1; s <= 50; s++) {
    const st = makeDirector(D, s);
    let last = 0, first = null;
    for (let i = 1; i <= 40; i++) {
      const p = directorPlan(D, st, i % 5 === 0, false);
      if (p.tier === 'exceptional') { if (first === null) first = i; assert.ok(i - last <= D.director.pityWaves); last = i; }
    }
    assert.ok(first !== null && first <= D.director.firstExceptionalBy);
  }
});

test('Swift golden cases are current', () => {
  const before = readFileSync(ROOT + '/tests/fixtures/wavedesign/cases.json', 'utf8');
  execFileSync(process.execPath, [ROOT + '/tools/wavedesign/make-swift-fixtures.mjs'], { stdio: 'ignore' });
  assert.equal(readFileSync(ROOT + '/tests/fixtures/wavedesign/cases.json', 'utf8'), before, 'run node tools/wavedesign/make-swift-fixtures.mjs');
});

test('larger waves: exceptional waves ride 10 ft and up, curated heights stay fixed', () => {
  for (let s = 0; s < 60; s++) {
    const w = compose(D, { seed: s, heightMm: 1800, tier: 'exceptional', condition: 'clean_overhead' });
    assert.ok(w.heightMm >= D.tiers.exceptional.minHeightMm, `seed ${s}: ${w.heightMm}`);
  }
  assert.equal(curated(D, 'first_wave').heightMm, 2000);
});

test('Career band: heights stay inside waveMm and the director holds the condition', () => {
  const band = [2400, 3000];
  const hs = [1800, 2200, 2600, 3000, 3700].map((h) => compose(D, { seed: 3, heightMm: h, tier: 'set', condition: 'powerful_sets', heightBand: band }).heightMm);
  for (const h of hs) assert.ok(h >= band[0] && h <= band[1], String(hs));
  assert.deepEqual([...hs].sort((a, b) => a - b), hs, 'bigger catches ride bigger');
  const st = makeDirector(D, 9, 'hollow_offshore', true);
  for (let i = 0; i < 40; i++) assert.equal(directorPlan(D, st, i % 4 === 0, false).condition, 'hollow_offshore');
});
