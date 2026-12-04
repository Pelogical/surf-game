// Mechanical validation batches. Usage: node tools/wavegen/batch.mjs [devCount] [heldOutCount]
// Development seeds are for tuning; held-out seeds are only ever reported.
import { writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { ROOT, loadContent } from '../load-content.mjs';
import { generateWave, certifyWave } from './wavegen.mjs';
import { runRide } from '../../prototype/sim/replay.js';
import { MODE } from '../../prototype/sim/sim.js';
import { makeBot, BOT_PROFILES } from '../../prototype/bots/bots.js';

const content = loadContent();
const DEV = { name: 'development', first: 1000, count: +(process.argv[2] || 60) };
const HELD = { name: 'held-out', first: 900000, count: +(process.argv[3] || 200) };
const BOT_SEEDS = { perfect: [1], expert: [11, 12, 13], novice: [21, 22, 23] };
const finished = o => o === 1 || o === 2;
const pct = (a, b) => b ? (100 * a / b).toFixed(1) + '%' : 'n/a';
const mean = a => a.length ? a.reduce((x, y) => x + y, 0) / a.length : 0;
const q = (a, p) => { if (!a.length) return 0; const s = [...a].sort((x, y) => x - y); return s[Math.min(s.length - 1, Math.floor(p * s.length))]; };

function rideStats(wave, inputFn) {
  const m = { errs: [], grades: {}, speeds: [], moves: {}, tube: { entered: 0, clean: 0, clipped: 0, maxDepth: [], ticks: [] }, landings: {} };
  const r = runRide(content, wave, {}, (t, sim) => { if (t % 30 === 0 && sim.st.mode !== MODE.DONE) m.speeds.push(sim.st.speedQ >> 8); return inputFn(t, sim); }, ev => {
    for (const e of ev) {
      if (e.type === 'maneuver_grade') { m.grades[e.grade] = (m.grades[e.grade] || 0) + 1; m.moves[e.move] = (m.moves[e.move] || 0) + 1; if (e.section >= 0) m.errs.push(e.errTicks); }
      else if (e.type === 'tube_entered') m.tube.entered++;
      else if (e.type === 'tube_exited') { if (e.clean) m.tube.clean++; else m.tube.clipped++; m.tube.maxDepth.push(e.maxDepthQ10); m.tube.ticks.push(e.ticks); }
      else if (e.type === 'air_landed') m.landings[e.quality] = (m.landings[e.quality] || 0) + 1;
    }
  });
  m.score = r.sim.st.score; m.outcome = r.sim.st.outcome; m.nMoves = r.sim.st.nMoves; m.ticks = r.sim.st.tick;
  return m;
}

// Degenerate strategies that should not approach the reference score.
const EXPLOITS = {
  'carve spam (hold 30, release, repeat)': () => t => ({ down: t % 90 < 30 ? 1 : 0, aim: 0 }),
  'snap spam (hold 30, release high, repeat)': () => t => ({ down: t % 72 < 30 ? 1 : 0, aim: 127 }),
  'pump spam (tap every 6 ticks)': () => t => ({ down: t % 6 < 2 ? 1 : 0, aim: 0 }),
  'full-load carve loop (hold 50, repeat)': () => t => ({ down: t % 110 < 50 ? 1 : 0, aim: 0 }),
  'alternating snap/carve/drive loop': () => t => ({ down: t % 80 < 40 ? 1 : 0, aim: [127, 0, -127][Math.floor(t / 80) % 3] }),
};

function runBatch(breakId, set) {
  const out = { breakId, set: set.name, seeds: `${set.first}..${set.first + set.count - 1}`, waves: set.count, unplayable: [], bots: {}, exploits: {}, noInput: { finished: 0, scored: 0 } };
  const acc = {}; for (const k of Object.keys(BOT_SEEDS)) acc[k] = { rides: 0, finished: 0, scores: [], errs: [], grades: {}, speeds: [], moves: [], moveMix: {}, tube: { entered: 0, clean: 0, clipped: 0, maxDepth: [], ticks: [] }, landings: {}, overRef: 0, ratios: [] };
  const exAcc = {}; for (const k of Object.keys(EXPLOITS)) exAcc[k] = { ratios: [], finished: 0, n: 0 };
  const perWaveRatio = [];
  for (let i = 0; i < set.count; i++) {
    const seed = set.first + i;
    const wave = certifyWave(content, generateWave(content, breakId, seed));
    if (!wave.reference.playable) out.unplayable.push({ seed, noInputFinishes: wave.reference.noInputFinishes, cleanHits: wave.reference.perfectBotCleanHits, sections: wave.sections.length });
    if (wave.reference.noInputFinishes) out.noInput.finished++;
    if (wave.reference.noInputScoreMilli > 0) out.noInput.scored++;
    const ref = wave.reference.perfectBotMilli;
    const waveMeans = {};
    for (const [kind, seeds] of Object.entries(BOT_SEEDS)) {
      const a = acc[kind], sc = [];
      for (const bs of seeds) {
        const m = rideStats(wave, makeBot(kind, bs * 100003 + seed));
        a.rides++; if (finished(m.outcome)) a.finished++;
        a.scores.push(m.score); sc.push(m.score); a.errs.push(...m.errs); a.speeds.push(...m.speeds); a.moves.push(m.nMoves);
        for (const [g, n] of Object.entries(m.grades)) a.grades[g] = (a.grades[g] || 0) + n;
        for (const [g, n] of Object.entries(m.moves)) a.moveMix[g] = (a.moveMix[g] || 0) + n;
        for (const [g, n] of Object.entries(m.landings)) a.landings[g] = (a.landings[g] || 0) + n;
        a.tube.entered += m.tube.entered; a.tube.clean += m.tube.clean; a.tube.clipped += m.tube.clipped; a.tube.maxDepth.push(...m.tube.maxDepth); a.tube.ticks.push(...m.tube.ticks);
        if (kind !== 'perfect' && ref > 0) { a.ratios.push(m.score / ref); if (m.score > ref) a.overRef++; }
      }
      waveMeans[kind] = mean(sc);
    }
    if (waveMeans.novice > 0) perWaveRatio.push(waveMeans.expert / waveMeans.novice);
    if (i < 20) for (const [name, mk] of Object.entries(EXPLOITS)) {
      const m = rideStats(wave, mk()); exAcc[name].n++; if (finished(m.outcome)) exAcc[name].finished++;
      if (ref > 0) exAcc[name].ratios.push(m.score / ref);
    }
  }
  for (const [kind, a] of Object.entries(acc)) {
    const abs = a.errs.map(Math.abs);
    out.bots[kind] = {
      rides: a.rides, finishRate: pct(a.finished, a.rides), meanScore: +(mean(a.scores) / 1000).toFixed(2), p10Score: +(q(a.scores, 0.1) / 1000).toFixed(2), p90Score: +(q(a.scores, 0.9) / 1000).toFixed(2),
      movesPerRide: +mean(a.moves).toFixed(2), moveMix: a.moveMix, grades: a.grades,
      timingErrTicks: { meanAbs: +mean(abs).toFixed(2), p50Abs: q(abs, 0.5), p90Abs: q(abs, 0.9), meanSigned: +mean(a.errs).toFixed(2) },
      timingErrMs: { meanAbs: +(mean(abs) * 1000 / 60).toFixed(0), p90Abs: +(q(abs, 0.9) * 1000 / 60).toFixed(0) },
      speed: { mean: +mean(a.speeds).toFixed(1), p10: q(a.speeds, 0.1), p50: q(a.speeds, 0.5), p90: q(a.speeds, 0.9) },
      airLandings: a.landings,
      tube: { entered: a.tube.entered, cleanExits: a.tube.clean, clips: a.tube.clipped, meanMaxDepthPct: +(mean(a.tube.maxDepth) / 10.24).toFixed(0), meanSeconds: +(mean(a.tube.ticks) / 60).toFixed(1) },
      vsReference: kind === 'perfect' ? null : { meanRatio: +mean(a.ratios).toFixed(2), ridesAboveReference: a.overRef },
    };
  }
  out.expertToNoviceRatio = { ofMeans: +(mean(acc.expert.scores) / Math.max(1, mean(acc.novice.scores))).toFixed(2), medianPerWave: +q(perWaveRatio, 0.5).toFixed(2), wavesWhereNoviceScoredZero: set.count - perWaveRatio.length };
  for (const [name, a] of Object.entries(exAcc)) out.exploits[name] = { waves: a.n, finishRate: pct(a.finished, a.n), meanVsReference: +mean(a.ratios).toFixed(2), maxVsReference: +Math.max(0, ...a.ratios).toFixed(2) };
  return out;
}

function md(results) {
  const L = [];
  L.push('# M0 mechanical validation batch', '',
    `Sim ${content.sim.simVersion}, data ${content.dataHash}. Generated by \`node tools/wavegen/batch.mjs\`; fully deterministic.`, '',
    'This is a bot test: it validates mechanics, not feel. The M0 pass/fail targets live in the Consolidated Game Brief, which was not available, so **no verdicts are given here — only measurements**.', '',
    'Bot error models: ' + Object.entries(BOT_PROFILES).map(([k, p]) => `${k}: timing sum of three uniform ±${p.timingK} ticks${p.bias ? ' +' + p.bias + ' late bias' : ''}, read accuracy ${p.readPct}%, skips ${p.skipPct}%`).join('; ') + '.', '');
  for (const r of results) {
    L.push(`## ${r.breakId} — ${r.set} seeds ${r.seeds} (${r.waves} waves)`, '');
    L.push(`No-input rides finishing: ${pct(r.noInput.finished, r.waves)}; no-input rides with any score: ${r.noInput.scored}. Unplayable seeds: ${r.unplayable.length}${r.unplayable.length ? ' (' + r.unplayable.map(u => u.seed).join(', ') + ')' : ''}.`, '');
    L.push('| Bot | Rides | Finish rate | Mean score | p10–p90 | Moves/ride | Timing |err| mean / p90 | Speed mean (p10–p90) | Score vs reference |', '| --- | --- | --- | --- | --- | --- | --- | --- | --- |');
    for (const [k, b] of Object.entries(r.bots)) L.push(`| ${k} | ${b.rides} | ${b.finishRate} | ${b.meanScore} | ${b.p10Score}–${b.p90Score} | ${b.movesPerRide} | ${b.timingErrMs.meanAbs} ms / ${b.timingErrMs.p90Abs} ms | ${b.speed.mean} (${b.speed.p10}–${b.speed.p90}) | ${b.vsReference ? b.vsReference.meanRatio + ' (' + b.vsReference.ridesAboveReference + ' rides above)' : 'is the reference'} |`);
    L.push('', `Expert-to-Novice score ratio: ${r.expertToNoviceRatio.ofMeans} (ratio of means), ${r.expertToNoviceRatio.medianPerWave} (median per wave; ${r.expertToNoviceRatio.wavesWhereNoviceScoredZero} waves excluded because the novice scored zero).`, '');
    L.push('| Bot | Grades | Move mix | Air landings | Tubes entered | Clean exits | Clips | Mean max depth | Mean tube time |', '| --- | --- | --- | --- | --- | --- | --- | --- | --- |');
    const kv = o => Object.entries(o).map(([a, b]) => `${a} ${b}`).join(', ') || '—';
    for (const [k, b] of Object.entries(r.bots)) L.push(`| ${k} | ${kv(b.grades)} | ${kv(b.moveMix)} | ${kv(b.airLandings)} | ${b.tube.entered} | ${b.tube.cleanExits} | ${b.tube.clips} | ${b.tube.entered ? b.tube.meanMaxDepthPct + '%' : '—'} | ${b.tube.entered ? b.tube.meanSeconds + ' s' : '—'} |`);
    L.push('', 'Degenerate strategies (first 20 waves), score as a fraction of the Perfect-bot reference:', '', '| Strategy | Finish rate | Mean | Max |', '| --- | --- | --- | --- |');
    for (const [k, e] of Object.entries(r.exploits)) L.push(`| ${k} | ${e.finishRate} | ${e.meanVsReference} | ${e.maxVsReference} |`);
    L.push('');
  }
  return L.join('\n') + '\n';
}

const results = [];
for (const breakId of ['newport', 'tube_lab']) for (const set of [DEV, HELD]) results.push(runBatch(breakId, set));
const dir = join(ROOT, 'tests/reports'); mkdirSync(dir, { recursive: true });
writeFileSync(join(dir, 'm0-batch.json'), JSON.stringify({ simVersion: content.sim.simVersion, dataHash: content.dataHash, results }, null, 1) + '\n');
writeFileSync(join(dir, 'm0-batch.md'), md(results));
console.log(md(results));
