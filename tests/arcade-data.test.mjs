// data/arcade.json (owner 2026-12-20, arcade direction): the shipped file passes its validator, and the validator
// catches the mistakes that would break a run (falling multiplier steps, an unknown board, a goal kind the run does not
// know, a multiplier goal above the cap).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readJson } from '../tools/load-content.mjs';
import { validateArcade } from '../tools/validate-data.mjs';

const A = readJson('data/arcade.json'), BC = readJson('data/board_classes.json'), F = readJson('data/free.json');

test('the shipped arcade data is valid and starts on a starter board', () => {
  assert.deepEqual(validateArcade(A, BC, F), []);
  assert.equal(A.runSeconds, 60);
  assert.equal(A.multiplierAt.length + 1, 5, 'x1 to x5');
  assert.equal(A.unlocks[0].stars, 0);
});

test('the validator catches broken steps, boards, kinds and goals above the cap', () => {
  const bad = structuredClone(A);
  bad.multiplierAt = [2, 2];
  bad.unlocks[1].board = 'surfmat';
  bad.goals[0].kind = 'distance';
  bad.goals.push({ id: 'mult_9', kind: 'multiplier', target: 9, text: 'REACH X9' });
  bad.trickFamilies.kickflip = 'air';
  const errs = validateArcade(bad, BC, F);
  for (const s of ['multiplierAt', 'surfmat', 'distance', 'mult_9', 'kickflip']) assert.ok(errs.some(e => e.includes(s)), s);
});
