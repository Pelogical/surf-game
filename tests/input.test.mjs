// Mocked interface tests: the DOM-free input class driven with synthetic pointer events.
// These do not prove behaviour on a real touchscreen.
import test from 'node:test';
import assert from 'node:assert/strict';
import { TouchInput } from '../prototype/app/input.js';
import { content, newport } from './helpers.mjs';
import { createSim, step } from '../prototype/sim/sim.js';

test('17 touch cancellation cannot leave a permanent held input', () => {
  const inp = new TouchInput();
  inp.pointerDown(7, 100, 200);
  assert.equal(inp.sample().down, 1);
  inp.pointerCancel(7);
  assert.equal(inp.sample().down, 0);
  inp.pointerDown(8, 0, 0); inp.releaseAll();           // focus loss / tab hidden / rotation
  assert.equal(inp.sample().down, 0);
  inp.key('Space', true); inp.releaseAll();
  assert.equal(inp.sample().down, 0);
  // and through the sim: a cancelled hold ends as a release, never a stuck load
  const sim = createSim(content, newport());
  inp.pointerDown(1, 0, 100);
  for (let i = 0; i < 30; i++) step(sim, inp.sample());
  assert.ok(sim.st.load > 0);
  inp.pointerCancel(1);
  for (let i = 0; i < 5; i++) step(sim, inp.sample());
  assert.equal(sim.st.down, 0);
  assert.equal(sim.st.load, 0);
});

test('pointer identity: a second finger neither steals nor releases the first', () => {
  const inp = new TouchInput();
  assert.equal(inp.pointerDown(1, 0, 300), true);
  assert.equal(inp.pointerDown(2, 0, 0), false);
  inp.pointerMove(2, 0, -500);
  assert.equal(inp.sample().aim, 0, 'the other finger does not aim');
  inp.pointerUp(2);
  assert.equal(inp.sample().down, 1, 'lifting the other finger does not release');
  inp.pointerUp(1);
  assert.equal(inp.sample().down, 0);
});

test('a tap shorter than one tick is still seen exactly once', () => {
  const inp = new TouchInput();
  inp.pointerDown(1, 0, 0); inp.pointerUp(1);
  assert.equal(inp.sample().down, 1);
  assert.equal(inp.sample().down, 0);
  // rapid taps: each press between samples yields a down sample
  let downs = 0;
  for (let i = 0; i < 10; i++) { inp.pointerDown(i, 0, 0); inp.pointerUp(i); downs += inp.sample().down; inp.sample(); }
  assert.equal(downs, 10);
});

test('aim interpretation A is continuous, B is three smoothed targets', () => {
  const a = new TouchInput(); a.pointerDown(1, 0, 300);
  a.pointerMove(1, 0, 300 - 45); assert.equal(a.sample().aim, 64);
  a.pointerMove(1, 0, 300 - 900); assert.equal(a.sample().aim, 127);
  a.pointerMove(1, 0, 300 + 900); assert.equal(a.sample().aim, -127);
  const b = new TouchInput(); b.mode = 'B'; b.pointerDown(1, 0, 300);
  b.pointerMove(1, 0, 300 - 20); assert.equal(b.sample().aim, 0, 'small drags stay on the middle target');
  b.pointerMove(1, 0, 300 - 60);
  const seq = []; for (let i = 0; i < 6; i++) seq.push(b.sample().aim);
  assert.deepEqual(seq, [24, 48, 72, 96, 110, 110], 'moves to the high target smoothly, not in one jump');
  b.pointerMove(1, 0, 300 + 60);
  assert.equal(b.sample().aim, 86);
});

test('keyboard: Space is the thumb, Up and Down adjust aim', () => {
  const k = new TouchInput();
  k.key('Space', true); k.key('ArrowUp', true);
  let s; for (let i = 0; i < 10; i++) s = k.sample();
  assert.deepEqual(s, { down: 1, aim: 70 });
  k.key('ArrowUp', false); k.key('ArrowDown', true);
  for (let i = 0; i < 40; i++) s = k.sample();
  assert.equal(s.aim, -127);
  k.key('Space', false);
  assert.equal(k.sample().down, 0);
});
