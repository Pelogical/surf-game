"""Original SURF.EXE audio: sound effects and music loops, synthesized from scratch with numpy.

No samples, no sample packs, no third-party audio: every waveform comes from the oscillators, noise and filters in
this file, so the output is original work owned by the project (see art/production/LICENSES.md).
SFX -> .caf (16-bit PCM, 44.1 kHz, mono). Music -> .m4a (AAC 160 kbps, stereo), loops sample-exact.
"""
import json
import math
import os
import subprocess
import tempfile
import wave

import numpy as np
from scipy.signal import lfilter

import lib

SR = 44100
RNG = np.random.default_rng(20261208)
OUT = os.path.join(lib.OUT, 'audio')


# ----------------------------------------------------------------------------- DSP

def t_(dur):
    return np.arange(int(dur * SR)) / SR


def noise(dur, seed=None):
    r = np.random.default_rng(seed) if seed is not None else RNG
    return r.uniform(-1, 1, int(dur * SR))


def onepole_lp(x, fc):
    """fc may be a scalar or per-sample array."""
    if np.ndim(fc) == 0:
        a = math.exp(-2 * math.pi * fc / SR)
        return lfilter([1 - a], [1, -a], x)
    fc = np.broadcast_to(np.asarray(fc, float), x.shape)
    a = np.exp(-2 * np.pi * fc / SR)
    y = np.empty_like(x)
    s = 0.0
    for i in range(len(x)):
        s = (1 - a[i]) * x[i] + a[i] * s
        y[i] = s
    return y


def lp(x, fc, order=2):
    for _ in range(order):
        x = onepole_lp(x, fc)
    return x


def hp(x, fc):
    return x - onepole_lp(x, fc)


def bp(x, lo, hi):
    return lp(hp(x, lo), hi)


def svf_bp(x, fc, q=4.0):
    """State-variable band-pass with per-sample centre frequency (for resonant sweeps)."""
    fc = np.broadcast_to(np.asarray(fc, float), x.shape)
    y = np.empty_like(x)
    low = band = 0.0
    for i in range(len(x)):
        f = 2 * math.sin(math.pi * min(fc[i], SR / 6) / SR)
        high = x[i] - low - band / q
        band += f * high
        low += f * band
        y[i] = band
    return y


def env(n, a, d, s=0.0, r=0.0, sus=0.0):
    """ADSR in seconds over n samples (sus = sustain time)."""
    A, D, S_, R = int(a * SR), int(d * SR), int(sus * SR), int(r * SR)
    e = np.concatenate([np.linspace(0, 1, max(1, A)), np.linspace(1, s, max(1, D)), np.full(max(0, S_), s),
                        np.linspace(s, 0, max(1, R))])
    if len(e) < n:
        e = np.concatenate([e, np.zeros(n - len(e))])
    return e[:n]


def expdecay(n, tau):
    return np.exp(-np.arange(n) / (tau * SR))


def osc(freq, dur, kind='sine', duty=0.5, phase=0.0):
    n = int(dur * SR)
    f = np.broadcast_to(np.asarray(freq, float), (n,))
    ph = (np.cumsum(f) / SR + phase) % 1.0
    if kind == 'sine':
        return np.sin(2 * np.pi * ph)
    if kind == 'tri':
        return 4 * np.abs(ph - 0.5) - 1
    if kind == 'saw':
        return 2 * ph - 1
    if kind == 'pulse':
        return np.where(ph < duty, 1.0, -1.0)
    raise ValueError(kind)


def delay(x, secs, fb=0.35, mix=0.3, wrap=False):
    d = int(secs * SR)
    y = x.copy()
    buf = np.zeros(len(x) + d * 8)
    buf[:len(x)] = x
    out = buf.copy()
    for i in range(1, 8):
        g = fb ** i
        if g < 0.01:
            break
        out[i * d:i * d + len(x)] += x * g * mix / fb
    if wrap:
        tail = out[len(x):]
        y = out[:len(x)].copy()
        k = min(len(tail), len(y))
        y[:k] += tail[:k]
        return y
    return out[:len(x) + d * 3]


