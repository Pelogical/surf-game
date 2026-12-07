// Barrel bots for mechanical validation (tests/barrel.test.mjs, npm run barrel-bots). They submit ordinary one-thumb
// inputs only; reading the state to choose them is what a player's eyes do. Not proof of feel.
import { createFree, stepFree, derivedFree } from '../prototype/sim/free.js';

// Steers toward the sweet spot (outside the barrel too, which is the pull-in), leaning down a little against the
// drift while covered. `offset(sim)`: aim that far above the sweet spot instead (a high line stalls deeper).
export const holder = (offset = () => 0) => sim => {
  const err = sim.st.h - derivedFree(sim).tube.sweetHQ10 - offset(sim);
  return { steer: Math.max(-127, Math.min(127, Math.round(err * 0.9 + (sim.st.inTube ? 25 : 0)))), thumb: 1 };
};

// Thumb down, never steers.
export const noSteer = () => () => ({ steer: 0, thumb: 1 });

// Rides each wave to the end with a fresh bot; counts barrels, clean exits, falls by reason, time covered and pots.
export function rideBarrels(content, waves, makeBot) {
  const out = { entered: 0, clean: 0, falls: 0, reasons: {}, ridesPast: 0, secs: [], pots: [] };
  for (const wave of waves) {
    const sim = createFree(content, wave), bot = makeBot();
    let any = false;
    while (sim.st.mode !== 4 && sim.st.tick < 12000) for (const e of stepFree(sim, bot(sim))) {
      if (e.type === 'tube_entered') { out.entered++; any = true; }
      if (e.type === 'tube_exited') { out.clean++; out.secs.push(e.ticks / 60); out.pots.push(e.pointsMilli); }
      if (e.type === 'tube_fall') { out.falls++; out.reasons[e.reason] = (out.reasons[e.reason] || 0) + 1; }
    }
    if (!any) out.ridesPast++;
  }
  const mean = a => (a.length ? a.reduce((x, y) => x + y, 0) / a.length : 0);
  out.meanSec = mean(out.secs); out.meanPot = mean(out.pots);
  return out;
}
