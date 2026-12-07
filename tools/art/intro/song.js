// THE SOUND — every sound comes from an event in score.js.   node song.js  ->  out/music.wav
const path = require('path');
const { SR, Bus, reverb, pingpong, rng, SVF, OnePole } = require('./engine/audio/dsp');
const I = require('./engine/audio/instruments');
const MIX = require('./engine/audio/mix');
const { mtof } = require('./engine/music');
const sc = require('./score');
const { DURATION, m, ev } = sc;

const N = Math.ceil(DURATION * SR);
const bus = () => new Bus(N);
const tv = bus(), fx = bus(), choir = bus(), pad = bus(), gtr = bus(), verb = bus(), dly = bus();
const TAU = Math.PI * 2;
const edge = (i, n, a = 0.004) => Math.min(1, i / (a * SR), (n - i) / (a * SR)); // click-free start and end

// ---------- the three dead channels ----------
function staticHiss(len, seed) {
  const out = new Float32Array(Math.round(len * SR)), w = rng(seed), hp = new OnePole();
  for (let i = 0; i < out.length; i++) out[i] = hp.hp(w(), 500) * 0.5 * edge(i, out.length);
  return out;
}
function testTone(len) { // the colour-bar tone, softened: a round low sine with a slow wobble, eased in and out
  const out = new Float32Array(Math.round(len * SR));
  let ph = 0;
  for (let i = 0; i < out.length; i++) {
    const t = i / SR, env = Math.min(1, t / 0.06, (len - t) / 0.08);
    ph += TAU * 392 * (1 + 0.004 * Math.sin(TAU * 5 * t)) / SR;
    out[i] = (Math.sin(ph) + 0.12 * Math.sin(2 * ph)) * 0.3 * Math.max(0, env);
  }
  return out;
}
function scramble(len, seed) { // a torn picture: chopped hiss over a rolling buzz
  const out = new Float32Array(Math.round(len * SR)), w = rng(seed), bp = new SVF();
  for (let i = 0; i < out.length; i++) {
    const t = i / SR, chop = Math.sin(TAU * 27 * t) > 0.1 ? 1 : 0.25;
    let buzz = 0; for (let k = 1; k <= 9; k += 2) buzz += Math.sin(TAU * 118 * k * t + k) / k;
    out[i] = (bp.bp(w(), 1800 + 1200 * Math.sin(TAU * 3.1 * t), 1.2) * 0.9 * chop + buzz * 0.16 * chop) * edge(i, out.length);
  }
  return out;
}
tv.addMono(staticHiss(ev.ch2 - ev.on, 11), ev.on, 0.8);
tv.addMono(testTone(ev.ch3 - ev.ch2), ev.ch2, 0.42);
tv.addMono(scramble(ev.black - ev.ch3, 13), ev.ch3, 0.8);
// faint mains hum for as long as the set is on
{
  const len = DURATION - ev.on, out = new Float32Array(Math.round(len * SR));
  for (let i = 0; i < out.length; i++) { const t = i / SR; out[i] = (Math.sin(TAU * 60 * t) + 0.5 * Math.sin(TAU * 120 * t) + 0.2 * Math.sin(TAU * 180 * t)) * 0.02 * edge(i, out.length, 0.02); }
  tv.addMono(out, ev.on, 1);
}
// a click and a knock on every channel change
for (const t of [ev.on, ev.ch2, ev.ch3, ev.black]) { fx.addMono(I.tvClick(), t, 0.9); fx.addMono(I.thud(95, 0.05), t, 0.7); }