def reverb(x, mix=0.25, wrap=False, size=1.0):
    """Small Schroeder reverb (4 combs + 2 all-passes)."""
    n = len(x)
    pad = int(SR * 1.2 * size)
    xin = np.concatenate([x, np.zeros(pad)])
    out = np.zeros_like(xin)
    for dl, g in ((0.0297, .78), (0.0371, .76), (0.0411, .74), (0.0437, .72)):
        d = int(dl * SR * size)
        den = np.zeros(d + 1); den[0] = 1; den[d] = -g
        out += lfilter([1.0], den, xin)
    for dl, g in ((0.005, .7), (0.0017, .7)):
        d = int(dl * SR)
        num = np.zeros(d + 1); num[0] = -g; num[d] = 1
        den = np.zeros(d + 1); den[0] = 1; den[d] = -g
        out = lfilter(num, den, out)
    out = out / 4
    if wrap:
        res = x * (1 - mix) + out[:n] * mix
        tail = out[n:] * mix
        res[:len(tail)] += tail[:n]
        return res
    return np.concatenate([x, np.zeros(pad)]) * (1 - mix) + out * mix


def norm(x, peak=0.89):
    m = np.max(np.abs(x)) or 1
    return x * (peak / m)


def fade(x, fi=0.003, fo=0.01):
    n = len(x)
    a, b = int(fi * SR), int(fo * SR)
    x = x.copy()
    if a:
        x[:a] *= np.linspace(0, 1, a)
    if b:
        x[-b:] *= np.linspace(1, 0, b)
    return x


def mtof(m):
    return 440.0 * 2 ** ((m - 69) / 12)


# ----------------------------------------------------------------------------- SFX

