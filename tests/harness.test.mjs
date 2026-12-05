// The feel-test harness itself: the data check for free.json, the trace loader and the scripted riders.
import test from 'node:test';
import assert from 'node:assert/strict';
import { content } from './helpers.mjs';
import { validateFree, validatePresentation } from '../tools/validate-data.mjs';
import { readFileSync } from 'node:fs';
import { loadTrace, traceNames } from '../tools/traces.mjs';
import { runRiders } from '../tools/riders/riders.mjs';

test('validate-data checks free.json: the real file passes, damage is named', () => {
  assert.deepEqual(validateFree(content.free), []);
  const broken = (change, expect) => {
    const f = structuredClone(content.free);
    change(f);
    assert.ok(validateFree(f).some(e => e.includes(expect)), `${expect}: got ${validateFree(f)}`);
  };
  broken(f => delete f.limit.aheadMm, 'limit.aheadMm');
  broken(f => { f.dragK = 2.5; }, 'not an integer');
  broken(f => { f.autoAir = undefined; }, 'autoAir');
  broken(f => { f.flow.gainBySwing = [[30, 60], [8, 40]]; }, 'must ascend');
  broken(f => { f.air.flickFromHQ10 = 950; }, 'flickFromHQ10');
  broken(f => { f.limit.aheadMm = 7000; }, 'beyond assist.farMm');
  broken(f => { f.loadout.turn = ['nope', 'nope', 'nope']; }, 'unknown animation');
});
test('validate-data checks the presentation file', () => {
  const P = JSON.parse(readFileSync(new URL('../data/presentation.json', import.meta.url)));
  assert.deepEqual(validatePresentation(P), []);
  P.camera.tierZoomMilli = [1, 2]; P.haptics.tierStyle[0] = 'huge'; P.wipeout.overTop.beats[1].atMs = 99999; delete P.spray.lifeMs;
  assert.equal(validatePresentation(P).length, 4);
});
test('traces load, and the recorded rides are there', () => {
  assert.deepEqual(traceNames(), ['owner-a', 'owner-b']);
  assert.equal(loadTrace('owner-a').rules, 'free-0.10.0');
  assert.ok(loadTrace('owner-b').rides.length >= 4);
});
test('scripted riders: deterministic, and each does its own thing', () => {
  const a = runRiders(content, 6), b = runRiders(content, 6);
  assert.deepEqual(a, b);
  const by = Object.fromEntries(a.map(r => [r.rider, r]));
  assert.ok(by.pumper.pumpsPerRide > 20 && by.pumper.speedMean > by.coaster.speedMean + 1, 'the pumper pumps');
  assert.ok(by.airHunter.airsPerRide > 1, 'the air-hunter lands airs');
  assert.equal(by.coaster.tricksPerRide, 0);
});
