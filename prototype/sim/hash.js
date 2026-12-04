// FNV-1a 32-bit. Integers are hashed as: sign byte, then |v| as 8 little-endian bytes.
// Strings are hashed as their char codes (content is ASCII).

export function hashInit() { return 0x811C9DC5; }

function mixByte(h, b) { return Math.imul((h ^ (b & 255)) >>> 0, 16777619) >>> 0; }

export function hashInt(h, v) {
  h = mixByte(h, v < 0 ? 1 : 0);
  let a = v < 0 ? -v : v;
  for (let i = 0; i < 8; i++) { h = mixByte(h, a % 256); a = Math.floor(a / 256); }
  return h;
}

export function hashStr(h, s) {
  for (let i = 0; i < s.length; i++) h = mixByte(h, s.charCodeAt(i));
  return h;
}

export function hex8(h) { return (h >>> 0).toString(16).padStart(8, '0'); }

// Canonical JSON: object keys sorted, no whitespace.
export function canonical(v) {
  if (Array.isArray(v)) return '[' + v.map(canonical).join(',') + ']';
  if (v && typeof v === 'object') {
    return '{' + Object.keys(v).sort().map(k => JSON.stringify(k) + ':' + canonical(v[k])).join(',') + '}';
  }
  return JSON.stringify(v);
}