def sfx_library():
    S = {}

    def splash(dur, bright, tau, seed):
        n = noise(dur, seed)
        e = env(len(n), 0.004, dur * .2, .5, dur * .75)
        x = bp(n, 300, bright) * e * expdecay(len(n), tau)
        return x

    # --- water / ride
    for name, dur, lo, hi, tau in (('wave_crash_small', 1.6, 120, 2600, 0.55), ('wave_crash_large', 3.2, 60, 3200, 1.2)):
        n = noise(dur, hash(name) % 1000)
        body = lp(n, 900) * env(len(n), 0.06, 0.4, .7, dur - .5) * 1.4
        hiss = hp(n, 1800) * env(len(n), 0.02, 0.2, .4, dur - .25) * 0.5
        thump = osc(np.linspace(70, 38, int(dur * SR)), dur) * expdecay(int(dur * SR), 0.18)
        S[name] = norm(lp(body + hiss, hi, 1) + thump * (0.9 if 'large' in name else 0.5))
    # loops (seamless: crossfade end into start)
    def loopify(x, xf=0.5):
        k = int(xf * SR)
        y = x[:-k].copy()
        ramp = np.linspace(0, 1, k)
        y[:k] = y[:k] * ramp + x[-k:] * (1 - ramp)
        return y
    n = noise(8.5, 11)
    swell = 0.6 + 0.4 * np.sin(2 * np.pi * t_(8.5) / 4.0) ** 2
    S['ocean_ambience_loop'] = norm(loopify(lp(n, 500) * swell + hp(lp(n, 3000), 1200) * 0.18 * swell), 0.7)
    n = noise(4.5, 12)
    S['whitewater_loop'] = norm(loopify(bp(n, 250, 2400) * (0.8 + 0.2 * np.sin(2 * np.pi * t_(4.5) * 3.1))), 0.75)
    n = noise(3.5, 13)
    rum = lp(n, 180, 3) * 3 + svf_bp(n, 420 + 80 * np.sin(2 * np.pi * t_(3.5) / 3.0), 6) * 0.6
    S['barrel_roar_loop'] = norm(loopify(rum), 0.8)
    n = noise(2.5, 14)
    S['rail_hiss_loop'] = norm(loopify(bp(n, 1800, 6500) * 0.6), 0.5)
    for k in range(3):
        d = 0.42
        n = noise(d, 20 + k)
        sweep = np.linspace(700 + k * 90, 2200, len(n))
        x = svf_bp(n, sweep, 3) * env(len(n), 0.02, 0.1, 0.4, 0.28)
        x += osc(np.linspace(180, 90, len(n)), d) * expdecay(len(n), 0.03) * 0.25
        S[f'paddle_stroke_{k + 1}'] = norm(x, 0.7)
    d = 0.75
    n = noise(d, 30)
    whoosh = svf_bp(n, np.linspace(400, 2600, len(n)), 2.5) * env(len(n), 0.12, 0.2, .3, 0.4)
    slap = np.zeros(len(n)); i0 = int(0.38 * SR)
    slap[i0:] = (osc(np.linspace(140, 60, len(n) - i0), (len(n) - i0) / SR) * expdecay(len(n) - i0, 0.05)
                 + bp(noise((len(n) - i0) / SR, 31), 500, 4000) * expdecay(len(n) - i0, 0.08) * 0.6)
    S['popup'] = norm(whoosh + slap)
    for name, d, peak, tau in (('carve_spray_small', 0.45, 3200, .14), ('carve_spray_medium', 0.7, 4200, .24),
                               ('carve_spray_large', 1.1, 5200, .4)):
        n = noise(d, hash(name) % 997)
        sweep = np.concatenate([np.linspace(900, peak, len(n) // 3), np.full(len(n) - len(n) // 3, peak)])
        S[name] = norm(svf_bp(n, sweep, 1.8) * env(len(n), 0.05, d * .3, .6, d * .6) + hp(n, 3000) * expdecay(len(n), tau) * .3)
    d = 0.5
    n = noise(d, 40)
    S['snap'] = norm(hp(n, 900) * expdecay(len(n), 0.07) * 1.5 + svf_bp(n, 2400, 2) * env(len(n), .002, .08, .3, .35))
    d = 0.9
    n = noise(d, 41)
    S['air_whoosh'] = norm(svf_bp(n, 500 + 2000 * np.sin(np.pi * t_(d) / d) ** 2, 3) * np.sin(np.pi * t_(d) / d) ** 1.5)
    d = 0.8
    n = noise(d, 42)
    S['landing'] = norm(osc(np.linspace(110, 45, int(d * SR)), d) * expdecay(int(d * SR), 0.09) + splash(d, 3500, 0.25, 43) * 0.8)
    d = 2.2
    S['wipeout'] = norm(splash(d, 3000, 0.6, 44) + lp(noise(d, 45), 200, 3) * env(int(d * SR), .05, .3, .6, 1.8) * 3
                        + osc(np.linspace(90, 30, int(d * SR)), d) * expdecay(int(d * SR), 0.25))
    d = 1.0
    n = noise(d, 46)
    S['barrel_exit_spit'] = norm(hp(n, 600) * env(len(n), .01, .15, .5, .8) * expdecay(len(n), .35) + lp(n, 300, 2) * expdecay(len(n), .2) * 2)
    d = 0.35
    S['pump'] = norm(svf_bp(noise(d, 47), np.linspace(600, 1400, int(d * SR)), 2) * env(int(d * SR), .06, .1, .5, .18), 0.5)
    d = 0.6
    S['hand_drag'] = norm(bp(noise(d, 48), 1200, 5000) * env(int(d * SR), .05, .1, .7, .4), 0.55)
    S['floater_slide'] = norm(bp(noise(0.9, 49), 300, 1500) * env(int(0.9 * SR), .05, .2, .7, .6), 0.6)
    # --- game feel pass (WS04, One More Wave): sounds for moments that had none
    # rail_engage: the rail biting as a turn loads - a low, short carve-in (water tearing, a little body), soft.
    d = 0.42
    n = noise(d, 70)
    x = svf_bp(n, np.linspace(380, 1500, int(d * SR)), 2.2) * env(int(d * SR), .03, .12, .45, .22)
    x += lp(n, 220, 2) * env(int(d * SR), .02, .08, .3, .2) * 1.6
    S['rail_engage'] = norm(x, 0.55)
    # landing_heavy: a big air coming down - deeper thump, longer wash than landing
    d = 1.1
    S['landing_heavy'] = norm(osc(np.linspace(95, 36, int(d * SR)), d) * expdecay(int(d * SR), 0.13) * 1.3
                              + splash(d, 4200, 0.38, 71) * 0.9 + lp(noise(d, 72), 260, 2) * expdecay(int(d * SR), 0.3) * 1.2)
    # barrel_enter: the lip folding over - a hollow low whoomp that swells and closes in
    d = 1.3
    n = noise(d, 73)
    whomp = lp(n, np.linspace(1400, 260, int(d * SR)), 2) * env(int(d * SR), .05, .3, .5, .9) * 2.2
    body = osc(np.linspace(62, 44, int(d * SR)), d) * env(int(d * SR), .08, .4, .4, .8) * 0.7
    S['barrel_enter'] = norm(reverb(whomp + body, .3), 0.85)
    # kick_out: flicking out the back of the wave - a light splash and air
    d = 0.6
    n = noise(d, 74)
    S['kick_out'] = norm(svf_bp(n, np.linspace(2600, 900, int(d * SR)), 2) * env(int(d * SR), .01, .1, .4, .4)
                         + splash(d, 3000, 0.15, 75) * 0.5, 0.6)
    # ocean_muffled_loop: the ocean heard from inside the barrel - same swell as the ambience, low-passed and closer
    n = noise(8.5, 11)
    swell = 0.6 + 0.4 * np.sin(2 * np.pi * t_(8.5) / 4.0) ** 2
    S['ocean_muffled_loop'] = norm(loopify(lp(n, 260, 3) * swell * 2.5 + svf_bp(n, 180, 3) * 0.4), 0.7)

    # --- UI
    def blip(f0, f1, d, kind='pulse', duty=.25, tau=.08, vol=1.0):
        x = osc(np.linspace(f0, f1, int(d * SR)), d, kind, duty) * expdecay(int(d * SR), tau)
        return lp(x, 6000, 1) * vol

    def notes(seq, step, kind='pulse', duty=.25, tau=.12, tail=0.3, vib=0.0):
        total = int((len(seq) * step + tail) * SR)
        y = np.zeros(total)
        for i, m in enumerate(seq):
            if m is None:
                continue
            dur = step + tail
            f = mtof(m) * (1 + vib * np.sin(2 * np.pi * 6 * t_(dur)))
            x = osc(f, dur, kind, duty) * expdecay(int(dur * SR), tau)
            i0 = int(i * step * SR)
            y[i0:i0 + len(x)] += x[:total - i0]
        return lp(y, 7000, 1)

    S['ui_tap'] = norm(blip(1400, 1100, 0.05, tau=.015), 0.5)
    S['ui_back'] = norm(blip(900, 600, 0.07, tau=.02), 0.5)
    S['ui_confirm'] = norm(notes([79, 84], 0.06, tau=.05, tail=.12), 0.6)
    S['ui_error'] = norm(notes([52, 49], 0.09, duty=.5, tau=.08, tail=.1), 0.55)
    S['ui_toggle'] = norm(blip(1800, 1800, 0.03, duty=.5, tau=.01), 0.45)
    S['ui_swipe'] = norm(svf_bp(noise(0.18, 50), np.linspace(1500, 4500, int(.18 * SR)), 2) * env(int(.18 * SR), .02, .05, .4, .1), 0.4)
    S['coin_pickup'] = norm(notes([88, 95], 0.045, duty=.5, tau=.06, tail=.18), 0.6)
    S['coin_tick'] = norm(blip(2600, 2600, 0.025, duty=.5, tau=.008), 0.35)
    S['xp_tick'] = norm(blip(1600, 2000, 0.03, kind='tri', tau=.012), 0.4)
    S['score_pop'] = norm(notes([84, 91], 0.04, kind='tri', tau=.05, tail=.15), 0.55)
    S['level_up'] = norm(reverb(notes([72, 76, 79, 84, 88, 91, 96], 0.065, duty=.25, tau=.2, tail=.6), .25), 0.8)
    S['streak_up'] = norm(notes([76, 81, 88], 0.05, duty=.125, tau=.08, tail=.2), 0.6)
    S['streak_break'] = norm(notes([67, 63, 58], 0.08, duty=.5, tau=.12, tail=.25), 0.55)
    S['unlock'] = norm(reverb(notes([79, 86, 91], 0.07, kind='tri', tau=.25, tail=.5), .3), 0.7)
    S['purchase'] = norm(notes([84, 88, 91, 96], 0.045, duty=.5, tau=.07, tail=.3), 0.6)
    S['medal'] = norm(reverb(notes([84, 91, 96], 0.09, kind='tri', tau=.35, tail=.8, vib=.004), .3), 0.75)
    S['trophy_fanfare'] = norm(reverb(notes([67, 72, 76, 79, None, 76, 79, 84], 0.11, duty=.25, tau=.25, tail=.9, vib=.006), .3), 0.85)
    d = 0.6
    shake = bp(noise(d, 60), 2000, 7000) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 14 * t_(d)))) * env(int(d * SR), .02, .1, .8, .3)
    S['pack_shake'] = norm(shake, 0.6)
    d = 0.45
    S['pack_tear'] = norm(hp(noise(d, 61), 1500) * (np.abs(np.sin(2 * np.pi * 37 * t_(d))) ** 4) * env(int(d * SR), .01, .1, .7, .3), 0.7)
    reveal = {'common': [72, 79], 'uncommon': [72, 76, 79], 'rare': [72, 76, 79, 84], 'epic': [71, 74, 78, 83, 86],
              'legendary': [72, 76, 79, 84, 88, 91, 96, 100]}
    for r, seq in reveal.items():
        x = notes(seq, 0.06 if r != 'legendary' else 0.05, duty=.25, tau=.25, tail=.9, vib=.005)
        if r in ('epic', 'legendary'):
            shimmer = osc(mtof(seq[-1] + 12), len(x) / SR, 'sine') * env(len(x), .2, .3, .4, len(x) / SR - .5) * 0.25
            x = x + shimmer
        S[f'reveal_{r}'] = norm(reverb(x, .35 if r in ('epic', 'legendary') else .2), 0.8)
    return S


