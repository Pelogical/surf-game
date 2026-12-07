import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import G from '../rig.mjs';
import { encodeIndexed, encodeRGB, decode, crc32, crc32Table } from '../png.mjs';
import crypto from 'node:crypto';
import { paletteIndex, PART_ORDER, N_INDICES, defaultPalette, OUT, VARIANTS, renderCell, toIndices } from '../build.mjs';
import { DRAWINGS, COLUMNS, KEY_COLUMNS, IB_COLUMNS, LINEUP_COLUMNS, SMOOTH_KEY_COLUMNS, SMOOTH_IB_COLUMNS, TUBECAM_KEY_COLUMNS, TUBECAM_IB_COLUMNS, TRICK_KEY_COLUMNS, TRICK_IB_COLUMNS, BRIDGES, MOVES, PROVISIONAL, SIDES, blend } from '../poses.mjs';

test('every key drawing the owner reviewed renders pixel-identical (except recorded changes)', () => {
  const { cells, changes } = JSON.parse(fs.readFileSync(new URL('./approved.json', import.meta.url), 'utf8'));
  assert.equal(Object.keys(cells).length, 12 * 2 * KEY_COLUMNS.length);
  // Recorded changes: short shorts (those three sheets only), then owner-requested poses (named cells only).
  assert.deepEqual(changes[0].variants, ['crop_shorts-short', 'mop_shorts-short', 'long_shorts-short']);
  assert.deepEqual(changes[1].cells, ['FS air_pop', 'FS air_tuck', 'BS C', 'BS air_tuck']);
  assert.equal(changes.length, 2);
  for (const [key, sha] of Object.entries(cells)) {
    const [id, side, col] = key.split(' '), v = VARIANTS.find((x) => x.id === id);
    const idx = toIndices(renderCell(v, col, side), key);
    assert.equal(crypto.createHash('sha1').update(idx).digest('hex'), sha, `${key} changed`);
  }
});

test('the set: 45 key drawings, one in-between after every key, kinds and phases line up', () => {
  const sharedKeys = KEY_COLUMNS.filter((c) => DRAWINGS[c].shared);
  assert.deepEqual(sharedKeys, ['prone', 'wipe_top_stranded', 'wipe_top_separate', 'wipe_top_gone', 'wipe_ww_bucked',
    'wipe_ww_swallowed', 'wipe_ww_popout']);
  assert.equal((KEY_COLUMNS.length - sharedKeys.length) * 2 + sharedKeys.length, 45);
  assert.deepEqual(COLUMNS.slice(0, KEY_COLUMNS.length), KEY_COLUMNS, 'key columns keep their sheet positions');
  assert.deepEqual(COLUMNS.slice(KEY_COLUMNS.length, KEY_COLUMNS.length + IB_COLUMNS.length), IB_COLUMNS,
    'riding in-betweens keep their sheet positions; the lineup drawings come after them');
  assert.equal(Object.keys(MOVES).length, 57);
  for (const [id, mv] of Object.entries(MOVES)) {
    assert.equal(mv.kinds.length, mv.frames.length, `${id}: kinds`);
    assert.equal(mv.phases.length, mv.frames.length, `${id}: phases`);
    mv.frames.forEach((f, i) => {
      assert.ok(COLUMNS.includes(f), `${id}: unknown frame ${f}`);
      assert.equal(mv.kinds[i], i % 2 ? DRAWINGS[f].kind : 'key', `${id}: frame ${i} kind`);
      if (i % 2 === 0) assert.ok(KEY_COLUMNS.includes(f) || SMOOTH_KEY_COLUMNS.includes(f) || TUBECAM_KEY_COLUMNS.includes(f) || TRICK_KEY_COLUMNS.includes(f) || (DRAWINGS[f].lineup && !DRAWINGS[f].kind), `${id}: frame ${i} should be a key`);
    });
    const keys = mv.frames.filter((_, i) => mv.kinds[i] === 'key');
    assert.equal(mv.frames.length, 2 * keys.length, `${id}: N keys must give 2N frames`);
    // trick-library moves (opportunity 100+) chain approved keys, so spins and the 360 carve run longer
    if (mv.opportunity < 100) assert.ok(keys.filter((f) => f !== 'C' && f !== 'pump_tall' && f !== 'trim').length <= 3, `${id}: too many drawings`);
  }
  for (const id of ['trim', 'tube', 'hand_drag']) assert.equal(MOVES[id].frames.length, 2);
  assert.equal(MOVES.held_wrap.held.key, 'wrap');
  for (const c of IB_COLUMNS) {
    const d = DRAWINGS[c];
    assert.ok(d.kind === 'inbetween' || d.kind === 'breathe', `${c}: kind`);
    for (const s of SIDES) assert.ok(PROVISIONAL[s].includes(c), `${s} ${c} should be provisional`);
  }
  // Every drawing not taken straight from the reference rig is provisional.
  for (const s of SIDES) for (const c of KEY_COLUMNS) {
    const d = DRAWINGS[c], authored = d.src.includes('authored') || d.src.includes('mixPose') || d.src.includes('with P[2]');
    if (authored && (d.shared || (d.prov || []).includes(s) || !d.src.includes(' / '))) assert.ok(PROVISIONAL[s].includes(c), `${s} ${c} should be provisional`);
  }
});

