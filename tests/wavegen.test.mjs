import test from 'node:test';
import assert from 'node:assert/strict';
import { content, ride } from './helpers.mjs';
import { generateWave, generateSet, certifyWave, minSweetGapMm } from '../tools/wavegen/wavegen.mjs';
import { validateWave } from '../tools/validate-data.mjs';
import { makeReplay, verifyReplay } from '../prototype/sim/replay.js';
import { makeBot } from '../prototype/bots/bots.js';

const types = new Set(content.sectionTypes.map(t => t.id)), breaks = new Set(content.breaks.map(b => b.id));

test('same break and seed always produce the same WaveRecord', () => {
  assert.deepEqual(generateWave(content, 'newport', 4242), generateWave(content, 'newport', 4242));
  assert.notDeepEqual(generateWave(content, 'newport', 4242), generateWave(content, 'newport', 4243));
});

test('generated waves are structurally valid, end in a closeout, and respect real spacing', () => {
  for (const b of ['newport', 'tube_lab']) for (let seed = 1; seed <= 40; seed++) {
    const w = generateWave(content, b, seed);
    assert.deepEqual(validateWave(w, types, breaks, content.sectionTypes), [], w.id);
    assert.equal(w.sections.at(-1).type, 'closeout');
    for (let i = 1; i < w.sections.length; i++) {
      if (w.sections[i - 1].type === 'hollow') continue;
      const gap = w.sections[i].sweetMm - w.sections[i - 1].sweetMm;
      assert.ok(gap >= minSweetGapMm(content, 6000), `${w.id} sections ${i - 1}->${i} only ${gap} mm apart`);
    }
  }
});

test('05b no-input rides finish on 40 generated Newport waves with no score', () => {
  for (let seed = 500; seed < 540; seed++) {
    const r = ride(generateWave(content, 'newport', seed), () => ({ down: 0, aim: 0 }));
    assert.ok(['completed', 'closeout'].includes(r.d.outcome), `seed ${seed} ended ${r.d.outcome}`);
    assert.equal(r.sim.st.score, 0);
  }
});

test('heights are varied and correlated within a set', () => {
  const set = generateSet(content, 'newport', 7, 8).map(w => w.heightMm);
  assert.ok(new Set(set).size > 2);
  const G = content.breaks.find(b => b.id === 'newport').generator.heightMm;
  for (const h of set) assert.ok(h >= G[0] && h <= G[1]);
  const steps = set.slice(1).map((h, i) => Math.abs(h - set[i]));
  assert.ok(Math.max(...steps) < (G[1] - G[0]) * 0.6, 'neighbouring waves in a set do not swing across the full range');
});

test('WaveRecord identity: the certified wave is the ridden wave is the replayed wave', () => {
  const wave = certifyWave(content, generateWave(content, 'newport', 77));
  const r = ride(wave, makeBot('expert', 4));
  const replay = JSON.parse(JSON.stringify(makeReplay(content, r.sim, r.inputs)));
  assert.deepEqual(replay.wave, JSON.parse(JSON.stringify(wave)));
  assert.equal(replay.waveId, wave.id);
  assert.equal(verifyReplay(content, replay).ok, true);
});