# ----------------------------------------------------------------------------- music

def drum_kit():
    k = int(0.35 * SR)
    kick = osc(np.linspace(110, 42, k), k / SR) * expdecay(k, 0.09) * 1.2
    sn = bp(noise(0.25, 70), 900, 7000) * expdecay(int(.25 * SR), 0.06) + osc(190, .25, 'tri') * expdecay(int(.25 * SR), .03) * .5
    hat = hp(noise(0.06, 71), 6000) * expdecay(int(.06 * SR), 0.012)
    ohat = hp(noise(0.25, 72), 5000) * expdecay(int(.25 * SR), 0.07)
    shaker = bp(noise(0.08, 73), 4000, 9000) * env(int(.08 * SR), .02, .03, .2, .03)
    return dict(k=kick, s=sn, h=hat, o=ohat, x=shaker)


def place(buf, x, t, gain=1.0):
    i0 = int(t * SR) % len(buf)
    n = min(len(x), len(buf) - i0)
    buf[i0:i0 + n] += x[:n] * gain
    if n < len(x):                     # wrap around: keeps loops seamless
        buf[:len(x) - n] += x[n:] * gain


CHORDS = {   # root midi + quality
    'maj': [0, 4, 7], 'min': [0, 3, 7], 'maj7': [0, 4, 7, 11], 'min7': [0, 3, 7, 10], 'dom7': [0, 4, 7, 10],
    'sus2': [0, 2, 7], 'add9': [0, 4, 7, 14],
}