test('the lineup set: seated, turning, paddling and the top-down paddle-out, all shared and provisional, after the riding set', () => {
  assert.deepEqual(LINEUP_COLUMNS, ['sit', 'turn', 'paddle_a', 'paddle_b', 'top_a', 'top_b',
    'sit__breathe', 'turn__paddle_a', 'paddle_a__paddle_b', 'paddle_b__paddle_a', 'top_a__top_b', 'top_b__top_a']);
  const at = KEY_COLUMNS.length + IB_COLUMNS.length;
  assert.deepEqual(COLUMNS.slice(at, at + LINEUP_COLUMNS.length), LINEUP_COLUMNS);
  for (const c of LINEUP_COLUMNS) {
    assert.ok(DRAWINGS[c].shared, `${c} is one drawing for both rows`);
    for (const s of SIDES) assert.ok(PROVISIONAL[s].includes(c), `${s} ${c} should be provisional`);
  }
  assert.deepEqual(MOVES.lineup_sit.held, { key: 'sit', loop: ['sit', 'sit__breathe'] });
  assert.deepEqual(MOVES.lineup_turn.frames, ['turn', 'turn__paddle_a']);
  assert.deepEqual(MOVES.lineup_paddle.frames, ['paddle_a', 'paddle_a__paddle_b', 'paddle_b', 'paddle_b__paddle_a']);
  assert.deepEqual(MOVES.lineup_paddle_out.frames, ['top_a', 'top_a__top_b', 'top_b', 'top_b__top_a']);
});

test('blend: halfway between two poses, board objects recursed, missing fields take rig defaults', () => {
  const a = { th: 0, P: [0, 0, 0.4], sp: [0, 0, 1], fx: 1 }, b = { th: 40, P: [0.2, 0, 0.5], sp: [0, 0, 1], fa: [0.33, 0, 0.035],
    board: { at: [0, 0, 0.2], th: 60, pi: 0, ro: 0 } };
  const m = blend(a, b);
  assert.equal(m.th, 20);
  assert.deepEqual(m.P.map((v) => +v.toFixed(3)), [0.1, 0, 0.45]);
  assert.deepEqual(m.fa.map((v) => +v.toFixed(3)), [0.28, 0, 0.035]);
  assert.equal(m.board.th, 30);
  assert.ok(!('fx' in m));
});

test('a pose without the new fields renders the same with them set to their defaults', () => {
  const p = DRAWINGS.trim.FS, q = { ...p, fa: [0.23, 0, 0.035], ba: [-0.27, 0, 0.035], kf: [0.35, 1, 0.25] };
  const a = G.sprite(p, {}, 76, { goofy: 1, noFx: 1, noShadow: 1 }), b = G.sprite(q, {}, 76, { goofy: 1, noFx: 1, noShadow: 1 });
  assert.deepEqual(a.part, b.part);
  assert.deepEqual(a.tone, b.tone);
});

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
    'partOrder', 'defaultPalette', 'variants', 'moves', 'bridges', 'provisional', 'mirrorRule']);
  assert.deepEqual(m.bridges, BRIDGES);
  assert.equal(m.tool, 'sprite-tool v2');
  assert.deepEqual(m.cell, [175, 160]);
  assert.deepEqual(m.pivot, [88, 112]);
  assert.deepEqual(m.columns.slice(0, 8), ['trim', 'C', 'snap_whip', 'snap_pause', 'bottom_lean', 'bottom_hold', 'air_pop', 'air_tuck']);
  assert.equal(m.columns.length, COLUMNS.length);
  assert.deepEqual(m.moves.snap.kinds, ['key', 'inbetween', 'key', 'inbetween', 'key', 'inbetween']);
  assert.ok(m.provisional.BS.includes('C') && m.provisional.BS.includes('snap_whip'));
  assert.ok(!m.provisional.FS.includes('trim') && !m.provisional.FS.includes('snap_pause'));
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

