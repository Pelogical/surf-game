// Wave design: composes a ride's WaveRecord from readable sections, a personality, a Newport condition and a tier
// (data/wave_design.json). Reference implementation for game/SurfCore WaveDesign.swift: integer-only, xorshift32, the
// same order of random draws, so the Swift port matches seed for seed (golden cases: tests/fixtures/wavedesign).
import { prngSeed, prngInt, prngRange } from '../../prototype/sim/prng.js';
import { hashInit, hashStr } from '../../prototype/sim/hash.js';
import { idiv, rdiv, keysAt } from '../../prototype/sim/fixed.js';

export const DESIGN_TYPES = ['open_wall', 'performance', 'aerial', 'hollow', 'crumble', 'fast', 'shoulder'];
export const FEATURES = ['performance', 'aerial', 'hollow', 'fast'];

const round100 = v => idiv(v + 50, 100) * 100;            // v >= 0
const clamp = (v, lo, hi) => v < lo ? lo : v > hi ? hi : v;
// Every weighted pick over a data object walks its keys sorted (Swift decodes JSON objects without order).
export const keysOf = o => Object.keys(o).filter(k => k[0] !== '_').sort();

// Weighted pick over `keys` in the given order (weights already integers; zero weights skipped). -1 when empty.
function pickKey(rng, keys, weights) {
  let total = 0;
  for (const k of keys) total += weights[k] | 0;
  if (total <= 0) return null;
  let r = prngInt(rng, total);
  for (const k of keys) { const w = weights[k] | 0; if (w <= 0) continue; if (r < w) return k; r -= w; }
  return null;
}

// Personality weights for a tier and condition, in the tier's key order.
export function personalityWeights(D, tier, condition, heightMm) {
  const T = D.tiers[tier], C = D.conditions[condition];
  const out = {};
  for (const id of keysOf(T.personalities)) {
    const P = D.personalities[id];
    if (!P || !P.tiers.includes(tier)) continue;
    if (P.minHeightMm && heightMm < P.minHeightMm) continue;
    const scale = (C.personalityPermille && C.personalityPermille[id]) || 1000;
    out[id] = idiv(T.personalities[id] * scale, 100);
  }
  return out;
}

function hollowMin(D, C) { return C.hollowMinMm || D.hollowMinMm; }

// Chain step: next section after `prev`, hollow weight scaled by the condition, hollows past the cap removed.
function chainNext(D, rng, prev, T, C, heightMm, hollows, maxHollow) {
  const row = D.chain[prev] || D.chain.open_wall;
  const w = {};
  for (const k of DESIGN_TYPES) {
    let v = (row[k] | 0) * 100;
    if (k === 'hollow') {
      v = idiv(idiv(v * C.hollowPermille, 1000) * (T.hollowPermille || 1000), 1000);
      if (heightMm < hollowMin(D, C) || hollows >= maxHollow) v = 0;
    }
    w[k] = v;
  }
  return pickKey(rng, DESIGN_TYPES, w) || 'open_wall';
}

function closingPick(D, rng, T, C) {
  const soft = C.closeSoftPermille || T.closeSoftPermille;
  if (soft) return prngInt(rng, 1000) < soft ? 'close_soft' : 'closeout';
  return pickKey(rng, keysOf(D.closings), D.closings);
}

/// Section types for a personality (before repairs).
function layout(D, rng, pid, T, C, heightMm, closing) {
  const P = D.personalities[pid];
  const types = [];
  let hollows = 0;
  for (const slot of P.slots) {
    if (typeof slot === 'string') {
      if (slot === '@close') types.push(closing || closingPick(D, rng, T, C));
      else types.push(slot);
    } else if (slot.chain) {
      const n = prngRange(rng, slot.chain[0], slot.chain[1]);
      for (let i = 0; i < n; i++) {
        const t = chainNext(D, rng, types.length ? types[types.length - 1] : 'open_wall', T, C, heightMm, hollows, T.maxHollow);
        if (t === 'hollow') hollows++;
        types.push(t);
      }
    } else {
      if (slot.opt !== undefined && prngInt(rng, 1000) >= slot.opt) continue;
      types.push(pickKey(rng, keysOf(slot.pick), slot.pick) || 'open_wall');
    }
  }
  return types;
}

/// Believability and playability repairs, in a fixed order (the Swift port does the same).
function repair(D, types, T, C, heightMm) {
  const out = types.slice();
  const last = out.length - 1;
  let hollows = 0;
  for (let i = 0; i < out.length; i++) {
    if (i === last) break;                                       // the closing stays
    let t = out[i];
    if (t === 'hollow' && (heightMm < hollowMin(D, C) || hollows >= T.maxHollow)) t = D.replace.hollow;
    if (i === 0 && !(T.firstAllowed || D.firstAllowed).includes(t)) t = 'open_wall';   // tier may narrow it
    if (i > 0) {
      const p = out[i - 1];
      for (const [a, b] of D.forbid) if (p === a && t === b) t = D.replace[b];
      if (t === p && t !== 'open_wall') t = 'open_wall';         // no identical feature twice in a row
    }
    if (i >= 2 && t === 'open_wall' && out[i - 1] === 'open_wall' && out[i - 2] === 'open_wall') t = 'performance';  // no three flat walls
    if (t === 'hollow') hollows++;
    out[i] = t;
  }
  return out;
}