def song(spec):
    bpm, bars = spec['bpm'], spec['bars']
    beat = 60 / bpm
    total = bars * 4 * beat
    n = int(round(total * SR))
    L = np.zeros(n); R = np.zeros(n)
    kit = drum_kit()
    prog = spec['prog']
    # drums
    for bar in range(bars):
        pat = spec['drums'][bar % len(spec['drums'])]
        for step, ch in enumerate(pat):
            if ch == '.':
                continue
            t = (bar * 16 + step) * beat / 4 + (spec.get('swing', 0) * beat / 4 if step % 2 else 0)
            g = {'k': .9, 's': .55, 'h': .22, 'o': .25, 'x': .2}[ch]
            place(L, kit[ch], t, g * (0.9 if ch in 'hx' else 1)); place(R, kit[ch], t, g * (1.1 if ch in 'hx' else 1))
    # bass (triangle, root + fifth walking)
    for bar in range(bars):
        root, q = prog[bar % len(prog)]
        for st, (deg, ln) in enumerate(spec['bassline']):
            iv = CHORDS[q][deg % len(CHORDS[q])] + (12 if deg >= len(CHORDS[q]) else 0)
            m = root - 24 + iv
            t = bar * 4 * beat + st * beat * 4 / len(spec['bassline'])
            d = ln * beat
            x = osc(mtof(m), d, 'tri') * env(int(d * SR), .005, .05, .8, .06, max(0, d - .12)) * 0.5
            x = lp(x, 900, 1)
            place(L, x, t); place(R, x, t)
    # pads / comping: tremolo "surf guitar" chords (pulse 12.5%, spring-ish delay)
    comp = np.zeros(n)
    for bar in range(bars):
        root, q = prog[bar % len(prog)]
        for hit in spec['comp']:
            t = bar * 4 * beat + hit[0] * beat
            d = hit[1] * beat
            ch = np.zeros(int(d * SR))
            for iv in CHORDS[q]:
                ch += osc(mtof(root + iv) * (1 + 0.002 * RNG.normal()), d, 'pulse', 0.18)
            trem = 1 - spec.get('trem', 0.0) * (0.5 + 0.5 * np.sin(2 * np.pi * 7.5 * t_(d)))
            ch = lp(ch * trem * env(len(ch), .004, .2, .45, .1, max(0, d - .3)), 2600, 1) * 0.11
            place(comp, ch, t)
    comp = delay(comp, beat * 0.75, fb=.3, mix=.25, wrap=True)[:n]
    L += comp * 0.9; R += comp * 1.1
    # lead melody (pulse 25% with vibrato) given as (beat offset in loop, midi, beats)
    lead = np.zeros(n)
    for (bt, m, ln) in spec['melody']:
        d = ln * beat
        vib = 1 + 0.006 * np.sin(2 * np.pi * 5.5 * t_(d)) * np.clip(t_(d) / 0.25, 0, 1)
        x = osc(mtof(m) * vib, d, spec.get('leadWave', 'pulse'), 0.25) * env(int(d * SR), .01, .1, .6, .08, max(0, d - .2))
        place(lead, lp(x, 3800, 1) * 0.2, bt * beat)
    lead = reverb(lead, .25, wrap=True, size=1.2)[:n]
    L += lead * 1.05; R += lead * 0.95
    # ocean bed under everything (very low)
    if spec.get('oceanBed'):
        bed = lp(noise(total, 99), 400) * (0.6 + 0.4 * np.sin(2 * np.pi * np.arange(n) / n * spec['bars'] / 4) ** 2) * 0.08
        L += bed; R += bed[::-1]
    st = np.stack([L, R], 1)
    return st / (np.max(np.abs(st)) or 1) * 0.89


