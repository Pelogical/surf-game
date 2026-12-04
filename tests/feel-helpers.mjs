// Drives the real input class and rules with a thumb path.
import { content, newport } from './helpers.mjs';
import { createFree, stepFree, normAng } from '../prototype/sim/free.js';
import { FreeInput } from '../prototype/app/input.js';

export const F = content.free;
// thumb(t, sim) -> x (or [x, y]) while touching, null when lifted. Each new touch is its own neutral.
export function ride(thumb, ticks, wave = newport()) {
  const sim = createFree(content, wave), inp = new FreeInput(F.input), events = [], trace = [], samples = [];
  let down = false;
  while (sim.st.mode !== 4 && sim.st.tick < ticks) {
    let p = thumb(sim.st.tick, sim);
    if (typeof p === 'number') p = [p, 500];
    if (p && !down) { inp.pointerDown(1, p[0], p[1]); down = true; }
    else if (p) inp.pointerMove(1, p[0], p[1]);
    else if (down) { inp.pointerUp(1); down = false; }
    const i = inp.sample(); samples.push(i);
    events.push(...stepFree(sim, i));
    trace.push({ ang: normAng(sim.st.ang), h: Math.floor(sim.st.hF / 64), v: sim.st.v, mode: sim.st.mode });
  }
  return { sim, events, trace, samples, of: t => events.filter(e => e.type === t) };
}
export const wiggle = (amp, period, from = 30) => t => 200 + (t < from ? 0 : Math.round(amp * Math.sin(2 * Math.PI * (t - from) / period)));
// A smooth drop then a smooth climb: the thumb moves 4 points a tick at most, so nothing is a flick.
export function line(down, up, release = () => false) {
  let x = 200, ph = 0, gone = false;
  return (t, sim) => {
    const h = sim.st.hF / 64;
    if (t < 20) return x;
    if (ph === 0 && (h < 300 || t > 150)) ph = 1;
    if (ph === 1 && release(h)) gone = true;
    if (gone) return null;
    x += Math.max(-4, Math.min(4, 200 + (ph === 0 ? down : -up) - x));
    return x;
  };
}
export const swipes = r => r.samples.filter(s => s.swipe).map(s => s.swipe);
