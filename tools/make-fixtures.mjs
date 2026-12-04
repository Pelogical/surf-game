// Generates portable fixtures for cross-language parity (JS today, GDScript later).
// Run after any intentional simulation change, together with a simVersion bump.
import { writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { ROOT, loadContent, loadWave } from './load-content.mjs';
import { prngSeed, prngNext, prngInt, prngRange } from '../prototype/sim/prng.js';
import { idiv, rdiv, smoothQ, keysAt, mmToUnits } from '../prototype/sim/fixed.js';
import { hashInit, hashInt, hashStr, hex8 } from '../prototype/sim/hash.js';
import { runRide, makeReplay } from '../prototype/sim/replay.js';
import { checksum } from '../prototype/sim/sim.js';
import { makeBot } from '../prototype/bots/bots.js';

export function buildFixtures() {
  const content = loadContent();
  const prng = [0, 1, 42, 20261204, 0xFFFFFFFF, 0x9E3779B9].map(seed => {
    const a = prngSeed(seed), b = prngSeed(seed), c = prngSeed(seed);
    return { seed, next: Array.from({ length: 8 }, () => prngNext(a)), int100: Array.from({ length: 8 }, () => prngInt(b, 100)), range_m7_7: Array.from({ length: 8 }, () => prngRange(c, -7, 7)) };
  });
  const pairs = [[7, 2], [-7, 2], [7, -2], [-7, -2], [1, 2], [-1, 2], [3, 2], [-3, 2], [1000003, 60], [-1000003, 60], [0, 5]];
  const math = {
    idiv: pairs.map(([a, b]) => [a, b, idiv(a, b)]),
    rdiv: pairs.map(([a, b]) => [a, b, rdiv(a, b)]),
    smoothQ: [-5, 0, 1, 100, 256, 512, 700, 1023, 1024, 2000].map(t => [t, smoothQ(t)]),
    keysAt: [-10, 0, 150, 350, 435, 520, 700, 1024, 5000].map(x => [x, keysAt([[0, 1024], [350, 500], [520, -250], [700, 300], [1024, 1024]], x)]),
    mmToUnits: [0, 1, 999, 1000, 6500, 216000].map(mm => [mm, mmToUnits(mm)]),
    hashInt: [0, 1, -1, 255, 65536, 14155776, -25600].map(v => [v, hex8(hashInt(hashInit(), v))]),
    hashStr: ['', 'a', 'sim.json'].map(s => [s, hex8(hashStr(hashInit(), s))]),
  };
  const rides = [];
  const cases = [['newport_rep', 'none', 0], ['newport_rep', 'perfect', 7], ['newport_rep', 'expert', 3], ['newport_rep', 'novice', 5],
    ['tube_lab', 'none', 0], ['tube_lab', 'perfect', 7], ['tube_lab', 'expert', 3], ['tube_lab', 'novice', 5]];
  for (const [waveName, bot, seed] of cases) {
    const sums = [];
    const fn = bot === 'none' ? () => ({ down: 0, aim: 0 }) : makeBot(bot, seed);
    const r = runRide(content, loadWave(waveName), {}, (t, sim) => { if (t % 60 === 0) sums.push(hex8(checksum(sim))); return fn(t, sim); });
    rides.push({ name: `${waveName}-${bot}`, bot, botSeed: seed, checksumEvery60Ticks: sums, replay: makeReplay(content, r.sim, r.inputs) });
  }
  return { prng, math, rides, simVersion: content.sim.simVersion, dataHash: content.dataHash };
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const f = buildFixtures();
  const dir = join(ROOT, 'tests/fixtures');
  mkdirSync(join(dir, 'replays'), { recursive: true });
  const head = { simVersion: f.simVersion, dataHash: f.dataHash };
  writeFileSync(join(dir, 'prng.json'), JSON.stringify({ spec: 'xorshift32, see prototype/sim/prng.js', cases: f.prng }, null, 1) + '\n');
  writeFileSync(join(dir, 'math.json'), JSON.stringify(f.math, null, 1) + '\n');
  writeFileSync(join(dir, 'sim.json'), JSON.stringify({ ...head, rides: f.rides.map(r => ({ name: r.name, bot: r.bot, botSeed: r.botSeed, totalTicks: r.replay.totalTicks, result: r.replay.result, checksum: r.replay.checksum, checksumEvery60Ticks: r.checksumEvery60Ticks })) }, null, 1) + '\n');
  for (const r of f.rides) writeFileSync(join(dir, 'replays', r.name + '.replay.json'), JSON.stringify(r.replay) + '\n');
  console.log(`fixtures written for sim ${f.simVersion} data ${f.dataHash}`);
  for (const r of f.rides) console.log(`  ${r.name.padEnd(22)} ticks ${String(r.replay.totalTicks).padStart(5)}  score ${String(r.replay.result.scoreMilli).padStart(6)}  ${r.replay.result.outcome.padEnd(10)} ${r.replay.checksum}`);
}
