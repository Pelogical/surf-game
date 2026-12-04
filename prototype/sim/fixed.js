// Integer helpers. Every simulation value is an integer; these are the only
// arithmetic primitives the sim uses besides + - * and comparisons.
// All intermediates stay below 2^50 so they are exact in JS doubles and in
// GDScript 64-bit ints.

export const Q10 = 1024;      // fractions: 1024 == 1.0
export const UNIT = 65536;    // lengths: 65536 units == 1 metre

// Division truncating toward zero (same as GDScript int / int).
export function idiv(a, b) { return Math.trunc(a / b); }

// Division rounding half away from zero.
export function rdiv(a, b) {
  const neg = (a < 0) !== (b < 0);
  const q = Math.trunc((2 * Math.abs(a) + Math.abs(b)) / (2 * Math.abs(b)));
  return neg ? -q : q;
}

export function clampi(v, lo, hi) { return v < lo ? lo : v > hi ? hi : v; }

export function absi(v) { return v < 0 ? -v : v; }

// Smoothstep on Q10: 0..1024 -> 0..1024, zero slope at both ends.
export function smoothQ(t) {
  t = clampi(t, 0, Q10);
  return idiv(t * t * (3 * Q10 - 2 * t), Q10 * Q10);
}

// Piecewise-linear keyframes [[x, y], ...] with ascending x. Holds the end values.
export function keysAt(keys, x) {
  const n = keys.length;
  if (x <= keys[0][0]) return keys[0][1];
  if (x >= keys[n - 1][0]) return keys[n - 1][1];
  for (let i = 1; i < n; i++) {
    if (x <= keys[i][0]) {
      const x0 = keys[i - 1][0], y0 = keys[i - 1][1];
      const x1 = keys[i][0], y1 = keys[i][1];
      return y0 + idiv((y1 - y0) * (x - x0), x1 - x0);
    }
  }
  return keys[n - 1][1];
}

export function mmToUnits(mm) { return idiv(mm * UNIT, 1000); }
export function unitsToMm(u) { return idiv(u * 1000, UNIT); }