function pacePoints(D, rng, design, prevPeel, peel) {
  const blend = D.blendQ10;
  const start = clamp(idiv(prevPeel * 1024 + idiv(peel, 2), peel), 640, 1600);
  let keys;
  if (design.pace === 'barrel') {
    // WaveGen's pulsing barrel pace.
    const k = prngRange(rng, 2, 3);
    keys = [[280, 1024]];
    let u = 280;
    for (let j = 0; j < k; j++) {
      const q = j % 2 === 0 ? prngRange(rng, 1075, 1140) : prngRange(rng, 930, 985);
      u += prngRange(rng, 90, 130); keys.push([u, q]); u += prngRange(rng, 90, 130); keys.push([u, q]);
    }
    keys.push([1024, 1024]);
  } else keys = D.pace[design.pace].filter(p => p[0] > 0);
  const out = [[0, start]];
  for (const [p, q] of keys) out.push([p < blend ? blend : p, q]);
  // positions must ascend strictly
  const clean = [out[0]];
  for (let i = 1; i < out.length; i++) if (out[i][0] > clean[clean.length - 1][0]) clean.push(out[i]);
  return clean;
}

/// The ridden wave's face height. Director waves: the catch height scaled by condition and tier, never below the tier's
/// minHeightMm (owner 2026-12-10, larger waves: a promoted ordinary catch still rides big). A fixed personality (curated
/// waves) keeps its own height. heightBand [lo, hi] (a Career stop's waveMm): the catch range maps linearly onto the
/// band, so ordinary catches ride low in it and sets high; condition and tier multipliers don't apply.
export function waveHeight(D, h0, T, C, band, fixed) {
  const H = sizeRange(D);
  if (band) {
    const lo = clamp(band[0], H[0], H[1]), hi = clamp(Math.max(band[0], band[1]), lo, H[1]);
    const t = clamp(h0, H[0], H[1]) - H[0];
    return clamp(round100(lo + idiv(t * (hi - lo), Math.max(1, H[1] - H[0]))), lo, hi);
  }
  const h = clamp(round100(idiv(idiv(h0 * C.sizePermille, 1000) * T.heightPermille, 1000)), H[0], H[1]);
  const f = T.minHeightMm || 0;
  if (fixed || f <= H[0]) return h;
  // The break's range squeezed onto [minHeightMm, top]: small catches ride at the floor, bigger ones keep their order.
  return clamp(round100(f + idiv((h - H[0]) * (H[1] - f), Math.max(1, H[1] - H[0]))), f, H[1]);
}

/// compose(D, opts) -> { wave, info }. opts: seed, heightMm, tier, condition, personality?, closing?, peelPermille?,
/// closeout? (the catch record shuts down: a short closer), heightBand? ([lo, hi] mm, a Career stop's waveMm).
export function compose(D, opts) {
  const tier = opts.tier || 'ordinary', condition = opts.condition || 'clean_overhead';
  const T = D.tiers[tier], C = D.conditions[condition];
  if (!T) throw new Error('unknown tier ' + tier);
  if (!C) throw new Error('unknown condition ' + condition);
  const rng = prngSeed(((opts.seed | 0) ^ hashStr(hashInit(), 'wd:' + condition + ':' + tier)) >>> 0);
  const H = sizeRange(D);
  const h0 = opts.heightMm || H[0];
  const heightMm = waveHeight(D, h0, T, C, opts.heightBand, !!opts.personality);

  let pid = opts.personality;
  if (!pid) {
    const w = personalityWeights(D, tier, condition, heightMm);
    pid = opts.closeout ? 'short_closer' : (pickKey(rng, keysOf(w), w) || 'mixed');
  }
  const types = repair(D, layout(D, rng, pid, T, C, heightMm, opts.closing), T, C, heightMm);

  // Durations, then fit the tier's ride window (short_closer is short on purpose).
  const lenScale = idiv(C.lengthPermille * T.lengthPermille, 1000);
  const ms = types.map(t => { const S = D.sections[t]; return idiv(prngRange(rng, S.ms[0], S.ms[1]) * lenScale, 1000); });
  if (pid !== 'short_closer') {
    let total = 0; for (const m of ms) total += m;
    const lo = T.rideMs[0], hi = T.rideMs[1];
    const want = total < lo ? lo : total > hi ? hi : total;
    if (want !== total) for (let i = 0; i < ms.length; i++) ms[i] = Math.max(D.minSectionMs, idiv(ms[i] * want, total));
  }

  const base = idiv(idiv(keysAt(D.peelByWaveMm, heightMm) * C.peelPermille, 1000) * (opts.peelPermille || 1000), 1000);
  const sections = [];
  let cursor = 0, prevPeel = 0;
  for (let i = 0; i < types.length; i++) {
    const t = types[i], S = D.sections[t];
    const peel = round100(idiv(base * prngRange(rng, S.peel[0], S.peel[1]), 1000));
    const len = Math.max(4000, round100(idiv(peel * ms[i], 1000)));
    const pace = pacePoints(D, rng, S, i === 0 ? peel : prevPeel, peel);
    let barrel = 0;
    if (S.barrelH) barrel = Math.max(D.barrelMinMm, round100(idiv(idiv(heightMm * prngRange(rng, S.barrelH[0], S.barrelH[1]), 1000) * C.barrelPermille, 1000)));
    const sw = S.barrelH ? prngRange(rng, 26, 34) : prngRange(rng, 55, 72);
    sections.push({ type: S.sim, design: t, startMm: cursor, lengthMm: len, peelMmps: peel, pace, barrelMm: barrel,
      sweetMm: cursor + idiv(len * sw + 5000, 10000) * 100, liftQ10: S.liftQ10, powerQ10: S.powerQ10 });
    cursor += len; prevPeel = peel;
  }
  const wave = { breakId: 'newport', heightMm, lengthMm: cursor, startSurferMm: D.startSurferMm, startFoamMm: 0, sections,
    seed: opts.seed | 0, design: { version: D.version, personality: pid, tier, condition } };
  return wave;
}