test('the camera pull-in set: steering, entry bridges, air spins and finish, after every older column, all provisional', () => {
  assert.deepEqual(SMOOTH_KEY_COLUMNS, ['steer_up', 'steer_down', 'air_spin_90', 'air_spin_180', 'air_spin_270', 'finish_tall', 'finish_claim']);
  const at = KEY_COLUMNS.length + IB_COLUMNS.length + LINEUP_COLUMNS.length;
  assert.deepEqual(COLUMNS.slice(at, at + SMOOTH_KEY_COLUMNS.length + SMOOTH_IB_COLUMNS.length), [...SMOOTH_KEY_COLUMNS, ...SMOOTH_IB_COLUMNS], 'appended after the lineup set');
  for (const c of [...SMOOTH_KEY_COLUMNS, ...SMOOTH_IB_COLUMNS]) {
    assert.ok(!DRAWINGS[c].shared, `${c} is drawn per side`);
    for (const s of SIDES) assert.ok(PROVISIONAL[s].includes(c), `${s} ${c} should be provisional`);
  }
  // Brief 4.1 and 4.4: the numbers.
  for (const s of SIDES) {
    const trim = DRAWINGS.trim[s], up = DRAWINGS.steer_up[s], down = DRAWINGS.steer_down[s];
    assert.deepEqual([up.th, up.ro, +(trim.P[2] - up.P[2]).toFixed(3)], [30, 10, 0.03]);
    assert.deepEqual([down.th, down.ro, +(trim.P[2] - down.P[2]).toFixed(3)], [-14, -14, 0.02]);
    for (const [c, d] of [['air_spin_90', 90], ['air_spin_180', 180], ['air_spin_270', 270]]) {
      assert.equal(DRAWINGS[c][s].th, DRAWINGS.air_tuck[s].th + d);
      assert.deepEqual({ ...DRAWINGS[c][s], th: 0 }, { ...DRAWINGS.air_tuck[s], th: 0 }, `${c}: only the heading changes`);
    }
    const tall = DRAWINGS.finish_tall[s], claim = DRAWINGS.finish_claim[s];
    assert.deepEqual([tall.th, tall.pi, tall.ro], [0, 0, 0]);
    assert.deepEqual(claim.hf, [0.2, 0.05, 1.0]);
    assert.deepEqual({ ...claim, hf: 0 }, { ...tall, hf: 0 });
  }
  // Every bridge is the trim in-between into a move's first key, and every move without one before now has one.
  for (const [key, col] of Object.entries(BRIDGES)) {
    assert.equal(col, `trim__${key}`);
    assert.ok(COLUMNS.includes(col));
  }
  for (const id of ['snap', 'held_wrap', 'cutback', 'carve', 'floater', 'air', 'pump', 'hand_drag', 'tube', 'bottom_turn']) {
    assert.ok(BRIDGES[MOVES[id].frames[0]], `${id} has a bridge from trim`);
  }
  assert.deepEqual(MOVES.steer.frames, ['steer_up', 'steer_up__breathe', 'steer_down', 'steer_down__breathe']);
  assert.deepEqual(MOVES.steer.held, { key: 'steer_up', loop: ['steer_up', 'steer_up__breathe'] });
  assert.deepEqual(MOVES.steer.alsoHeld, [{ key: 'steer_down', loop: ['steer_down', 'steer_down__breathe'] }]);
  assert.deepEqual(MOVES.air_spin.frames, ['air_spin_90', 'air_spin_90__air_spin_180', 'air_spin_180', 'air_spin_180__air_spin_270',
    'air_spin_270', 'air_spin_270__air_tuck']);
  assert.deepEqual(MOVES.finish.frames, ['finish_tall', 'finish_tall__finish_claim', 'finish_claim', 'finish_claim__trim']);
  assert.deepEqual(MOVES.finish.phases, ['fall', 'fall', 'hold', 'hold']);
});

test('the barrel camera set (sprint A): eight keys per side after every older column, nose 15 degrees down, all provisional', () => {
  assert.deepEqual(TUBECAM_KEY_COLUMNS, ['tubecam_enter', 'tubecam_hold', 'tubecam_high', 'tubecam_low', 'tubecam_exit',
    'tubecam_fall_high', 'tubecam_fall_low', 'tubecam_fall_foam']);
  const n = TUBECAM_KEY_COLUMNS.length + TUBECAM_IB_COLUMNS.length;
  const t = TRICK_KEY_COLUMNS.length + TRICK_IB_COLUMNS.length;
  assert.deepEqual(COLUMNS.slice(-n - t, -t), [...TUBECAM_KEY_COLUMNS, ...TUBECAM_IB_COLUMNS], 'after every older column, before the trick library');
  for (const c of [...TUBECAM_KEY_COLUMNS, ...TUBECAM_IB_COLUMNS]) {
    assert.ok(!DRAWINGS[c].shared, `${c} is drawn per side`);
    for (const s of SIDES) assert.ok(PROVISIONAL[s].includes(c), `${s} ${c} should be provisional`);
  }
  // decision 14: the hold's nose is 15 degrees off straight away from the camera, toward the lower part of the wave
  for (const s of SIDES) assert.equal(+(DRAWINGS.trim.FS && 14.3 - DRAWINGS.tubecam_hold[s].th).toFixed(1), 15);
  assert.equal(BRIDGES.tubecam_enter, 'trim__tubecam_enter');
  for (const id of ['tube_cam', 'tube_cam_high', 'tube_cam_low']) assert.ok(MOVES[id].held, `${id} holds`);
});

test('the trick library set: every trick in data/trick_library.json names a move, new columns appended last and provisional', () => {
  const lib = JSON.parse(fs.readFileSync(new URL('../../../../data/trick_library.json', import.meta.url), 'utf8'));
  for (const t of lib.tricks) assert.ok(MOVES[t.move], `${t.id}: move ${t.move} missing`);
  const t = [...TRICK_KEY_COLUMNS, ...TRICK_IB_COLUMNS];
  assert.deepEqual(COLUMNS.slice(-t.length), t, 'appended last');
  for (const c of t) for (const s of SIDES) assert.ok(PROVISIONAL[s].includes(c), `${s} ${c} should be provisional`);
});
