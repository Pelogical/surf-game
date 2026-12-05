// One-thumb input. TouchInput is DOM-free so it can be unit tested; bindInput wires it
// to pointer and keyboard events. The sim only ever sees sample(): { down, aim }.

export class TouchInput {
  constructor() {
    this.mode = 'A';          // 'A' continuous analog aim, 'B' three discrete targets
    this.aimRangePx = 90;     // vertical drag distance for full aim
    this.pointerId = null;
    this.originY = 0;
    this.aimRaw = 0;          // -1..1 from the active pointer
    this.latched = 0;         // a press that began since the last sample
    this.keyHeld = 0; this.keyUp = 0; this.keyDn = 0; this.keyAim = 0;
    this.aimOut = 0;          // smoothed output for mode B
  }
  pointerDown(id, x, y) {
    if (this.pointerId !== null) return false;   // extra fingers are ignored
    this.pointerId = id; this.originY = y; this.aimRaw = 0; this.latched = 1;
    return true;
  }
  pointerMove(id, x, y) {
    if (id !== this.pointerId) return;
    const v = (this.originY - y) / this.aimRangePx;
    this.aimRaw = v < -1 ? -1 : v > 1 ? 1 : v;
  }
  pointerUp(id) { if (id === this.pointerId) { this.pointerId = null; } }
  pointerCancel(id) { this.pointerUp(id); }
  // Focus loss, tab hidden, orientation change: nothing may stay held.
  releaseAll() { this.pointerId = null; this.keyHeld = 0; this.keyUp = 0; this.keyDn = 0; this.latched = 0; }
  key(code, isDown) {
    if (code === 'Space') { if (isDown && !this.keyHeld) { this.latched = 1; this.keyAim = 0; } this.keyHeld = isDown ? 1 : 0; return true; }
    if (code === 'ArrowUp') { this.keyUp = isDown ? 1 : 0; return true; }
    if (code === 'ArrowDown') { this.keyDn = isDown ? 1 : 0; return true; }
    return false;
  }
  get held() { return this.pointerId !== null || this.keyHeld === 1; }
  // Called exactly once per simulation tick.
  sample() {
    const down = this.held || this.latched ? 1 : 0;
    this.latched = 0;
    if (this.keyUp) this.keyAim = Math.min(127, this.keyAim + 7);
    if (this.keyDn) this.keyAim = Math.max(-127, this.keyAim - 7);
    let raw = this.pointerId !== null ? Math.round(this.aimRaw * 127) : this.keyHeld ? this.keyAim : 0;
    if (this.mode === 'B') {
      const target = raw > 42 ? 110 : raw < -42 ? -110 : 0;
      const d = target - this.aimOut;
      this.aimOut += d > 24 ? 24 : d < -24 ? -24 : d;
      if (!down) this.aimOut = 0;
      raw = this.aimOut;
    }
    return { down, aim: raw };
  }
}

// `ref.current` is whichever input class is active, so schemes can be swapped live.
export function bindInput(ref, el, onKey) {
  const opts = { passive: false };
  el.addEventListener('pointerdown', e => {
    if (e.pointerType === 'mouse' && e.button !== 0) return;
    e.preventDefault();
    if (ref.current.pointerDown(e.pointerId, e.clientX, e.clientY)) { try { el.setPointerCapture(e.pointerId); } catch (_) { /* not capturable */ } }
  }, opts);
  el.addEventListener('pointermove', e => { ref.current.pointerMove(e.pointerId, e.clientX, e.clientY); }, opts);
  el.addEventListener('pointerup', e => { ref.current.pointerUp(e.pointerId); }, opts);
  el.addEventListener('pointercancel', e => { ref.current.pointerCancel(e.pointerId); }, opts);
  el.addEventListener('lostpointercapture', e => { ref.current.pointerCancel(e.pointerId); });
  el.addEventListener('contextmenu', e => e.preventDefault());
  window.addEventListener('blur', () => ref.current.releaseAll());
  document.addEventListener('visibilitychange', () => { if (document.hidden) ref.current.releaseAll(); });
  window.addEventListener('orientationchange', () => ref.current.releaseAll());
  const mine = ['Space', 'ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight'];
  window.addEventListener('keydown', e => {
    if (e.repeat) { if (mine.includes(e.code)) e.preventDefault(); return; }
    if (ref.current.key(e.code, true)) e.preventDefault(); else if (onKey) onKey(e);
  });
  window.addEventListener('keyup', e => { if (ref.current.key(e.code, false)) e.preventDefault(); });
}

