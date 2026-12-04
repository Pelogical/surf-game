// xorshift32. Uses only 32-bit xor and shifts so it ports exactly to GDScript
// (mask with 0xFFFFFFFF after each left shift there).
//
// seed(n): state = (n XOR 0x9E3779B9) as uint32; if 0 use 0x6D2B79F5; discard 8 outputs.
// next():  x ^= x << 13; x ^= x >>> 17; x ^= x << 5; (all uint32) -> returns x.
// int(n):  next() % n            (modulo bias accepted; n < 2^16 in practice)
// range(lo, hi): lo + int(hi - lo + 1), inclusive.

export function prngSeed(seed) {
  let s = ((seed >>> 0) ^ 0x9E3779B9) >>> 0;
  if (s === 0) s = 0x6D2B79F5;
  const st = { s };
  for (let i = 0; i < 8; i++) prngNext(st);
  return st;
}

export function prngNext(st) {
  let x = st.s;
  x = (x ^ (x << 13)) >>> 0;
  x = (x ^ (x >>> 17)) >>> 0;
  x = (x ^ (x << 5)) >>> 0;
  st.s = x;
  return x;
}

export function prngInt(st, n) { return prngNext(st) % n; }
export function prngRange(st, lo, hi) { return lo + prngInt(st, hi - lo + 1); }
