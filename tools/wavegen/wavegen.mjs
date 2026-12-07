// Deterministic wave generator. One WaveRecord = one identity: the record that is
// selected is the record that is ridden and the record embedded in the replay.
import { prngSeed, prngInt, prngRange } from '../../prototype/sim/prng.js';
import { hashInit, hashStr } from '../../prototype/sim/hash.js';
import { createSim, speedToVel } from '../../prototype/sim/sim.js';
import { runRide } from '../../prototype/sim/replay.js';
import { makeBot } from '../../prototype/bots/bots.js';

export const GENERATOR_VERSION = 'wavegen-0.2.0';

// Distance (mm) the surfer needs between two sweet spots to finish one move and
// prepare the next: worst-case move tail (including air time and recovery), a full load,
// and the next move's lead-in, at the fastest sustained speed for this peel rate.
export function minSweetGapMm(content, peelMmps) {
  const S = content.sim;
  let tail = 0, lead = 0;
  for (const m of content.moves) {
    const apexT = Math.max(1, Math.round(m.durationTicks * m.apexQ10 / 1024));
    let t = m.durationTicks - apexT;
    if (m.kind === 'air') t = Math.ceil(2 * (m.air.launchVzMmps * 1.25) / S.air.gravityMmps2 * S.tickHz) + S.air.sketchRecoverTicks;
    if (m.kind === 'tube') continue;   // a tube ride ends where the barrel ends, not on a timer
    tail = Math.max(tail, t); lead = Math.max(lead, apexT);
  }
  const ticks = tail + S.gesture.loadTicks + S.gesture.tapMaxTicks + lead + S.link.windowTicks;
  return Math.ceil(ticks / S.tickHz * peelMmps * 1.2);
}

// `skip`: section types left out of this wave (a hollow section below the break's hollowMinHeightMm).
function pick(rng, weights, skip = '') {
  const entries = Object.entries(weights).filter(([k, w]) => w > 0 && k !== skip);
  let total = 0; for (const [, w] of entries) total += w;
  let r = prngInt(rng, total);
  for (const [k, w] of entries) { if (r < w) return k; r -= w; }
  return entries[0][0];
}

