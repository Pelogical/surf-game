// Wave selection, paddling and takeoff: tuning targets for data/wave_catching.json (reference model in
// tools/wave-catching/sim.mjs; the native Swift build must match tests/fixtures/wave-catching/).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { rate, attempt, genWave, rngFrom } from '../tools/wave-catching/sim.mjs';

const cfg = JSON.parse(readFileSync(new URL('../data/wave_catching.json', import.meta.url)));
const weak = w => w.power < 0.95;
const base = { commitMs: 1200, n: 300 };

test('no paddling never catches a wave', () => {
  for (const kind of ['point', 'reef', 'beach']) assert.equal(rate(cfg, { ...base, kind, tapHz: 0 }).catch, 0, kind);
});

test('Stoke 0 still feels good: relaxed tapping catches ordinary waves inside the 3-6 s budget', () => {
  for (const kind of ['point', 'reef', 'beach']) {
    const r = rate(cfg, { ...base, kind, stoke: 0, tapHz: 4 });
    assert.ok(r.catch >= 0.9, `${kind} catch ${r.catch}`);
    assert.ok(r.ms >= 3000 && r.ms <= 6000, `${kind} commit->standing ${r.ms} ms`);
    assert.ok(r.taps <= 12, `${kind} taps ${r.taps}`);
  }
  const lazy = rate(cfg, { ...base, stoke: 0, tapHz: 2 });
  assert.ok(lazy.catch > 0.2 && lazy.catch < 0.9, 'slow tapping is a partial catch, not all or nothing: ' + lazy.catch);
});

test('Stoke 10 is clearly better: fewer taps, faster, more weak waves, fewer falls', () => {
  const r0 = rate(cfg, { ...base, stoke: 0, tapHz: 4 }), r10 = rate(cfg, { ...base, stoke: 10, tapHz: 4 });
  assert.ok(r10.taps <= r0.taps - 2, `taps ${r0.taps} -> ${r10.taps}`);
  assert.ok(r10.ms <= r0.ms - 500, `time ${r0.ms} -> ${r10.ms}`);
  assert.ok(r10.ms >= 2500, 'still a moment of anticipation at max Stoke');
  const w0 = rate(cfg, { ...base, stoke: 0, tapHz: 3, filter: weak }), w10 = rate(cfg, { ...base, stoke: 10, tapHz: 3, filter: weak });
  assert.ok(w10.catch >= w0.catch + 0.4, `weak waves ${w0.catch} -> ${w10.catch}`);
  const f0 = rate(cfg, { ...base, kind: 'reef', stoke: 0, tapHz: 4, popDelayMs: 600 }), f10 = rate(cfg, { ...base, kind: 'reef', stoke: 10, tapHz: 4, popDelayMs: 600 });
  assert.ok(f0.falls > 0.05 && f10.falls < f0.falls / 3, `slow pop falls ${f0.falls} -> ${f10.falls}`);
});

test('Stoke ranks improve monotonically', () => {
  let last = Infinity;
  for (const s of [0, 2, 4, 6, 8, 10]) { const r = rate(cfg, { ...base, stoke: s, tapHz: 4 }); assert.ok(r.ms <= last + 1, `rank ${s}`); last = r.ms; }
});

test('only hollow waves throw you over the falls; soft waves give a late drop', () => {
  const soft = { kind: 'point', ft: 6, power: 1, hollow: 0.9 }, hollow = { kind: 'reef', ft: 8, power: 1.2, hollow: 1.4 };
  const tl = { taps: [450, 700, 950, 1200, 1450, 1700, 1950, 2200, 2450, 2700, 2950], arriveMs: 1200, holdMs: null, popDelayMs: 2500 };
  assert.equal(attempt(cfg, soft, tl, 0).result, 'popped');
  assert.equal(attempt(cfg, soft, tl, 0).late, 1);
  assert.equal(attempt(cfg, hollow, tl, 0).result, 'falls');
  for (let i = 0; i < 200; i++) {
    const w = genWave(cfg, 'point', 6, rngFrom(100 + i));
    const r = attempt(cfg, w, tl, 0);
    if (r.result === 'falls') assert.ok(w.hollow * 1000 >= cfg.catch.hollowFallsAtPermille);
  }
});

test('generated waves stay in range and sets are bigger', () => {
  for (const kind of ['point', 'reef', 'beach']) {
    const rng = rngFrom(7); let n = 0, s = 0, nn = 0, ss = 0;
    for (let i = 0; i < 400; i++) {
      const set = i % 5 === 0, w = genWave(cfg, kind, 6, rng, set);
      assert.ok(w.ft > 2 && w.ft < 12 && w.power > 0.5 && w.power < 2 && w.rideMs > 3000, JSON.stringify(w));
      if (set) { s += w.ft; ss++; } else { n += w.ft; nn++; }
    }
    assert.ok(s / ss > (n / nn) * 1.2, kind + ' sets not bigger');
  }
});

test('golden fixtures match the reference model', () => {
  const dir = new URL('./fixtures/wave-catching/', import.meta.url), files = readdirSync(dir).filter(f => f.endsWith('.json') && f !== 'generator.json');
  assert.ok(files.length >= 10);
  for (const f of files) {
    const fx = JSON.parse(readFileSync(new URL(f, dir)));
    assert.equal(fx.configVersion, cfg.version);
    assert.deepEqual(attempt(cfg, fx.wave, fx.timeline, fx.stoke), fx.expect, f + ' (regenerate with node tools/wave-catching/make-fixtures.mjs after a deliberate tuning change)');
  }
});

test('generator fixture matches the reference model', () => {
  const fx = JSON.parse(readFileSync(new URL('./fixtures/wave-catching/generator.json', import.meta.url)));
  assert.equal(fx.configVersion, cfg.version);
  for (const c of fx.cases) { const rng = rngFrom(c.seed); for (const w of c.waves) assert.deepEqual(genWave(cfg, c.kind, c.swellFt, rng, c.set), w); }
});

test('session and camera config the native build reads', () => {
  const fr = cfg.session.free.streakMultPermille;
  assert.equal(fr[0], 1000); assert.equal(fr.at(-1), 5000);
  assert.equal(cfg.generator.streakSetEvery, 5);
  assert.equal(cfg.session.free.wipeResetsStreak, true);
  for (const k of ['A', 'B', 'C']) assert.ok(cfg.camera[k].blendMs || cfg.camera[k].posMm, k);
});
