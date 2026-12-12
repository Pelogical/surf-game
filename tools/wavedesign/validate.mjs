// Seeded wave-design validation (static: geometry, pacing, variety). Usage:
//   node tools/wavedesign/validate.mjs [--seeds N] [--json out.json] [--held-out]
// Development seeds are 1..N; --held-out reports on seeds 1000001.. (tune on development seeds only, AGENTS.md).
// Dynamic checks (bots riding the waves through FreeSim per board class) are SurfCore WaveDesignHarnessTests.
import { writeFileSync } from 'node:fs';
import { readJson } from '../load-content.mjs';
import { compose, sectionMs, makeDirector, directorPlan, curated, keysOf, FEATURES, withBreaks } from './wavedesign.mjs';

const args = process.argv.slice(2);
const arg = (k, d) => { const i = args.indexOf(k); return i < 0 ? d : args[i + 1]; };
const N = +arg('--seeds', 400);
const base = args.includes('--held-out') ? 1000000 : 0;
const D = withBreaks(readJson('data/wave_design.json'), readJson('data/breaks.json'));
const V = { minRideMs: 12000, maxRideMs: 56000, peelMmps: [2600, 12000], minFeatureMs: 2600, cameraAheadMm: 30000, lookAheadMs: 1800,
  earliestCloseoutMs: 11000, minBarrelPerBodyH: 0.5 };
const SIZES = [1300, 1800, 2100, 2400, 2700, 3000, 3400];
// Wave pacing (data/free.json pacing, SurfCore Pacing.swift): each section's intensity 0..1024 from size, power,
// steepness and peel against the size's reference peel. Mirrors Pacing.intensity exactly (integer maths).
const PACING = readJson('data/free.json').pacing;
const TYPES = Object.fromEntries(readJson('data/section_types.json').sectionTypes.map(t => [t.id, t]));
const idivJ = (a, b) => Math.trunc(a / b);
const keysAtJ = (k, x) => { if (x <= k[0][0]) return k[0][1]; for (let i = 1; i < k.length; i++) if (x <= k[i][0]) return k[i - 1][1] + idivJ((k[i][1] - k[i - 1][1]) * (x - k[i - 1][0]), k[i][0] - k[i - 1][0]); return k[k.length - 1][1]; };
const rampJ = (v, r) => Math.max(0, Math.min(1024, idivJ((v - r[0]) * 1024, r[1] - r[0])));
export function intensity(waveMm, sim, peelMmps) {
  if (!PACING) return 0;
  const P = PACING, t = TYPES[sim] || {}, ref = Math.max(1, keysAtJ(P.peelRefByWaveMm, waveMm));
  const peelQ = idivJ(peelMmps * 1024, ref), peelI = Math.max(0, Math.min(1024, 512 + idivJ((peelQ - 1024) * 1024, Math.max(1, 2 * P.peelSpanQ10))));
  const sum = rampJ(waveMm, P.sizeMm) * P.sizeWeight + rampJ(t.powerQ10 ?? 1024, P.powerQ10) * P.powerWeight
    + rampJ(t.lipQ10 ?? 1024, P.lipQ10) * P.lipWeight + peelI * P.peelWeight;
  return Math.max(0, Math.min(1024, idivJ(sum, 1024)));
}

