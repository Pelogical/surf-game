// Stored fixtures must be reproduced exactly. The same files are the parity target for GDScript.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync } from 'node:fs';
import { readJson } from '../tools/load-content.mjs';
import { buildFixtures } from '../tools/make-fixtures.mjs';
import { verifyReplay } from '../prototype/sim/replay.js';
import { content } from './helpers.mjs';

const fresh = buildFixtures();

test('PRNG known-input fixtures', () => {
  assert.deepEqual(fresh.prng, readJson('tests/fixtures/prng.json').cases);
});
test('integer math and hash fixtures', () => {
  assert.deepEqual(JSON.parse(JSON.stringify(fresh.math)), readJson('tests/fixtures/math.json'));
});
test('deterministic simulation fixtures (per-second checksums)', () => {
  const stored = readJson('tests/fixtures/sim.json');
  assert.equal(stored.simVersion, content.sim.simVersion, 'sim changed: bump simVersion and run npm run fixtures');
  assert.equal(stored.dataHash, content.dataHash, 'data changed: run npm run fixtures');
  for (const s of stored.rides) {
    const f = fresh.rides.find(r => r.name === s.name);
    assert.deepEqual(f.checksumEvery60Ticks, s.checksumEvery60Ticks, s.name);
    assert.equal(f.replay.checksum, s.checksum, s.name);
    assert.equal(f.replay.result.scoreMilli, s.result.scoreMilli, s.name);
  }
});
test('stored replay files verify', () => {
  const files = readdirSync(new URL('./fixtures/replays/', import.meta.url)).filter(f => f.endsWith('.json'));
  assert.ok(files.length >= 8);
  for (const f of files) assert.equal(verifyReplay(content, readJson('tests/fixtures/replays/' + f)).ok, true, f);
});
