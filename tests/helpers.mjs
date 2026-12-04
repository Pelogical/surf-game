import { loadContent, loadWave } from '../tools/load-content.mjs';
import { runRide } from '../prototype/sim/replay.js';
import { MODE, releaseError, planRelease, checksum, derived } from '../prototype/sim/sim.js';

export const content = loadContent();
export const newport = () => loadWave('newport_rep');
export const tubeLab = () => loadWave('tube_lab');
export const AIM = { high: 110, mid: 0, low: -110 };

// Scripted player used by tests. steps: [{ sec, aim, offset=0, hold=50, air: ticksToHoldInAir }]
// It only produces inputs. After the steps run out, `after(tick, sim)` supplies input.
export function scripted(steps, after) {
  let i = 0, holding = 0, pressAt = 0, airStart = -1;
  return (tick, sim) => {
    const { st, cfg } = sim;
    if (st.mode === MODE.AIR) {
      const step = steps[i - 1] || {};
      if (airStart !== st.mvStart) airStart = st.mvStart;
      const airTick = tick - (st.mvStart + cfg.moves[st.mv].apexT);
      return { down: airTick < (step.air || 0) ? 1 : 0, aim: 0 };
    }
    if (i >= steps.length) return after ? after(tick, sim) : { down: 0, aim: 0 };
    if (st.mode === MODE.TUBE) return after ? after(tick, sim) : { down: 0, aim: 0 };
    const step = steps[i], offset = step.offset || 0, hold = step.hold || 50;
    const move = planRelease(sim, 1024, step.aim).move;
    const e = releaseError(sim, move.idx, step.sec);
    if (holding) {
      const exitTick = st.mode === MODE.MOVE ? st.mvStart + cfg.moves[st.mv].dur : st.lockUntil;
      if (e >= offset && tick >= exitTick && tick - pressAt >= cfg.S.gesture.tapMaxTicks) { holding = 0; i++; return { down: 0, aim: step.aim }; }
      return { down: 1, aim: step.aim };
    }
    if (-e + offset <= hold) { holding = 1; pressAt = tick; return { down: 1, aim: step.aim }; }
    return { down: 0, aim: 0 };
  };
}

// Runs a ride and returns everything tests need.
export function ride(wave, inputFn, opts = {}) {
  const events = [], trace = [];
  const r = runRide(content, wave, opts, (t, sim) => {
    trace.push({ tick: t, s: sim.st.s, h: sim.st.h, z: sim.st.z, speedQ: sim.st.speedQ, mode: sim.st.mode, foam: sim.st.foam, load: sim.st.load, sum: checksum(sim) });
    return inputFn(t, sim);
  }, ev => events.push(...ev));
  return { ...r, events, trace, of: type => events.filter(e => e.type === type), d: derived(r.sim) };
}

// Input from explicit hold segments: [[fromTick, toTickExclusive, aim], ...]
export const segments = segs => tick => {
  for (const [a, b, aim] of segs) if (tick >= a && tick < b) return { down: 1, aim: aim || 0 };
  return { down: 0, aim: 0 };
};