// heightMm: optional, supplied by generateSet so heights are correlated inside a set.
export function generateWave(content, breakId, seed, heightMm) {
  const brk = content.breaks.find(b => b.id === breakId);
  if (!brk) throw new Error('unknown break ' + breakId);
  const G = brk.generator;
  const rng = prngSeed((seed ^ hashStr(hashInit(), breakId)) >>> 0);
  const r1000 = (lo, hi) => Math.round(prngRange(rng, lo, hi) / 100) * 100;
  const height = heightMm || r1000(G.heightMm[0], G.heightMm[1]);
  const n = prngRange(rng, G.sectionCount[0], G.sectionCount[1]);
  const sections = [];
  let cursor = 0, prevSweet = null, prevType = null, hollowCount = 0;
  for (let i = 0; i < n; i++) {
    // Barrels only on waves tall enough for the break (Newport: its largest waves only).
    let type = i === 0 ? 'open_wall' : pick(rng, G.typeWeights, height < (G.hollowMinHeightMm | 0) ? 'hollow' : '');
    if (type === prevType && type !== 'open_wall') type = 'open_wall';      // no identical features back to back
    const t = content.sectionTypes.find(x => x.id === type);
    const peel = r1000(G.peelMmps[0], G.peelMmps[1]);
    let len = r1000(G.sectionLengthMm[0], G.sectionLengthMm[1]);
    if (t.barrel) len = Math.max(len, r1000(Math.round(G.sectionLengthMm[1] * 0.6), G.sectionLengthMm[1]));
    else len = Math.min(len, 42000);
    let sweetOff = Math.round(len * prngRange(rng, t.barrel ? 26 : 55, t.barrel ? 34 : 72) / 100 / 100) * 100;
    // spacing from real timing, not from nominal ticks: push the sweet spot (and grow the section) until reachable
    const need = minSweetGapMm(content, peel);
    const earliest = prevSweet === null ? 10000 + Math.ceil(need * 0.55) : prevSweet + need;
    if (cursor + sweetOff < earliest) { sweetOff = Math.ceil((earliest - cursor) / 100) * 100; len = Math.max(len, sweetOff + 8000); }
    let pace = [[0, 1024], [1024, 1024]], barrel = 0;
    if (t.barrel) {
      barrel = r1000(G.barrelMm[0], G.barrelMm[1]); hollowCount++;
      // hollow-section pace changes: the pocket speeds up and slows down along the section
      const k = prngRange(rng, 2, 3); pace = [[0, 1024], [280, 1024]];
      let u = 280;
      for (let j = 0; j < k; j++) {
        const q = j % 2 === 0 ? prngRange(rng, 1075, 1140) : prngRange(rng, 930, 985);
        u += prngRange(rng, 90, 130); pace.push([u, q]); u += prngRange(rng, 90, 130); pace.push([u, q]);
      }
      pace.push([1024, 1024]);
    }
    sections.push({ type, startMm: cursor, lengthMm: len, sweetMm: cursor + sweetOff, peelMmps: peel, pace, barrelMm: barrel });
    prevSweet = cursor + sweetOff; cursor += len; prevType = type;
  }
  const coLen = Math.max(G.closeoutLengthMm, 40000);
  const coNeed = minSweetGapMm(content, G.peelMmps[1]);
  const coSweet = Math.max(cursor + 20000, prevSweet + coNeed);
  const coTotal = Math.max(coLen, coSweet - cursor + 16000);
  sections.push({ type: 'closeout', startMm: cursor, lengthMm: coTotal, sweetMm: coSweet, peelMmps: G.closeoutPeelMmps, pace: [[0, 1024], [1024, 1024]], barrelMm: 0 });
  cursor += coTotal;
  return { id: `${breakId}-s${seed}`, breakId, seed, generatorVersion: GENERATOR_VERSION, heightMm: height, lengthMm: cursor, startSurferMm: 10000, startFoamMm: 0, sections };
}

// A set of waves with correlated heights (each wave leans toward the previous one).
export function generateSet(content, breakId, setSeed, count) {
  const G = content.breaks.find(b => b.id === breakId).generator;
  const rng = prngSeed((setSeed * 2654435761) >>> 0);
  const out = []; let h = prngRange(rng, G.heightMm[0], G.heightMm[1]);
  for (let i = 0; i < count; i++) {
    const fresh = prngRange(rng, G.heightMm[0], G.heightMm[1]);
    h = Math.round((h * G.groupCorrelationQ10 + fresh * (1024 - G.groupCorrelationQ10)) / 1024 / 100) * 100;
    out.push(generateWave(content, breakId, setSeed * 100 + i, h));
  }
  return out;
}

// Surfability is measured by riding, not assumed. Adds a `reference` block.
export function certifyWave(content, wave) {
  const idle = runRide(content, wave, {}, () => ({ down: 0, aim: 0 }));
  let hits = 0, grades = 0;
  const perfect = runRide(content, wave, {}, makeBot('perfect', 1), ev => { for (const e of ev) if (e.type === 'maneuver_grade') { grades++; if (e.grade === 'perfect' || e.grade === 'good') hits++; } });
  const ok = o => o === 1 || o === 2;
  const playable = ok(idle.sim.st.outcome) && ok(perfect.sim.st.outcome) && hits >= Math.ceil(wave.sections.length * 0.6);
  return Object.assign({}, wave, { reference: {
    simVersion: content.sim.simVersion, dataHash: content.dataHash,
    perfectBotMilli: perfect.sim.st.score, perfectBotCleanHits: hits, perfectBotMoves: grades,
    noInputFinishes: ok(idle.sim.st.outcome), noInputScoreMilli: idle.sim.st.score, playable,
    note: 'perfectBotMilli is a reference score, not a proven maximum',
  } });
}
