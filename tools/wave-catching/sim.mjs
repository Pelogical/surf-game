// Reference model for wave selection, paddling and takeoff (data/wave_catching.json).
// The Swift build is the production implementation; this file pins the tuning and is what the tests run.
// Normalized units: paddle speed is a fraction of the wave's speed; the face position f runs from 1 (the trough
// reaching the surfer) to 0 (the crest passing under them).
export const P = v => v / 1000;

export function rngFrom(seed) { let s = seed >>> 0 || 1; return () => (s = (s * 16807) % 2147483647) / 2147483647; }
const R2 = (rng, [a, b]) => a + (b - a) * rng();

export function stokeK(cfg, rank) {
  const s = cfg.stoke;
  return { stroke: 1 + P(s.strokePermillePerRank) * rank, vmax: 1 + P(s.vmaxPermillePerRank) * rank, assist: 1 + P(s.assistPermillePerRank) * rank,
    late: 1 + P(s.latePermillePerRank) * rank, recover: 1 + P(s.recoverPermillePerRank) * rank };
}

// One wave record. Every later stage (swell drawing, catch, takeoff, ride geometry, scoring potential) reads this.
export function genWave(cfg, kind, swellFt, rng, set = false) {
  const g = cfg.generator[kind], b = cfg.generator.setBoostPermille;
  const ft = Math.round(swellFt * P(R2(rng, g.sizePermille)) * (set ? P(g.setSizePermille) * (1 + 0.12 * rng()) : 1) * 2) / 2;
  const w = { kind, set, ft, steep: P(R2(rng, g.steepPermille)) * (set ? P(b.steep) : 1), reach: P(R2(rng, g.reachPermille)) * (set ? P(b.reach) : 1),
    taper: P(R2(rng, g.taperPermille)), peel: P(R2(rng, g.peelPermille)), rideMs: Math.round(R2(rng, g.rideMs) * (set ? P(b.ride) : 1)),
    closeout: rng() < P(g.closeoutPermille) };
  if (w.closeout) { w.taper = Math.min(w.taper, 0.35); w.rideMs = Math.min(w.rideMs, 6000); }
  // power: how hard the face pulls a paddling surfer in (bigger and steeper pulls harder)
  w.power = w.steep * Math.pow(w.ft / swellFt, 0.35);
  w.hollow = w.steep * w.reach;
  return w;
}

// Input timeline for a steady tapper: taps start once the surfer has turned to shore.
export function steadyTimeline(cfg, { tapHz = 0, popDelayMs = 250, maxTaps = 40 } = {}) {
  const taps = []; if (tapHz) for (let i = 0; i < maxTaps; i++) taps.push(Math.round(cfg.paddle.turnToShoreMs + i * 1000 / tapHz));
  return { taps, holdMs: null, popDelayMs };
}

// Pure function of (wave record, input timeline, stoke rank). Deterministic: fixed tick, no randomness, so the Swift
// port can be locked with golden fixtures. timeline: { arriveMs (when the face reaches the surfer, counted from the
// commit), taps: [ms...] (paddle taps; taps once caught are ignored), holdMs (absolute ms the pop-up hold starts) or
// popDelayMs (hold starts this long after the catch, for bots) }.
// Result: popped | missed | falls | early, with taps used, catchMs, popMs, rideMs (commit -> standing), late (0..1).
export function attempt(cfg, w, tl, stoke = 0) {
  const K = stokeK(cfg, stoke), dt = 1000 / cfg.tickHz, pd = cfg.paddle, ct = cfg.catch;
  const vmax = P(pd.vmaxPermille) * K.vmax, gain = P(pd.strokeGainPermille) * K.stroke, drag = P(pd.dragPermillePerSec);
  const pickup = P(ct.pickupPermille) * Math.pow(Math.max(0.5, w.power), -P(ct.pickupPowerExpPermille)), lateMs = ct.lateMs * K.late / Math.max(0.8, w.hollow);
  const taps = tl.taps || []; let ti = 0, used = 0, v = 0, f = 1, caught = -1, t = 0;
  for (let i = 1; i <= cfg.tickHz * 20; i++) {
    t = Math.round(i * dt);
    if (caught < 0) {
      while (ti < taps.length && taps[ti] <= t) { if (taps[ti] >= pd.turnToShoreMs) { v += gain * Math.max(0.1, 1 - v / vmax); used++; } ti++; }
      v -= drag * v * dt / 1000;
      if (t >= tl.arriveMs) {
        // the face only picks the board up once it is moving fast enough (weaker waves need more paddle speed);
        // then its slope accelerates the board, more the higher up the face
        if (v >= pickup) v += P(ct.assistPermille) * K.assist * w.power * (1 - f) * dt / 1000;
        if (v >= P(ct.catchAtPermille) && f > 0.05) caught = t;
        else { f -= (1 - Math.min(0.98, v)) * dt / ct.faceMs; if (f <= 0) return { result: 'missed', taps: used, ms: t }; }
        if (caught < 0 && tl.holdMs != null && tl.holdMs <= t - ct.earlyHoldGraceMs * K.late)
          return { result: 'early', taps: used, ms: t };      // stood up before the wave had the board: it rolls through
      }
    } else {
      const since = t - caught;
      const holdAt = tl.holdMs != null ? Math.max(tl.holdMs, caught) : caught + (tl.popDelayMs ?? 250);
      const popAt = tl.holdMs != null && tl.holdMs <= caught ? caught : holdAt + ct.holdToPopMs;
      if (t >= popAt) return { result: 'popped', taps: used, catchMs: caught, popMs: t, ms: t + ct.popAnimMs, late: Math.min(1, since / lateMs) };
      if (since > lateMs) return w.hollow * 1000 >= ct.hollowFallsAtPermille ? { result: 'falls', taps: used, ms: t }
        : { result: 'popped', taps: used, catchMs: caught, popMs: t, ms: t + ct.popAnimMs, late: 1 };   // late drop on a soft wave
    }
  }
  return { result: 'missed', taps: used, ms: t };
}

// Monte Carlo summary used by the tests and for tuning
export function rate(cfg, { kind = 'point', swellFt = 6, n = 400, seed = 3, filter = null, ...opts }) {
  const rng = rngFrom(seed); let ok = 0, falls = 0, cnt = 0, taps = 0, ms = 0;
  for (let i = 0; i < n * 4 && cnt < n; i++) {
    const w = genWave(cfg, kind, swellFt, rng, rng() < 0.2); if (filter && !filter(w)) continue; cnt++;
    const tl = steadyTimeline(cfg, opts); tl.arriveMs = opts.commitMs;
    if (opts.holdEarlyMs != null) tl.holdMs = null;
    const r = attempt(cfg, w, tl, opts.stoke || 0); if (r.result === 'popped') { ok++; taps += r.taps; ms += r.ms; } if (r.result === 'falls') falls++;
  }
  return { n: cnt, catch: ok / cnt, falls: falls / cnt, taps: taps / Math.max(1, ok), ms: ms / Math.max(1, ok) };
}