// Free-carve scheme: hold the left or right half to lean, swipe up or down for tricks,
// quick taps to pump. Up to two fingers: one can lean while the other swipes.
// sample(): { lean: -1|0|1, tap: 0|1, swipe: 0|1 (up)|2 (down) }
// Keyboard: hold Left/Right to lean, hold Down to hand-drag, tap Up (or Space) to pump.
// One thumb. Wherever the thumb lands is neutral; dragging left of that point heads up the wave, right
// heads back down, and the further from the start the harder it turns (a power curve, so small moves are
// fine control). A fast flick commits a trick: flick right = turn, flick left = carve, flick up = air.
// A second finger held down is the hand drag. Keyboard: hold Left/Right to steer, double-tap for the
// trick in that direction, double-tap Up for an air, hold Down to drag.
// sample(): { lean, steer: -127..127, tap, swipe: 0|1 air|2 right trick|4 left trick, drag, hold }
export class FreeInput {
  // tuning: data/free.json "input". It can be handed over later with configure().
  constructor(tuning) {
    this.width = 800; this.doubleTicks = 17;
    if (tuning) this.configure(tuning);
    this.ptrs = new Map(); this.order = 0; this.qTap = 0; this.qSwipe = 0; this.n = 0; this.cool = 0;
    this.kL = 0; this.kR = 0; this.kD = 0; this.last = {}; this.holdKey = null;
  }
  configure(c) {
    this.range = c.rangePt; this.expo = c.expoMilli / 1000; this.flickPx = c.flickPt; this.flickTicks = c.flickTicks;
    this.axis = c.flickAxisMilli / 1000; this.cooldownTicks = c.flickCooldownTicks; this.holdSteer = c.holdSteer; this.leftWait = c.leftWaitTicks; this.recentre = c.recentreMilli / 1000;
  }
  // 0 none, 1 up, 2 right, 4 left, for a movement of (fx, fy) inside the flick window
  classify(fx, fy) {
    if (Math.abs(fx) >= this.flickPx && Math.abs(fx) > Math.abs(fy) * this.axis) return fx > 0 ? 2 : 4;
    if (fy <= -this.flickPx && Math.abs(fy) > Math.abs(fx) * this.axis) return 1;
    return 0;
  }
  pointerDown(id, x, y) {
    if (this.ptrs.size >= 2) return false;
    this.ptrs.set(id, { x0: x, y0: y, x, y, age: 0, hist: [], left: 0, lx: 0, follow: 0, home: x, px: x, order: this.order++ });
    return true;
  }
  pointerMove(id, x, y) { const p = this.ptrs.get(id); if (p) { p.x = x; p.y = y; } }
  // A swipe that ends with the finger lifting still counts, so the lift position is checked too.
  pointerUp(id) {
    const p = this.ptrs.get(id);
    if (!p) return;
    if (!this.cool && p === this.thumb() && p.hist.length) {
      const h0 = p.hist[Math.max(0, p.hist.length - this.flickTicks)], sw = this.classify(p.x - h0[0], p.y - h0[1]);
      if (p.left) { this.qSwipe = sw === 1 ? 1 : 4; this.cool = this.cooldownTicks; }   // lifting ends the wait
      else if (sw) { this.qSwipe = sw; this.cool = this.cooldownTicks; }
    }
    this.ptrs.delete(id);
  }
  pointerCancel(id) { this.ptrs.delete(id); }
  fire(p, sw) {
    this.qSwipe = sw; this.cool = this.cooldownTicks; p.left = 0;
    p.x0 = sw === 4 ? p.lx : p.x; p.y0 = p.y; p.px = p.x; p.hist = [[p.x, p.y]];   // new neutral: where the flick was recognised
    p.follow = sw === 1 ? this.cooldownTicks : 0;           // and what follows an up flick is not steering
  }
  thumb() { let t = null; for (const p of this.ptrs.values()) if (!t || p.order < t.order) t = p; return t; }
  releaseAll() { this.ptrs.clear(); this.kL = 0; this.kR = 0; this.kD = 0; this.qTap = 0; this.qSwipe = 0; this.holdKey = null; }
  key(code, isDown) {
    const trick = { ArrowUp: 1, ArrowDown: 0, ArrowRight: 2, ArrowLeft: 4 }[code];
    if (trick !== undefined) {
      if (isDown && trick) {
        if (this.n - (this.last[code] ?? -999) <= this.doubleTicks) { this.qSwipe = trick; this.last[code] = -999; this.holdKey = code; } else this.last[code] = this.n;
      }
      if (!isDown && this.holdKey === code) this.holdKey = null;
      if (code === 'ArrowLeft') this.kL = isDown ? 1 : 0;
      if (code === 'ArrowRight') this.kR = isDown ? 1 : 0;
      if (code === 'ArrowDown') this.kD = isDown ? 1 : 0;
      return true;
    }
    if (code === 'Space') { if (isDown) this.qTap = 1; return true; }
    return false;
  }
  // Called once per simulation tick.
  sample() {
    this.n++; if (this.cool > 0) this.cool--;
    for (const p of this.ptrs.values()) p.age++;
    const thumb = this.thumb();
    let steer = (this.kR - this.kL) * 127, hold = this.holdKey !== null ? 1 : 0;
    if (thumb) {
      thumb.hist.push([thumb.x, thumb.y]); if (thumb.hist.length > this.flickTicks + 1) thumb.hist.shift();
      const h0 = thumb.hist[0];
      if (!this.cool && thumb.hist.length > 1) {
        const sw = this.classify(thumb.x - h0[0], thumb.y - h0[1]);
        // A swipe left may be the start of "drag left, flick up", so it waits before it counts as a carve.
        if (thumb.left) { if (sw === 1) this.fire(thumb, 1); else if (--thumb.left === 0) this.fire(thumb, 4); }
        else if (sw === 4) { thumb.left = this.leftWait; thumb.lx = thumb.x; }
        else if (sw) this.fire(thumb, sw);
      }
      if (thumb.follow) { thumb.follow--; thumb.x0 = thumb.x; }
      else if (thumb.x0 !== thumb.home) {
        // A flick leaves the neutral far from where the thumb landed. Moving back toward that point
        // carries the neutral part of the way, so both directions have room again without lifting.
        const moved = thumb.x - thumb.px, toHome = thumb.home - thumb.x0;
        if (moved * toHome > 0) {
          thumb.x0 += moved * this.recentre;
          if ((thumb.home - thumb.x0) * toHome <= 0) thumb.x0 = thumb.home;
        }
      }
      thumb.px = thumb.x;
      const nrm = Math.max(-1, Math.min(1, (thumb.x - thumb.x0) / this.range));
      steer = Math.round(Math.sign(nrm) * Math.pow(Math.abs(nrm), this.expo) * 127);
      if (steer >= this.holdSteer) hold = 1;             // still pushing right after a turn: drag it out
    }
    const drag = this.kD || this.ptrs.size >= 2 ? 1 : 0;
    const out = { lean: 0, steer, tap: this.qTap, swipe: this.qSwipe, drag, hold, thumb: thumb || this.kL || this.kR ? 1 : 0 };
    this.qTap = 0; this.qSwipe = 0;
    return out;
  }
}
