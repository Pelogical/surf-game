// Riding styles: original names, scalable data, no pay-to-win.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, existsSync } from 'node:fs';

const D = JSON.parse(readFileSync(new URL('../data/riding_styles.json', import.meta.url)));
const POSE = ['width', 'comp', 'turnComp', 'tuck', 'hipFore', 'torso', 'armLow', 'armWide', 'armAct', 'lead', 'flow', 'pumpT', 'pumpBody', 'extend', 'airTuck', 'airArms'];
// fields that would change performance; a style must never carry any of them
const PERFORMANCE = ['speed', 'turnRate', 'grip', 'pumpGain', 'airHeight', 'tubeFit', 'scoreBonus', 'stats', 'bodyHeight', 'physics'];

test('every style has an id, original name, archetype, unlock and the full pose set', () => {
  assert.ok(D.styles.length >= 6);
  const ids = new Set();
  for (const s of D.styles) {
    assert.ok(!ids.has(s.id), 'duplicate ' + s.id); ids.add(s.id);
    assert.match(s.id, /^[a-z_]+$/);
    for (const k of ['name', 'archetype', 'inspiredBy']) assert.ok(typeof s[k] === 'string' && s[k].length > 2, s.id + '.' + k);
    for (const k of POSE) assert.ok(Number.isInteger(s.posePct[k]), `${s.id}.posePct.${k} must be an integer`);
    assert.ok(['tall', 'compact', 'drag'].includes(s.tubePosture));
    assert.ok(Number.isInteger(s.unlock.level) && s.unlock.level >= 1);
    assert.ok(Number.isInteger(s.unlock.coins) && s.unlock.coins >= 0);
  }
  assert.ok(ids.has(D.defaultStyle));
});

test('the default style is free from the start; every other style needs level, a related skill and coins', () => {
  for (const s of D.styles) {
    if (s.id === D.defaultStyle) { assert.equal(s.unlock.coins, 0); assert.equal(s.unlock.level, 1); assert.equal(s.unlock.skill, null); continue; }
    assert.ok(s.unlock.level > 1 && s.unlock.coins > 0, s.id);
    assert.ok(s.unlock.skill && typeof s.unlock.skill.metric === 'string' && Number.isInteger(s.unlock.skill.count) && s.unlock.skill.label, s.id);
  }
});

test('no style carries anything that changes performance (expensive styles are not better)', () => {
  assert.equal(D.performanceIdentical, true);
  const scan = (o, path) => { for (const [k, v] of Object.entries(o)) { assert.ok(!PERFORMANCE.includes(k), `${path}.${k} is a performance field`); if (v && typeof v === 'object') scan(v, path + '.' + k); } };
  for (const s of D.styles) scan(s, s.id);
});

test('pose values stay in a believable range so no style breaks the rig', () => {
  const R = { width: [80, 125], comp: [-10, 25], turnComp: [70, 160], tuck: [60, 140], hipFore: [-10, 15], torso: [0, 30], armLow: [-15, 15], armWide: [70, 160], armAct: [50, 160], lead: [20, 55], flow: [50, 200], pumpT: [75, 140], pumpBody: [40, 140], extend: [50, 170], airTuck: [20, 100], airArms: [20, 100] };
  for (const s of D.styles) for (const [k, [a, b]] of Object.entries(R)) assert.ok(s.posePct[k] >= a && s.posePct[k] <= b, `${s.id}.${k}=${s.posePct[k]} outside ${a}..${b}`);
});

test('no real surfer names appear in player-facing text', () => {
  // a short list of well-known pro surnames that were research references; none may ship in the game text
  const banned = /slater|irons|medina|florence|curren|fanning|parko|parkinson|toledo|ferreira|occy|occhilupo|lopez|machado|dorian|reynolds|coffin|wright|robinson|moore|gilmore/i;
  for (const s of D.styles) for (const k of ['name', 'archetype', 'inspiredBy']) assert.ok(!banned.test(s[k]), `${s.id}.${k}: ${s[k]}`);
});

test('the prototype style table matches the data file', () => {
  const p = new URL('../tools/art/pixel-look/v5/styles.js', import.meta.url);
  if (!existsSync(p)) return;
  const STYLES = new Function(readFileSync(p, 'utf8') + ';return STYLES')();
  for (const s of D.styles) {
    const j = STYLES[s.id]; assert.ok(j, 'prototype is missing ' + s.id);
    assert.equal(s.name, j.name);
    assert.equal(s.posePct.tuck, Math.round(j.tuck * 100)); assert.equal(s.posePct.flow, Math.round(j.flow * 100)); assert.equal(s.tubePosture, j.tube);
  }
});
