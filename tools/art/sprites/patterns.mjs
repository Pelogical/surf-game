// Garment pattern rules for the code rig (RideView / SurfRide), WS05.
//
// Every pattern id used by data/collection.json (`pat`, `suitPat`, `topPat`) is a pure function of
// where a pixel sits on its garment part. Ported from rig2.mjs PAT (30 ids, kept identical apart
// from the tone clamp) plus 10 contest / legendary ids that had no rule anywhere yet.
//
//   pattern(id, kind, t, s, { phase, x, y }) -> null | { part: 'base' | 'acc' | 'acc2', tone: 0 | 1 | 2 }
//
//   kind   'hip' (waistband / seat), 'legF' (front leg), 'legB' (back leg), 'torso' (top / suit body),
//          'arm' (sleeves; uses the legB rules, so sleeves read like a second leg panel)
//   t      0..1 along the part (0 = top / waist / shoulder end, 1 = hem / ankle / wrist end)
//   s      -1..1 across the part (-1 = one silhouette edge, 0 = centre line, 1 = the other edge)
//   phase  0..1 loop position, only read by ANIMATED ids (Legendary). One loop = 2 s (12 frames at 6 fps,
//          the same rate as ride_cosmetics.json `cycle`).
//   x, y   integer screen pixel, only used for 2-px dithering (sunset, fog)
//
//   part   'base' = the garment's own ramp (shortsCol / suitCol / topCol), 'acc' = accCol, 'acc2' = acc2Col
//          (fall back to accCol when the item has no acc2Col). null = leave the pixel as the rig drew it.
//   tone   0 = lit, 1 = mid, 2 = shadow, on the 3-tone ramp. Static ids return a LIT-side tone: on pixels
//          the rig shades (its own tone > 0) add 1, clamped to 2, exactly as rig2 did. Animated ids
//          return absolute tones; do not shade them.
//
// The fixtures in art/cosmetics/pattern_fixtures.json are sampled from this file; a Swift port should
// reproduce them exactly (see art/cosmetics/PATTERNS.md for the one numeric trap: hsh).

// rig2's integer hash. NOTE the second multiply runs in double precision (no Math.imul), so a port must
// do: let p = Double(h ^ (h >>> 13)) * 1274126177.0; h = Int32(truncatingIfNeeded: Int64(p)).
export const hsh = (a, b) => {
  let h = (a * 374761393 + b * 668265263) | 0;
  h = (h ^ (h >>> 13)) * 1274126177 | 0;
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
};
const fr = v => ((v % 1) + 1) % 1;
const A = (tone) => ({ part: 'acc', tone });
const A2 = (tone) => ({ part: 'acc2', tone });
const B = (tone) => ({ part: 'base', tone });

const STAR = (a, q, k, ph, n) => {
  const u = Math.floor(a * n), v = Math.floor((q + 1) * n / 2);
  const h = hsh(u + (k === 'legB' ? 50 : k === 'hip' ? 90 : k === 'torso' ? 130 : 0), v);
  return h > .9 ? ((h * 7 + ph * 3) % 1) : -1;
};