def seq_from(phrases, beats_per_bar=4):
    """phrases: list of (bar, [(beat, midi, len)...]) -> flat melody list."""
    out = []
    for bar, notes in phrases:
        for b, m, ln in notes:
            out.append((bar * beats_per_bar + b, m, ln))
    return out


SONGS = {
    # Title: laid-back golden-hour surf groove. I - vi - IV - V in E major.
    'music_title': dict(bpm=96, bars=8, swing=0.12, trem=0.55, oceanBed=True,
                        prog=[(64, 'maj'), (61, 'min'), (57, 'maj'), (59, 'maj')],
                        drums=['k...x.s.k.x.s.x.', 'k...x.s.k.k.s.xx'],
                        bassline=[(0, 1.5), (2, .5), (0, 1), (1, 1)],
                        comp=[(1, .5), (2.5, .5), (3, 1)],
                        melody=seq_from([(0, [(0, 76, 1), (1, 78, .5), (1.5, 80, 1.5), (3, 76, 1)]),
                                         (1, [(0, 73, 2), (2, 76, 1), (3, 78, 1)]),
                                         (2, [(0, 81, 1.5), (1.5, 80, .5), (2, 78, 1), (3, 76, 1)]),
                                         (3, [(0, 78, 3), (3, 71, 1)]),
                                         (4, [(0, 76, 1), (1, 78, .5), (1.5, 80, 1.5), (3, 83, 1)]),
                                         (5, [(0, 85, 1.5), (1.5, 83, .5), (2, 80, 2)]),
                                         (6, [(0, 81, 1), (1, 80, 1), (2, 78, 1), (3, 80, 1)]),
                                         (7, [(0, 76, 4)])])),
    # Menu: relaxed, sparse, shorter loop so it never feels like it repeats a hook.
    'music_menu': dict(bpm=88, bars=8, swing=0.1, trem=0.35,
                       prog=[(62, 'maj7'), (64, 'min7'), (59, 'min7'), (57, 'sus2')],
                       drums=['k.....x.k...x...', 'k.....x.k.k.x..x'],
                       bassline=[(0, 2), (2, 1), (1, 1)],
                       comp=[(0, 1.5), (2, 1.5)],
                       leadWave='tri',
                       melody=seq_from([(1, [(2, 78, 1), (3, 81, 1)]), (2, [(0, 79, 3)]),
                                        (5, [(2, 76, 1), (3, 78, 1)]), (6, [(0, 74, 3)]), (7, [(2, 69, 2)])])),
    # Free Surf session: chill, steady, no strong melody (keeps attention on the wave sounds).
    'music_session': dict(bpm=100, bars=16, swing=0.08, trem=0.4, oceanBed=False,
                          prog=[(57, 'min7'), (62, 'dom7'), (55, 'maj7'), (60, 'maj7')],
                          drums=['k.x.x.s.k.x.x.s.', 'k.x.x.s.k.xkx.s.', 'k.x.x.s.k.x.x.s.', 'k.x.xks.k.x.xxsx'],
                          bassline=[(0, .75), (0, .25), (2, 1), (1, .5), (0, .5), (2, 1)],
                          comp=[(.5, .25), (1.5, .25), (2.5, .25), (3.5, .5)],
                          leadWave='tri',
                          melody=seq_from([(4, [(0, 76, 2), (2, 74, 1), (3, 72, 1)]), (5, [(0, 74, 3)]),
                                           (6, [(0, 71, 2), (2, 72, 2)]), (7, [(0, 67, 4)]),
                                           (12, [(0, 79, 1), (1, 76, 1), (2, 74, 2)]), (13, [(0, 72, 2), (2, 74, 2)]),
                                           (14, [(0, 76, 3)]), (15, [(0, 69, 4)])])),
    # Career contest: driving surf-rock energy.
    'music_contest': dict(bpm=132, bars=8, trem=0.7,
                          prog=[(57, 'min'), (53, 'maj'), (55, 'maj'), (52, 'maj')],
                          drums=['k.h.s.h.k.k.s.h.', 'k.h.s.h.k.h.s.hs'],
                          bassline=[(0, .5), (0, .5), (2, .5), (0, .5), (3, .5), (2, .5), (1, .5), (2, .5)],
                          comp=[(0, .5), (.5, .5), (1.5, .5), (2, .5), (3, .5)],
                          melody=seq_from([(0, [(0, 69, .5), (.5, 72, .5), (1, 76, 1), (2, 74, .5), (2.5, 72, .5), (3, 69, 1)]),
                                           (1, [(0, 72, 1.5), (1.5, 74, .5), (2, 77, 2)]),
                                           (2, [(0, 79, 1), (1, 77, .5), (1.5, 76, .5), (2, 74, 1), (3, 71, 1)]),
                                           (3, [(0, 76, 3), (3, 75, 1)]),
                                           (4, [(0, 69, .5), (.5, 72, .5), (1, 76, 1), (2, 79, 1), (3, 81, 1)]),
                                           (5, [(0, 84, 2), (2, 81, 1), (3, 77, 1)]),
                                           (6, [(0, 79, 1), (1, 77, 1), (2, 74, 1), (3, 71, 1)]),
                                           (7, [(0, 69, 2), (2, 68, 2)])])),
}


