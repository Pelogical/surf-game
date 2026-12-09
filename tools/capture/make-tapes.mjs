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
for (const f of fs.readdirSync(out)) if (f.endsWith('.json') && !f.startsWith('scn-')) fs.rmSync(path.join(out, f));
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
    inputs: fx.inputs,
  };
  fs.writeFileSync(path.join(out, name + '.json'), JSON.stringify(tape) + '\n');
  index.push({ name, note, ticks: fx.final.tick, seconds: +(fx.final.tick / 60).toFixed(1) });
}
fs.writeFileSync(path.join(out, 'index.json'), JSON.stringify({ format: 1, tapes: index }, null, 2) + '\n');
console.log(`wrote ${index.length} tapes to ${path.relative(repo, out)}`);
