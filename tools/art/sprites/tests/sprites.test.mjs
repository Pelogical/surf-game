import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import G from '../rig.mjs';
import { encodeIndexed, encodeRGB, decode, crc32, crc32Table } from '../png.mjs';
import { paletteIndex, PART_ORDER, N_INDICES, defaultPalette, OUT, VARIANTS } from '../build.mjs';
import { DRAWINGS } from '../poses.mjs';

test('palette index formula: 1 + partIndex * 3 + tone, 34 indices', () => {
  assert.equal(paletteIndex('skin', 0), 1);
  assert.equal(paletteIndex('skin', 2), 3);
  assert.equal(paletteIndex('hair', 0), 4);
  assert.equal(paletteIndex('ink', 2), 33);
  assert.equal(N_INDICES, 34);
  assert.equal(PART_ORDER.length, 11);
  assert.throws(() => paletteIndex('fx', 0));
  assert.throws(() => paletteIndex('shadow', 0));
  const pal = defaultPalette();
  assert.equal(pal.length, 34);
  assert.equal(pal[0], '#00000000');
  assert.equal(pal[1], '#FFE9A3');
  assert.equal(pal[paletteIndex('ink', 0)], '#1A1F3A');
});

test('PNG writer: indexed file re-reads with the right IHDR, palette, tRNS and pixels', () => {
  const w = 5, h = 3, px = new Uint8Array(w * h).map((_, i) => i % 4);
  const buf = encodeIndexed(w, h, px, ['#00000000', '#FF0000', '#00FF00', '#0000FF']);
  assert.deepEqual([...buf.subarray(0, 8)], [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  assert.equal(buf.toString('ascii', 12, 16), 'IHDR');
  const d = decode(buf);
  assert.deepEqual([d.w, d.h, d.bitDepth, d.colourType], [5, 3, 8, 3]);
  assert.deepEqual([...d.palette.subarray(3, 6)], [255, 0, 0]);
  assert.deepEqual([...d.trns], [0, 255, 255, 255]);
  assert.deepEqual([...d.data], [...px]);
  const rgb = decode(encodeRGB(2, 1, new Uint8Array([1, 2, 3, 4, 5, 6])));
  assert.deepEqual([rgb.w, rgb.h, rgb.colourType], [2, 1, 2]);
  assert.deepEqual([...rgb.data], [1, 2, 3, 4, 5, 6]);
});

test('CRC-32 fallback matches the standard check value', () => {
  assert.equal(crc32Table(Buffer.from('123456789')), 0xcbf43926);
  assert.equal(crc32(Buffer.from('123456789')), 0xcbf43926);
});

test('manifest has exactly the keys the brief lists', () => {
  const m = JSON.parse(fs.readFileSync(path.join(OUT, 'manifest.json'), 'utf8'));
  assert.deepEqual(Object.keys(m), ['tool', 'cell', 'pivot', 'pixelsPerBodyHeight', 'authoredOn', 'sides', 'columns',
    'partOrder', 'defaultPalette', 'variants', 'moves', 'provisional', 'mirrorRule']);
  assert.equal(m.tool, 'sprite-tool v2');
  assert.deepEqual(m.cell, [175, 160]);
  assert.deepEqual(m.pivot, [88, 112]);
  assert.deepEqual(m.columns, ['trim', 'C', 'snap_whip', 'snap_pause']);
  assert.deepEqual(m.provisional, { BS: ['C', 'snap_whip'] });
  assert.equal(m.variants.length, 12);
  assert.equal(m.defaultPalette.length, 34);
  for (const v of m.variants) assert.deepEqual(Object.keys(v), ['id', 'file', 'hair', 'lower']);
  assert.deepEqual(m.variants.map((v) => v.id), VARIANTS.map((v) => v.id));
});

test('skeleton check is able to fail: a pose with the hips too high pulls the ankles off the deck', () => {
  const bad = { ...DRAWINGS.trim.FS, P: [0, 0, 0.62] };
  const J = G.skeleton(bad);
  assert.ok(Math.hypot(...J.aF.map((v, i) => v - [0.23, 0, 0.035][i])) > 0.01);
});