def stinger_victory():
    spec = dict(bpm=120, bars=2, trem=0.3, prog=[(60, 'maj'), (65, 'maj')], drums=['k...s...k.k.s...', 'k...............'],
                bassline=[(0, 1), (2, 1), (1, 2)], comp=[(0, 1), (2, 2)],
                melody=seq_from([(0, [(0, 72, .5), (.5, 76, .5), (1, 79, .5), (1.5, 84, 1.5), (3, 83, .5), (3.5, 84, .5)]),
                                 (1, [(0, 88, 3)])]))
    return song(spec)


# ----------------------------------------------------------------------------- export

def write_wav(path, x, stereo=False):
    data = np.clip(x, -1, 1)
    pcm = (data * 32767).astype('<i2')
    with wave.open(path, 'wb') as w:
        w.setnchannels(2 if stereo else 1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def ff(args):
    subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y'] + args, check=True)


SFX_USE = {
    'wave_crash_small': 'a wave breaks nearby (lineup, behind the rider)', 'wave_crash_large': 'big set wave / closeout',
    'ocean_ambience_loop': 'menus over the ocean, lineup bed', 'whitewater_loop': 'gain by distance to the foam front',
    'barrel_roar_loop': 'inside the barrel; gain by depth', 'rail_hiss_loop': 'gain/pitch by speed while on rail',
    'paddle_stroke_1': 'tap to paddle (rotate 1-3)', 'paddle_stroke_2': 'tap to paddle', 'paddle_stroke_3': 'tap to paddle',
    'popup': 'hold-to-pop-up completes', 'carve_spray_small': 'turn end, tier 0-1', 'carve_spray_medium': 'turn end, tier 2',
    'carve_spray_large': 'turn end, tier 3+ / power carve', 'snap': 'snap / top turn hit', 'air_whoosh': 'leaving the lip',
    'landing': 'air landed', 'wipeout': 'any wipeout', 'barrel_exit_spit': 'barrel exit (spit)', 'pump': 'each pump',
    'hand_drag': 'hand drag start', 'floater_slide': 'floater on the lip',
    'rail_engage': 'a turn loads the rail (gain by power)', 'landing_heavy': 'big air landing',
    'barrel_enter': 'the lip folds over the rider', 'kick_out': 'clean kick-out at the end of a ride',
    'ocean_muffled_loop': 'the ocean heard from inside the barrel (crossfades with ocean_ambience_loop)',
    'ui_tap': 'button tap', 'ui_back': 'back / close', 'ui_confirm': 'confirm / equip', 'ui_error': 'not allowed / not enough coins',
    'ui_toggle': 'switch', 'ui_swipe': 'carousel page', 'coin_pickup': 'coins awarded', 'coin_tick': 'coin counter tick (rate-limit 20/s)',
    'xp_tick': 'XP bar tick', 'score_pop': 'trick score pops on screen', 'level_up': 'level up overlay', 'streak_up': 'streak grows',
    'streak_break': 'streak reset by wipeout', 'unlock': 'item/break unlocked', 'purchase': 'shop purchase (coins)', 'medal': 'medal/challenge complete',
    'trophy_fanfare': 'contest podium', 'pack_shake': 'pack idle shake before opening', 'pack_tear': 'pack tear',
    'reveal_common': 'pack reveal, common', 'reveal_uncommon': 'pack reveal, uncommon', 'reveal_rare': 'pack reveal, rare',
    'reveal_epic': 'pack reveal, epic', 'reveal_legendary': 'pack reveal, legendary',
}


def build():
    os.makedirs(os.path.join(OUT, 'sfx'), exist_ok=True)
    os.makedirs(os.path.join(OUT, 'music'), exist_ok=True)
    meta = {'note': 'Original audio synthesized by tools/art/production/audio.py. SFX: CAF 16-bit PCM 44.1 kHz mono. '
                    'Music: AAC .m4a stereo, loops are sample-exact (loopStart 0, loopEnd = duration).',
            'buses': {'music': 0.55, 'sfx': 1.0, 'ambience': 0.6, 'ui': 0.7}, 'sfx': {}, 'music': {}}
    tmp = tempfile.mkdtemp()
    for name, x in sfx_library().items():
        x = fade(x)
        w = os.path.join(tmp, name + '.wav')
        write_wav(w, x)
        out = os.path.join(OUT, 'sfx', name + '.caf')
        ff(['-i', w, '-c:a', 'pcm_s16le', out])
        bus = 'ui' if name.startswith(('ui_', 'coin', 'xp_', 'score', 'level', 'streak', 'unlock', 'purchase', 'medal', 'trophy', 'pack', 'reveal')) else (
            'ambience' if name.endswith('_loop') else 'sfx')
        meta['sfx'][name] = {'file': f'sfx/{name}.caf', 'seconds': round(len(x) / SR, 3), 'loop': name.endswith('_loop'),
                             'bus': bus, 'use': SFX_USE.get(name, '')}
        lib.register(id=f'audio/sfx/{name}', kind='sfx', path=f'audio/sfx/{name}.caf', use=SFX_USE.get(name, ''), bus=bus,
                     loop=name.endswith('_loop'))
    songs = dict(SONGS)
    for name, spec in songs.items():
        x = song(spec)
        w = os.path.join(tmp, name + '.wav')
        write_wav(w, x, stereo=True)
        out = os.path.join(OUT, 'music', name + '.m4a')
        ff(['-i', w, '-c:a', 'aac', '-b:a', '160k', out])
        meta['music'][name] = {'file': f'music/{name}.m4a', 'bpm': spec['bpm'], 'bars': spec['bars'],
                               'seconds': round(len(x) / SR, 3), 'loop': True}
        lib.register(id=f'audio/music/{name}', kind='music', path=f'audio/music/{name}.m4a', loop=True,
                     use={'music_title': 'title screen', 'music_menu': 'main menu / My Surfer / Shop',
                          'music_session': 'Free Surf (optional, default low)', 'music_contest': 'Career heats'}[name])
    x = stinger_victory()
    w = os.path.join(tmp, 'stinger_victory.wav'); write_wav(w, x, stereo=True)
    ff(['-i', w, '-c:a', 'aac', '-b:a', '160k', os.path.join(OUT, 'music', 'stinger_victory.m4a')])
    meta['music']['stinger_victory'] = {'file': 'music/stinger_victory.m4a', 'seconds': round(len(x) / SR, 3), 'loop': False}
    lib.register(id='audio/music/stinger_victory', kind='music', path='audio/music/stinger_victory.m4a', loop=False,
                 use='contest win / milestone screen')
    json.dump(meta, open(os.path.join(OUT, 'audio.json'), 'w'), indent=1)
    lib.register(id='audio/audio.json', kind='data', path='audio/audio.json', use='Audio index: files, buses, loops, uses')
    return meta
