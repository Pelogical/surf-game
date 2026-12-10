// Builds the bundled capture tapes (game/capture/tapes/*.json) from the recorded rides in tests/fixtures/free.
// A tape is a ride the app can play again frame for frame: the wave, the surfer, one input per 60 Hz tick, and how it
// should be filmed (stance, wave direction, tail). The rules are deterministic, so the tape's expected end (ticks,
// outcome, score) is the fixture's, and the app's CaptureTests check it. Run: node tools/capture/make-tapes.mjs
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const out = path.join(repo, 'game/capture/tapes');
// Only the waves the app bundles as practice spots can be replayed (GameContent.practiceWaves).
const bundled = new Set(['newport_rep.json', 'newport-s34.json', 'tube_lab.json']);

// name, fixture, stance, wave direction, note (what the clip is for)
const picks = [
  ['barrel-newport-fs', 'barrel_newport', 'goofy', 'left', 'Newport 1.7 m set wave, frontside barrel and exit'],
  ['barrel-newport-bs', 'barrel_newport', 'regular', 'left', 'Same ride, backside (rail grab)'],
  ['barrel-clean-fs', 'barrel_clean', 'regular', 'right', 'Tube lab: clean barrel, frontside on a right'],
  ['airs-fs', 'thumb_airs', 'goofy', 'left', 'Flick airs down the line'],
  ['turns-bs', 'thumb_turns', 'regular', 'left', 'Big turns, backside'],
  ['smooth-air', 'smooth_line_air', 'regular', 'right', 'Smooth line into an air'],
  ['floater-air', 'floater_flick_air', 'goofy', 'right', 'Floater into a flick air'],
  ['pump-line', 'pump_back_and_forth', 'regular', 'left', 'Pumping for speed (shows the control)'],
  ['hands-off', 'idle', 'regular', 'left', 'No input after the pop-up (wave life: trims, sags, is run down)'],
  ['big-loadout', 'small_wave_big_loadout', 'goofy', 'left', 'Gouges and massive turns on a small wave'],
];

fs.mkdirSync(out, { recursive: true });
// scn-*.json are hand-written QA scenario tapes (script field, no expect): keep them.
for (const f of fs.readdirSync(out)) if (f.endsWith('.json') && !f.startsWith('scn-') && !f.startsWith('report-')) fs.rmSync(path.join(out, f));
const index = [];
for (const [name, fixture, stance, direction, note] of picks) {
  const fx = JSON.parse(fs.readFileSync(path.join(repo, 'tests/fixtures/free', fixture + '.json'), 'utf8'));
  const waveFile = path.basename(fx.wave);
  if (!bundled.has(waveFile)) throw new Error(`${name}: wave ${waveFile} is not bundled in the app`);
  const s = fx.opts?.surfer;
  const tape = {
    format: 1,
    name,
    note,
    source: `tests/fixtures/free/${fixture}.json`,
    rulesVersion: fx.rulesVersion,
    waveFile,
    stance,
    direction,
    surfer: s ? [s.skill, s.speed, s.style] : null,
    turnLoadout: fx.opts?.loadout?.turn ?? null,
    tailSeconds: 1.0,
    expect: { ticks: fx.final.tick, outcome: fx.final.outcome, scoreMilli: fx.final.score },
    pumping: 'flow',   // recorded by the JavaScript rules, which pump the older way (FreeOptions.rhythmPump off)
    inputs: fx.inputs,
  };
  fs.writeFileSync(path.join(out, name + '.json'), JSON.stringify(tape) + '\n');
  index.push({ name, note, ticks: fx.final.tick, seconds: +(fx.final.tick / 60).toFixed(1) });
}
// Scripted before/after pairs for the gameplay-feel pass (owner brief 2026-12-09): the same wave, board, surfer and
// thumb, ridden by the older flow pumping ("before") and by rhythm pumping with the momentum reserve ("after").
// The thumb: settle, five seconds of small steady pumps (about a sixth of the thumb's range, 0.6 s a cycle), a bottom
// turn into a flicked top turn, three more seconds of pumping, then trim. Expected ends are filled from the Swift rules
// (SurfCore CaptureTapeRulesTests prints them) because the JavaScript rules do not have rhythm pumping.
function loopInputs() {
  const rows = [];
  const pump = t => Math.round(16 * Math.sin(Math.PI * t / 18));
  for (let t = 0; t < 1500; t++) {
    let steer = 0, swipe = 0;
    if (t >= 60 && t < 360) steer = pump(t - 60);
    else if (t >= 360 && t < 382) steer = 70;
    else if (t >= 382 && t < 420) { steer = -70; if (t === LOOP_FLICK) swipe = 2; }
    else if (t >= 440 && t < 620) steer = pump(t - 440);
    rows.push([0, steer, 0, swipe, 0, 0, 1]);
  }
  return rows;
}
const LOOP_FLICK = 404;
const pumpFixture = JSON.parse(fs.readFileSync(path.join(repo, 'tests/fixtures/free/pump_back_and_forth.json'), 'utf8'));
const scripted = [
  ['loop-before-fs', 'regular', 'right', 'flow', loopInputs(), 'BEFORE: pump, bottom turn, top turn, pump again (older flow pumping), frontside'],
  ['loop-after-fs', 'regular', 'right', 'rhythm', loopInputs(), 'AFTER: same thumb with rhythm pumping and momentum, frontside'],
  ['loop-before-bs', 'regular', 'left', 'flow', loopInputs(), 'BEFORE: same thumb, older flow pumping, backside'],
  ['loop-after-bs', 'regular', 'left', 'rhythm', loopInputs(), 'AFTER: same thumb with rhythm pumping and momentum, backside'],
  ['pump-line-after', 'regular', 'left', 'rhythm', pumpFixture.inputs, 'AFTER: the recorded pump-line thumb with rhythm pumping (compare pump-line)'],
];
const expectRhythm = JSON.parse(fs.readFileSync(path.join(repo, 'tools/capture/expect-rhythm.json'), 'utf8'));
for (const [name, stance, direction, pumping, inputs, note] of scripted) {
  const tape = {
    format: 1, name, note, source: 'tools/capture/make-tapes.mjs (scripted)', rulesVersion: pumpFixture.rulesVersion,
    waveFile: 'newport_rep.json', stance, direction, surfer: null, turnLoadout: null, tailSeconds: 1.0,
    expect: expectRhythm[name] ?? null, pumping, inputs,
  };
  fs.writeFileSync(path.join(out, name + '.json'), JSON.stringify(tape) + '\n');
  index.push({ name, note, ticks: tape.expect?.ticks ?? null, seconds: tape.expect ? +(tape.expect.ticks / 60).toFixed(1) : null });
}
fs.writeFileSync(path.join(out, 'index.json'), JSON.stringify({ format: 1, tapes: index }, null, 2) + '\n');
console.log(`wrote ${index.length} tapes to ${path.relative(repo, out)}`);