export function metrics(w) {
  const secs = w.sections.map(s => ({ d: s.design, ms: sectionMs(s), s }));
  let t = 0;
  for (const x of secs) { x.at = t; t += x.ms; }
  const ride = t;
  const issues = [], arc = [];   // arc: advisory intensity-arc flags (pacing), reported apart from structural issues
  const last = secs[secs.length - 1];
  if (!['closeout', 'close_soft'].includes(last.d)) issues.push('no_closing');
  secs.slice(0, -1).forEach(x => { if (['closeout', 'close_soft'].includes(x.d)) issues.push('closing_mid'); });
  if (ride < V.minRideMs) issues.push('ride_short');
  if (ride > V.maxRideMs) issues.push('ride_long');
  for (const x of secs) {
    if (x.s.peelMmps < V.peelMmps[0] || x.s.peelMmps > V.peelMmps[1] && x.d !== 'closeout') issues.push('peel_' + x.d);
    if (FEATURES.includes(x.d) && x.ms < V.minFeatureMs) issues.push('cramped_' + x.d);
    // camera: the section's start must be visible (cameraAheadMm ahead of the pocket) for lookAheadMs before the pocket reaches it
    const aheadMs = V.cameraAheadMm * w.heightMm / 2100 * 1000 / x.s.peelMmps;
    if (FEATURES.includes(x.d) && aheadMs < V.lookAheadMs) issues.push('unreadable_' + x.d);
  }
  for (let i = 1; i < secs.length; i++) {
    const a = secs[i - 1], b = secs[i];
    for (const [p, q] of D.forbid) if (a.d === p && b.d === q) issues.push(`forbidden_${p}_${q}`);
    if (a.d === b.d && a.d !== 'open_wall') issues.push('repeat_' + a.d);
    if ((b.d === 'aerial' || b.d === 'hollow') && a.ms < D.leadInMs && i > 1) issues.push('no_leadin_' + b.d);
  }
  const hollows = secs.filter(x => x.d === 'hollow');
  if (hollows.length && w.heightMm < (D.conditions[w.design.condition].hollowMinMm || D.hollowMinMm)) issues.push('hollow_too_small');
  for (const x of hollows) if (x.s.barrelMm < 1700 * V.minBarrelPerBodyH * 2) issues.push('barrel_short');
  if (last.d === 'closeout' && last.at < V.earliestCloseoutMs && w.design.personality !== 'short_closer') issues.push('early_closeout');
  // the same feature four times in a row-ish: monotony (3 sections of identical look back to back counting open walls)
  let run = 1;
  for (let i = 1; i < secs.length; i++) { run = secs[i].d === secs[i - 1].d ? run + 1 : 1; if (run >= 3) { issues.push('monotone'); break; } }
  // Intensity arc (pacing thread): a wave should build from its opening. Flag one that never rises above its opening
  // section (flat_arc) or whose single most intense section, closings aside, is the first (peak_first). Lessons and
  // barrel_first (an intended immediate barrel) are exempt.
  const body = secs.filter(x => !['closeout', 'close_soft'].includes(x.d)).map(x => intensity(w.heightMm, x.s.type, x.s.peelMmps))
  const lesson = (w.design.personality || '').startsWith('lesson');
  if (body.length > 1 && !lesson && w.design.personality !== 'barrel_first') {
    const rest = Math.max(...body.slice(1));
    if (rest <= body[0] + 40) arc.push('flat_arc');
    if (body[0] > rest) arc.push('peak_first');
  }
  const firstFeature = secs.find(x => FEATURES.includes(x.d));
  return { ride, n: secs.length, seq: secs.map(x => x.d), hollows: hollows.length, aerials: secs.filter(x => x.d === 'aerial').length,
    features: secs.filter(x => FEATURES.includes(x.d)).length, firstFeatureMs: firstFeature ? firstFeature.at : null,
    firstHollowMs: hollows.length ? hollows[0].at : null, end: last.d, issues, arc, secs };
}

function pct(a, p) { const s = a.slice().sort((x, y) => x - y); return s[Math.min(s.length - 1, Math.floor(p * s.length))]; }

