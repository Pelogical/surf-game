// Replay recording and verification. Inputs are tick-indexed changes.
import { createSim, step, checksum, MODE, OUTCOMES } from './sim.js';
import { hex8 } from './hash.js';

export const REPLAY_FORMAT = 1;
export const MAX_TICKS = 60 * 180;

// inputFn(tick, sim) -> { down, aim }. Returns { sim, inputs, events }.
export function runRide(content, wave, opts, inputFn, onEvents) {
  const sim = createSim(content, wave, opts);
  const inputs = [];
  let pd = 0, pa = 0;
  while (sim.st.mode !== MODE.DONE && sim.st.tick < MAX_TICKS) {
    const t = sim.st.tick;
    const inp = inputFn(t, sim) || { down: 0, aim: 0 };
    const d = inp.down ? 1 : 0, a = Math.max(-127, Math.min(127, inp.aim | 0));
    if (d !== pd || a !== pa) { inputs.push([t, d, a]); pd = d; pa = a; }
    const ev = step(sim, { down: d, aim: a });
    if (onEvents && ev.length) onEvents(ev, sim);
  }
  return { sim, inputs };
}

export function makeReplay(content, sim, inputs) {
  return {
    format: 'surfexe-replay', formatVersion: REPLAY_FORMAT,
    simVersion: content.sim.simVersion, dataHash: content.dataHash,
    breakId: sim.wave.breakId, waveId: sim.wave.id, waveSeed: sim.wave.seed,
    wave: sim.wave, loadout: sim.loadout, settings: sim.settings,
    inputs, totalTicks: sim.st.tick,
    result: { scoreMilli: sim.st.score, outcome: OUTCOMES[sim.st.outcome], moves: sim.st.nMoves, pumps: sim.st.nPumps },
    checksum: hex8(checksum(sim)),
  };
}

export function inputFnFromList(inputs) {
  let i = 0, cur = { down: 0, aim: 0 };
  return tick => {
    while (i < inputs.length && inputs[i][0] <= tick) { cur = { down: inputs[i][1], aim: inputs[i][2] }; i++; }
    return cur;
  };
}

// Re-simulates and compares. Refuses to run against a different sim or data version.
export function verifyReplay(content, replay) {
  if (replay.simVersion !== content.sim.simVersion) return { ok: false, reason: 'simVersion mismatch' };
  if (replay.dataHash !== content.dataHash) return { ok: false, reason: 'dataHash mismatch' };
  const { sim } = runRide(content, replay.wave, { settings: replay.settings, loadout: replay.loadout }, inputFnFromList(replay.inputs));
  const sum = hex8(checksum(sim));
  const ok = sum === replay.checksum && sim.st.score === replay.result.scoreMilli && sim.st.tick === replay.totalTicks;
  return { ok, reason: ok ? 'match' : 'divergence', checksum: sum, scoreMilli: sim.st.score, ticks: sim.st.tick };
}