// 4-tone rig2 rules. Tones here are rig2's 0..3; pattern() clamps to 0..2.
const PAT = {
  piping: (k, a, q) => k !== 'hip' && Math.abs(q) > .6 ? A(1) : (k === 'legF' && a > .42 && a < .6 && q > -.15 && q < .3 ? A2(1) : null),
  stripe: (k, a, q) => k === 'hip' && Math.abs(q) < .3 ? A(1) : null,
  hibiscus: (k, a, q) => {
    const u = a * (k === 'hip' ? 2.4 : 2.6) + (k === 'legB' ? .5 : 0), v = (q + 1) * (k === 'hip' ? .8 : 1.1), cu = Math.floor(u), cv = Math.floor(v),
      fu = u - cu - (.3 + .4 * hsh(cu, cv)), fv = v - cv - (.3 + .4 * hsh(cv, cu + 7)), d = Math.hypot(fu, fv * 1.3);
    if (hsh(cu, cv + 3) < .2) return null; if (d < .1) return A2(0);
    const an = Math.atan2(fv, fu), pet = .36 + .13 * Math.cos(an * 5); return d < pet ? A(d < pet * .6 ? 0 : 1) : null;
  },
  sunset: (k, a, q, x, y) => { const g = k === 'hip' ? (q + 1) * .18 : .36 + a * .64, dz = ((x + y) & 1) * .05; return g + dz < .4 ? B(1) : g + dz < .72 ? A(1) : A2(1); },
  circuit: (k, a, q, x, y, ph) => {
    const u = k === 'hip' ? q : a, on = Math.abs(q - .25) < .12 || (k !== 'hip' && Math.abs(((a * 5) % 1) - .5) < .1 && q > .25) || (k === 'hip' && Math.abs(q) < .15);
    if (!on) return B(3); const w = fr(u * 1.6 - ph); return A(w < .12 ? 0 : w < .3 ? 1 : w < .55 ? 2 : 3);
  },
  sidepanel: (k, a, q) => k !== 'hip' && q > .25 ? A(1) : null,
  hem: (k, a) => k !== 'hip' && a > .78 ? A(1) : (k !== 'hip' && a > .72 && a <= .78 ? A2(1) : null),
  twin: (k, a, q) => k !== 'hip' && (Math.abs(q - .45) < .09 || Math.abs(q - .7) < .09) ? A(1) : null,
  waist: (k, a) => k === 'hip' || k === 'torso' && a < .18 ? A(1) : null,
  patch: (k, a, q) => k === 'legB' && a > .35 && a < .55 && q > -.3 && q < .25 ? A(Math.abs(a - .45) < .04 ? 0 : 1) : null,
  chevron: (k, a, q) => k !== 'hip' && Math.abs(a - .8 + Math.abs(q) * .15) < .06 ? A(1) : null,
  check: (k, a, q) => (Math.floor(a * (k === 'hip' ? 3 : 5)) + Math.floor((q + 1) * 2)) % 2 ? A(1) : null,
  plaid: (k, a, q) => { const P = Math.abs(((a * 5) % 1) - .5) < .14, Q = Math.abs((((q + 1) * 2) % 1) - .5) < .14; return P && Q ? A2(1) : P || Q ? A(1) : null; },
  waves: (k, a, q) => { const w = fr(a * 4 + .18 * Math.sin((q + 1) * 5)); return w < .22 ? A(w < .08 ? 0 : 1) : null; },
  polka: (k, a, q) => { const u = a * 5, v = (q + 1) * 2, fu = u - Math.floor(u) - .5, fv = v - Math.floor(v) - .5; return Math.hypot(fu, fv * 1.3) < .26 ? A(1) : null; },
  pinstripe: (k, a, q) => Math.abs(fr(a * 6 + q * 1.5) - .5) < .08 ? A(1) : null,
  palms: (k, a, q) => {
    const u = a * 2.2, v = (q + 1) * 1.2, cu = Math.floor(u), cv = Math.floor(v), fu = u - cu - .5, fv = v - cv - .5, an = Math.atan2(fv, fu), r = Math.hypot(fu, fv);
    if (hsh(cu, cv + 11) < .25) return null; const leaf = Math.abs(fr(an * 6 / Math.PI) - .5) < .18 && r < .42 && r > .06; return leaf ? A(r < .25 ? 1 : 2) : null;
  },
  tiedye: (k, a, q) => { const r = Math.hypot(a - .5, q * .5) * 6 + .6 * hsh(Math.floor(a * 6), Math.floor((q + 1) * 3)), b = Math.floor(r) % 3; return b === 0 ? null : (b === 1 ? A(1) : A2(1)); },
  leopard: (k, a, q) => {
    const u = a * 5, v = (q + 1) * 2.2, cu = Math.floor(u), cv = Math.floor(v), fu = u - cu - .35 - .3 * hsh(cu, cv), fv = v - cv - .35 - .3 * hsh(cv, cu), d = Math.hypot(fu, fv * 1.2);
    return d < .12 ? A2(2) : d < .22 ? A(1) : null;
  },
  split: (k, a, q) => k === 'legF' || (k !== 'legB' && q > 0) ? A(1) : null,
  bands3: (k, a) => { const g = k === 'hip' ? .1 : k === 'torso' ? a * .5 : .2 + a * .8; return g < .45 ? null : g < .7 ? A(1) : A2(1); },
  bolt: (k, a, q) => k !== 'hip' && Math.abs(q - .35 * Math.sign(((a * 3) % 1) - .5) * (Math.abs(((a * 3) % 1) - .5) * 2)) < .16 ? A(Math.abs(q) < .06 ? 0 : 1) : null,
  teeth: (k, a, q) => k !== 'hip' && a > .62 && ((a - .62) * 7) < 1 - Math.abs(fr((q + 1) * 3) - .5) * 2 ? A(1) : null,
  flames: (k, a, q) => { if (k === 'hip') return null; const f = .55 + .18 * Math.sin((q + 1) * 7) + .08 * Math.sin((q + 1) * 17); return a > f ? { part: a > f + .18 ? 'acc2' : 'acc', tone: 1 } : null; },
  koi: (k, a, q) => { if (k !== 'legF' && k !== 'torso') return null; const d = Math.hypot((a - .45) * 1.4, (q - .1) * .8); return d < .22 ? A(d < .1 ? 0 : 1) : (d < .28 && q < .1 ? A2(1) : null); },
  lava: (k, a, q, x, y, ph) => { const w = fr(a * 3 + .25 * Math.sin((q + 1) * 4) - ph); return A(w < .15 ? 0 : w < .4 ? 1 : w < .7 ? 2 : 3); },
  aurora: (k, a, q, x, y, ph) => { const w = fr((q + 1) * .8 + .3 * Math.sin(a * 6 + ph * 6.28) - ph); return w < .5 ? A(Math.floor(w * 8) % 4) : B(3); },
  stars: (k, a, q, x, y, ph) => { const t = STAR(a, q, k, ph, 9); return t < 0 ? B(3) : A(t < .3 ? 0 : t < .6 ? 1 : 3); },
  holo: (k, a, q, x, y, ph) => { const w = fr(a * 2 + q * .7 - ph); return { part: w < .33 ? 'base' : w < .66 ? 'acc' : 'acc2', tone: w % .33 < .1 ? 0 : 1 }; },
  camo: (k, a, q) => { const n = hsh(Math.floor(a * 4 + (k === 'legB' ? 2 : 0)), Math.floor((q + 1) * 2)) + .3 * hsh(Math.floor(a * 9), Math.floor((q + 1) * 4)); return n > .95 ? A2(1) : n > .6 ? A(1) : null; },

  // ---- New in WS05 (contest prizes + Prism). Same vocabulary: flat accent, at most one shadow tone. ----
  // Malibu log shorts: a thin outer-seam pinline and a single hem pinline.
  pinline: (k, a, q) => k === 'hip' ? null : (q > .74 && q < .86) || (a > .84 && a < .9) ? A(1) : null,
  // Lower Trestles: rounded cobbles, grout lines in accent, a lit fleck on each stone.
  cobble: (k, a, q) => {
    const u = a * 5, v = (q + 1) * 2.4, cu = Math.floor(u), cv = Math.floor(v + (cu % 2) * .5);
    const fu = u - cu - .5, fv = (v + (cu % 2) * .5) - cv - .5, d = Math.max(Math.abs(fu) * 1.1, Math.abs(fv)) + .18 * Math.hypot(fu, fv);
    if (d > .5) return A(2); if (fu < -.22 && fv < -.12 && d > .34) return A(0); return null;
  },
  // Snapper superbank: long diagonal sandbars, each with a darker trailing edge.
  sandbar: (k, a, q) => { const w = fr(a * 2.2 - q * .6 + (k === 'legB' ? .3 : 0)); return w < .16 ? A(1) : w < .22 ? A(2) : null; },
  // Jeffreys Bay: one long peeling line sweeping down the suit from hip to opposite ankle.
  cape: (k, a, q) => { if (k === 'hip') return null; const c = k === 'torso' ? .7 - a * 1.2 : .85 - a * 1.6; const d = Math.abs(q - c); return d < .09 ? A(d < .03 ? 0 : 1) : null; },
  // Uluwatu: stepped cliff silhouette in accent rising from the hem, with a small temple notch.
  cliff: (k, a, q) => {
    if (k === 'hip') return null; const step = Math.floor((q + 1) * 3.5), top = .56 + .08 * ((step * 5) % 3);
    if (a > top) return A(a < top + .05 ? 0 : 1); if (step === 3 && a > top - .1 && Math.abs(fr((q + 1) * 3.5) - .5) < .14) return A(1); return null;
  },
  // Pipeline second reef: spaced horizontal reef ledges with a choppy edge.
  reef: (k, a, q) => { const w = fr(a * 3 + .08 * Math.sin((q + 1) * 9) + .04 * Math.sin((q + 1) * 23)); return w < .1 ? A(1) : w < .14 ? A(2) : null; },
  // Waimea lifeguard tower: two vertical bands and a solid hem band.
  bay: (k, a, q) => (k !== 'hip' && a > .78) || (k !== 'hip' && Math.abs(Math.abs(q) - .42) < .13) ? A(1) : null,
  // Jaws tow rope: a twisted rope diagonal, alternating lit / mid every few pixels.
  tow: (k, a, q) => { if (k === 'hip') return null; const d = Math.abs(q - (a * 1.4 - .6)); return d < .1 ? A(Math.floor(a * 14 + q * 3) % 2 ? 0 : 1) : null; },
  // Mavericks fog: a dithered fog bank on the upper torso and a low bank at the ankles.
  fog: (k, a, q, x, y) => {
    const m = [0, .5, .75, .25][(x & 1) + ((y & 1) << 1)];
    const g = k === 'torso' ? 1 - a / .4 : k === 'hip' ? 0 : (a - .74) / .26;
    return g > .66 ? A(1) : g > m * .66 && g > 0 ? A(1) : null;
  },
  // Legendary Prism: diagonal spectrum bands that slide along the garment (animated).
  prism: (k, a, q, x, y, ph) => { const w = fr(a * 1.5 - q * .9 - ph); return w < .25 ? A(0) : w < .5 ? A(1) : w < .75 ? A2(1) : B(1); },
};

export const ANIMATED = ['circuit', 'lava', 'aurora', 'stars', 'holo', 'prism'];
// Ids whose rig2 rule draws tone-based lighting itself (do not add the shade step).
const ABSOLUTE = new Set(['circuit', 'sunset', 'lava', 'aurora', 'stars', 'holo', 'prism']);
export const PATTERN_IDS = Object.keys(PAT);
export const isAbsolute = id => ABSOLUTE.has(id);

export function pattern(id, kind, t, s, { phase = 0, x = 0, y = 0 } = {}) {
  const f = PAT[id]; if (!f) return null;
  const k = kind === 'arm' ? 'legB' : kind;
  const d = f(k, t, s, x, y, phase);
  if (!d) return null;
  return { part: d.part === 'shorts' ? 'base' : d.part, tone: Math.min(2, d.tone) };
}