function run() {
  const rows = [], issueCount = {}, arcCount = {}, seqs = new Map();
  const tiers = ['ordinary', 'set', 'exceptional'];
  const conds = keysOf(D.conditions);
  let total = 0;
  for (const cond of conds) for (const tier of tiers) {
    const rides = [], feat = [], hol = [];
    let bad = 0;
    for (let i = 1; i <= N; i++) {
      const seed = base + i;
      const h = SIZES[i % SIZES.length];
      const w = compose(D, { seed, heightMm: h, tier, condition: cond });
      const m = metrics(w);
      total++;
      rides.push(m.ride); feat.push(m.features); hol.push(m.hollows);
      if (m.issues.length) bad++;
      for (const k of m.issues) issueCount[k] = (issueCount[k] || 0) + 1;
      for (const k of m.arc) arcCount[k] = (arcCount[k] || 0) + 1;
      const key = m.seq.join(' ');
      seqs.set(key, (seqs.get(key) || 0) + 1);
    }
    rows.push({ cond, tier, p10: pct(rides, 0.1), p50: pct(rides, 0.5), p90: pct(rides, 0.9), features: (feat.reduce((a, b) => a + b, 0) / N).toFixed(1),
      barrelPct: Math.round(100 * hol.filter(x => x > 0).length / N), flagged: bad });
  }
  console.log(`wave design ${D.version}: ${total} waves (${N} ${base ? 'held-out' : 'development'} seeds x ${conds.length} conditions x 3 tiers, sizes ${SIZES.map(s => (s / 304.8).toFixed(1)).join('/')} ft)`);
  console.log('condition         tier         ride s p10/p50/p90   features  barrel%  flagged');
  for (const r of rows) console.log(`${r.cond.padEnd(17)} ${r.tier.padEnd(12)} ${(r.p10 / 1000).toFixed(1).padStart(5)} ${(r.p50 / 1000).toFixed(1).padStart(5)} ${(r.p90 / 1000).toFixed(1).padStart(5)}       ${r.features.padStart(4)}    ${String(r.barrelPct).padStart(4)}   ${r.flagged}`);
  console.log('issues:', Object.keys(issueCount).length ? JSON.stringify(issueCount) : 'none');
  console.log('intensity arc (advisory, pacing):', Object.keys(arcCount).length ? JSON.stringify(arcCount) : 'none');
  const top = [...seqs.entries()].sort((a, b) => b[1] - a[1]);
  console.log(`distinct section sequences: ${seqs.size} of ${total}; most common: ${top.slice(0, 3).map(([k, v]) => `${v}x [${k}]`).join('; ')}`);

  // Session pacing: how long until the first exceptional wave, and the longest gap, over 300 sessions of 40 waves.
  const firsts = [], gaps = [], condChanges = [];
  for (let s = 1; s <= 300; s++) {
    const st = makeDirector(D, base + s);
    let last = 0, maxGap = 0, first = null, changes = 0, prevC = st.condition;
    for (let i = 1; i <= 40; i++) {
      const isSet = i % 5 === 0;           // the catch stream's sets come about one in four or five
      const p = directorPlan(D, st, isSet, i % 7 === 0);
      if (p.condition !== prevC) { changes++; prevC = p.condition; }
      if (p.tier === 'exceptional') { if (first === null) first = i; maxGap = Math.max(maxGap, i - last); last = i; }
    }
    firsts.push(first); gaps.push(maxGap); condChanges.push(changes);
  }
  console.log(`director: first exceptional wave p50 ${pct(firsts, 0.5)} max ${Math.max(...firsts)}; longest gap p50 ${pct(gaps, 0.5)} max ${Math.max(...gaps)}; condition changes per 40 waves p50 ${pct(condChanges, 0.5)}`);

  // Curated waves and their expectations.
  const cur = {};
  let curFail = 0;
  for (const id of keysOf(D.curated)) {
    const c = D.curated[id], w = curated(D, id), m = metrics(w), e = c.expect || {}, fails = checkExpect(m, e, w);
    cur[id] = { seed: c.seed, heightMm: w.heightMm, ride: m.ride, seq: m.seq, fails };
    if (fails.length) curFail++;
    console.log(`curated ${id.padEnd(18)} seed ${String(c.seed).padStart(5)} ${(w.heightMm / 304.8).toFixed(1)} ft ${(m.ride / 1000).toFixed(1)} s [${m.seq.join(' ')}] ${fails.length ? 'FAIL ' + fails.join(',') : 'ok'}`);
  }
  return { rows, issueCount, distinct: seqs.size, total, curated: cur, curFail };
}

export function checkExpect(m, e, w) {
  const f = [];
  if (e.rideMs && (m.ride < e.rideMs[0] || m.ride > e.rideMs[1])) f.push('rideMs');
  if (e.noHollow && m.hollows) f.push('noHollow');
  if (e.hollowCount && (m.hollows < e.hollowCount[0] || m.hollows > e.hollowCount[1])) f.push('hollowCount');
  if (e.end && m.end !== e.end) f.push('end');
  if (e.openFirstMs) { let o = 0; for (const x of m.secs) { if (x.d !== 'open_wall') break; o += x.ms; } if (o < e.openFirstMs) f.push('openFirstMs'); }
  if (e.featureCountMin && m.secs.filter(x => x.d === 'performance' || x.d === 'aerial').length < e.featureCountMin) f.push('featureCountMin');
  if (e.firstFeatureMs) { const x = m.secs.find(s => s.d === 'performance' || s.d === 'aerial'); if (!x || x.at < e.firstFeatureMs[0] || x.at > e.firstFeatureMs[1]) f.push('firstFeatureMs'); }
  if (e.featureAtPermille) {
    const ok = m.secs.some(x => x.d === 'performance' && (x.at + x.ms / 2) * 1000 / m.ride >= e.featureAtPermille[0] && (x.at + x.ms / 2) * 1000 / m.ride <= e.featureAtPermille[1]);
    if (!ok) f.push('featureAtPermille');
  }
  if (e.firstHollowMs && (m.firstHollowMs === null || m.firstHollowMs < e.firstHollowMs[0] || m.firstHollowMs > e.firstHollowMs[1])) f.push('firstHollowMs');
  if (e.aerialCountMin && m.aerials < e.aerialCountMin) f.push('aerialCountMin');
  if (m.issues.length) f.push(...m.issues.map(i => 'issue:' + i));
  return f;
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const out = run();
  if (arg('--json')) writeFileSync(arg('--json'), JSON.stringify(out, null, 1));
  if (out.curFail) process.exitCode = 1;
}