/// Planned ride time (ms) of a section: its length over its mean paced peel (the white water's time to cross it).
export function sectionMs(sec) {
  let acc = 0;
  const p = sec.pace;
  for (let i = 1; i < p.length; i++) acc += (p[i][0] - p[i - 1][0]) * (p[i][1] + p[i - 1][1]);
  const meanQ10 = Math.max(1, rdiv(acc, 2048));
  return rdiv(sec.lengthMm * 1000 * 1024, sec.peelMmps * meanQ10);
}

/// Session director: which tier and condition the next Free Surf wave gets. Mutable state, deterministic from seed.
/// hold: keep firstCondition for the whole session (a Career stop's waveCondition).
export function makeDirector(D, seed, firstCondition, hold = false) {
  const G = D.director;
  const st = { rng: prngSeed((seed ^ hashStr(hashInit(), 'wd:director')) >>> 0), waves: 0, since: 0, exceptional: 0,
    condition: firstCondition || G.firstCondition, left: 0, hold: !!hold && !!D.conditions[firstCondition] };
  st.left = prngRange(st.rng, G.conditionWaves[0], G.conditionWaves[1]);
  return st;
}

function freeConditions(D) { const w = {}; for (const k of keysOf(D.conditions)) if (D.conditions[k].free) w[k] = D.conditions[k].free; return w; }

/// plan(st, isSet, streakSet) -> { tier, condition }
export function directorPlan(D, st, isSet, streakSet) {
  const G = D.director;
  if (st.left <= 0 && !st.hold) {
    const w = freeConditions(D);
    w[st.condition] = 0;                                         // Newport changes: never the same condition again
    st.condition = pickKey(st.rng, keysOf(w), w) || G.firstCondition;
    st.left = prngRange(st.rng, G.conditionWaves[0], G.conditionWaves[1]);
  }
  st.left--;
  st.waves++;
  let tier = isSet || streakSet ? 'set' : 'ordinary';
  const roll = prngInt(st.rng, 1000);
  const chance = streakSet ? G.streakExceptionalPermille : G.exceptionalPermille;
  const due = st.since + 1 >= G.pityWaves || (st.exceptional === 0 && st.waves >= G.firstExceptionalBy);
  if (due || (tier === 'set' && roll < chance)) tier = 'exceptional';
  if (tier === 'exceptional') { st.since = 0; st.exceptional++; } else st.since++;
  return { tier, condition: st.condition };
}

/// A curated wave by id.
export function curated(D, id) {
  const c = D.curated[id];
  if (!c) throw new Error('unknown curated wave ' + id);
  return compose(D, { seed: c.seed, heightMm: c.heightMm, tier: c.tier, condition: c.condition, personality: c.personality, closing: c.closing });
}

/// Wave size range: data/breaks.json newport generator.heightMm (the catch generator's range), attached by withBreaks.
export function sizeRange(D) {
  if (!D.heightMm) throw new Error('wave design: call withBreaks(D, breaks) to attach the breaks.json size range');
  return D.heightMm;
}
export function withBreaks(D, breaks, breakId = 'newport') {
  const b = breaks.breaks.find((x) => x.id === breakId);
  return { ...D, heightMm: b.generator.heightMm };
}
