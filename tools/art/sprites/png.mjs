// Minimal PNG writer/reader using only Node's zlib. 8-bit indexed (colour type 3) and RGB (colour type 2).
import zlib from 'node:zlib';

const SIG = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);

let crcTable = null;
function crc32Table(buf) {
  if (!crcTable) {
    crcTable = new Uint32Array(256);
    for (let n = 0; n < 256; n++) {
      let c = n;
      for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
      crcTable[n] = c >>> 0;
    }
  }
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) c = crcTable[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}
export const crc32 = typeof zlib.crc32 === 'function' ? (b) => zlib.crc32(b) >>> 0 : crc32Table;
export { crc32Table };

function chunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length);
  const td = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(td));
  return Buffer.concat([len, td, crc]);
}

function ihdr(w, h, colourType) {
  const d = Buffer.alloc(13);
  d.writeUInt32BE(w, 0);
  d.writeUInt32BE(h, 4);
  d[8] = 8; d[9] = colourType; d[10] = 0; d[11] = 0; d[12] = 0;
  return chunk('IHDR', d);
}

function idat(rows, w, h, bpp) {
  const raw = Buffer.alloc((w * bpp + 1) * h);
  for (let y = 0; y < h; y++) {
    raw[y * (w * bpp + 1)] = 0; // filter: none
    rows.copy(raw, y * (w * bpp + 1) + 1, y * w * bpp, (y + 1) * w * bpp);
  }
  return chunk('IDAT', zlib.deflateSync(raw, { level: 9 }));
}

const hexRGB = (hex) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));

// pixels: Uint8Array of palette indices (w*h). palette: array of '#RRGGBB' or '#RRGGBBAA'. Index 0 is transparent.
export function encodeIndexed(w, h, pixels, palette) {
  if (pixels.length !== w * h) throw new Error(`encodeIndexed: ${pixels.length} pixels for ${w}x${h}`);
  if (palette.length > 256) throw new Error('encodeIndexed: palette over 256');
  const plte = Buffer.alloc(palette.length * 3);
  palette.forEach((c, i) => hexRGB(c).forEach((v, j) => (plte[i * 3 + j] = v)));
  const trns = Buffer.alloc(palette.length, 255);
  trns[0] = 0;
  return Buffer.concat([SIG, ihdr(w, h, 3), chunk('PLTE', plte), chunk('tRNS', trns),
    idat(Buffer.from(pixels.buffer, pixels.byteOffset, pixels.length), w, h, 1), chunk('IEND', Buffer.alloc(0))]);
}

// rgb: Uint8Array of w*h*3 bytes.
export function encodeRGB(w, h, rgb) {
  if (rgb.length !== w * h * 3) throw new Error(`encodeRGB: ${rgb.length} bytes for ${w}x${h}`);
  return Buffer.concat([SIG, ihdr(w, h, 2), idat(Buffer.from(rgb.buffer, rgb.byteOffset, rgb.length), w, h, 3), chunk('IEND', Buffer.alloc(0))]);
}

// Reader for the files this module writes (filter 0 only). Returns { w, h, bitDepth, colourType, palette, trns, data }.
export function decode(buf) {
  if (!buf.subarray(0, 8).equals(SIG)) throw new Error('decode: not a PNG');
  let o = 8; const out = { idat: [] };
  while (o < buf.length) {
    const len = buf.readUInt32BE(o), type = buf.toString('ascii', o + 4, o + 8), data = buf.subarray(o + 8, o + 8 + len);
    const crc = buf.readUInt32BE(o + 8 + len);
    if (crc !== crc32(buf.subarray(o + 4, o + 8 + len))) throw new Error(`decode: bad CRC in ${type}`);
    if (type === 'IHDR') { out.w = data.readUInt32BE(0); out.h = data.readUInt32BE(4); out.bitDepth = data[8]; out.colourType = data[9]; }
    else if (type === 'PLTE') out.palette = data;
    else if (type === 'tRNS') out.trns = data;
    else if (type === 'IDAT') out.idat.push(data);
    o += 12 + len;
    if (type === 'IEND') break;
  }
  const bpp = out.colourType === 2 ? 3 : 1, raw = zlib.inflateSync(Buffer.concat(out.idat)), stride = out.w * bpp;
  out.data = new Uint8Array(out.w * out.h * bpp);
  for (let y = 0; y < out.h; y++) {
    if (raw[y * (stride + 1)] !== 0) throw new Error(`decode: unsupported filter on row ${y}`);
    out.data.set(raw.subarray(y * (stride + 1) + 1, (y + 1) * (stride + 1)), y * stride);
  }
  delete out.idat;
  return out;
}