// ---------- neon buzz on every flicker of the mark ----------
function buzz(len, seed) {
  const n = Math.round((len + 0.03) * SR), out = new Float32Array(n), w = rng(seed), bp = new SVF();
  for (let i = 0; i < n; i++) {
    const t = i / SR, env = Math.min(1, t / 0.001) * (t < len ? 1 : Math.exp(-(t - len) / 0.008));
    let b = 0; for (let k = 1; k <= 11; k++) b += Math.sin(TAU * 120 * k * t + k * 0.7) / k;
    out[i] = (b * 0.35 + bp.bp(w(), 3200, 0.9) * 0.6) * env;
  }
  return out;
}
sc.flicker.main.forEach(([t, d], i) => fx.addMono(buzz(Math.min(d, 0.14), 60 + i), t, i === 0 ? 0.55 : 0.22, -0.1)); // the first strike is the loudest
sc.flicker.o2.forEach(([t, d], i) => fx.addMono(buzz(Math.min(d, 0.1), 80 + i), t, d === Infinity ? 0.5 : 0.14, 0.25));
fx.addMono(I.thud(85, 0.07), ev.shine, 0.9); // the hit as the last O catches

// ---------- the light: a choir "aaah" that opens as the mark draws ----------
const RISE = ev.shine - ev.anim, HOLD = 0.55, REL = 1.3;
sc.choir.forEach(([note, type, enter], k) => {
  const midi = m(note), dur = RISE - enter + HOLD + REL;
  for (let v = 0; v < 3; v++) {
    const x = I.voice(midi + (v - 1) * 0.07, dur, { syl: 'a', type, seed: 40 + k * 7 + v, vib: 0.22 + v * 0.05, breath: 0.1 });
    const rise = RISE - enter;
    for (let i = 0; i < x.length; i++) {
      const t = i / SR;
      x[i] *= t < rise ? Math.pow(t / rise, 1.7) : t < rise + HOLD ? 1 : Math.exp(-(t - rise - HOLD) / (REL * 0.35));
    }
    const pan = ((k % 2 ? 1 : -1) * (0.15 + 0.1 * v)) * (k / sc.choir.length + 0.3);
    choir.addMono(x, ev.anim + enter, 0.3, pan);
    verb.addMono(x, ev.anim + enter, 0.5, -pan);
  }
});
// soft strings under the voices
for (const note of ['D3', 'A3', 'F#4', 'D5']) {
  const s = I.strings(m(note), RISE + HOLD - 0.9, { attack: 0.9, release: 1.4, bright: 0.8, seed: m(note) });
  pad.addStereo(s.L, s.R, ev.anim + 0.9, 0.2); verb.addStereo(s.L, s.R, ev.anim + 0.9, 0.12);
}
fx.addMono(I.noiseSweep(RISE, 900, 9000, { q: 0.7, shape: (x) => x * x * x, pink: true }), ev.anim, 0.16);
// the sting as the last O catches (chime C, chosen by the owner): a chorused electric-piano chord, Dmaj9-ish,
// rolled up quickly, with three glassy sparkles above it bouncing in the echo, like an early-2000s console start-up
['D3', 'A3', 'E4', 'F#4', 'C#5'].forEach((n, i) => { const e = I.epiano(m(n), 2.2, { index: 1.6, decay: 1.4 }); gtr.addMono(e, ev.shine + i * 0.012, 0.2, (i - 2) * 0.2); verb.addMono(e, ev.shine, 0.12); });

// ---------- mix ----------
const stems = { tv, fx, choir, pad, gtr, verb: reverb(verb, { room: 0.93, damp: 0.18, predelay: 0.02 }), dly: pingpong(dly, 0.1875 * 1.5, 0.42, 3800) };
const GAIN = { tv: 1.3, fx: 0.9, choir: 1.3, pad: 2.2, gtr: 1.6, verb: 0.8, dly: 2.0 };
const out = path.join(__dirname, 'out');
const mix = MIX.mixdown(stems, GAIN, { stemDir: process.env.STEMS ? out : null });
MIX.highpass(mix, 30);
MIX.fadeOut(mix, ev.out, DURATION);
const M = MIX.master(mix, parseFloat(process.env.DRIVE || '0.8'), undefined, { lufs: process.env.LUFS ? parseFloat(process.env.LUFS) : null });
MIX.writeWav(path.join(out, 'music.wav'), mix);
console.log(`wrote out/music.wav (${DURATION.toFixed(2)}s${M.lufs !== undefined ? `, ${M.lufs.toFixed(1)} LUFS at drive ${M.drive.toFixed(2)}` : ''})`);
