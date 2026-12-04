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
// Think of the wave face as the wall of a half-pipe: Left/Right rotate the board, and a double-tap
// commits to a trick in that direction. Double-tap Right = turn (top turn when climbing, cutback when
// trimming high), double-tap Left = carve the other way, double-tap Up = air off the lip.
// Touch: swipe right or down = right trick, swipe left = left trick, swipe up = air; two fingers held = drag.
// sample(): { lean, tap, swipe: 0|1 air|2 right trick|4 left trick, drag, hold }   hold = the key or finger that
// fired the trick is still down; holding through a top turn drags it out and around.
export class FreeInput {
  constructor() {
    this.width = 800; this.swipePx = 46; this.tapTicks = 10; this.leanDelay = 4; this.swipeTicks = 24; this.doubleTicks = 17;
    this.ptrs = new Map(); this.order = 0; this.qTap = 0; this.qSwipe = 0; this.n = 0;
    this.kL = 0; this.kR = 0; this.kD = 0; this.last = {}; this.holdKey = null; this.holdPtr = null;
  }
  pointerDown(id, x, y) {
    if (this.ptrs.size >= 2) return false;
    this.ptrs.set(id, { x0: x, y0: y, side: x < this.width / 2 ? -1 : 1, age: 0, swiped: 0, moved: 0, order: this.order++ });
    return true;
  }
  pointerMove(id, x, y) {
    const p = this.ptrs.get(id); if (!p) return;
    const dx = x - p.x0, dy = y - p.y0, ax = Math.abs(dx), ay = Math.abs(dy);
    p.moved = Math.max(p.moved, ax + ay);
    if (p.swiped || p.age > this.swipeTicks) return;
    if (ay >= this.swipePx && ay > ax * 1.2) { p.swiped = 1; this.qSwipe = dy < 0 ? 1 : 2; this.holdPtr = id; this.holdKey = null; }
    else if (ax >= this.swipePx && ax > ay * 1.2) { p.swiped = 1; this.qSwipe = dx > 0 ? 2 : 4; this.holdPtr = id; this.holdKey = null; }
  }
  pointerUp(id) {
    const p = this.ptrs.get(id); if (!p) return;
    if (!p.swiped && p.age < this.tapTicks && p.moved < 24) this.qTap = 1;
    this.ptrs.delete(id);
  }
  pointerCancel(id) { this.ptrs.delete(id); }
  releaseAll() { this.ptrs.clear(); this.kL = 0; this.kR = 0; this.kD = 0; this.qTap = 0; this.qSwipe = 0; this.holdKey = null; this.holdPtr = null; }
  key(code, isDown) {
    const trick = { ArrowUp: 1, ArrowDown: 0, ArrowRight: 2, ArrowLeft: 4 }[code];
    if (trick !== undefined) {
      if (isDown && trick) {
        if (this.n - (this.last[code] ?? -999) <= this.doubleTicks) { this.qSwipe = trick; this.last[code] = -999; this.holdKey = code; this.holdPtr = null; } else this.last[code] = this.n;
      }
      if (isDown && code === 'ArrowUp') this.qTap = 1;
      if (!isDown && this.holdKey === code) this.holdKey = null;
      if (code === 'ArrowLeft') this.kL = isDown ? 1 : 0;
      if (code === 'ArrowRight') this.kR = isDown ? 1 : 0;
      if (code === 'ArrowDown') this.kD = isDown ? 1 : 0;
      return true;
    }
    if (code === 'Space') { if (isDown) this.qTap = 1; return true; }
    return false;
  }
  sample() {
    this.n++;
    let lean = this.kR - this.kL, best = -1, held = 0;
    for (const p of this.ptrs.values()) { p.age++; if (!p.swiped && p.age > this.leanDelay) { held++; if (p.order > best) { best = p.order; lean = p.side; } } }
    const drag = this.kD || held >= 2 ? 1 : 0;
    if (this.holdPtr !== null && !this.ptrs.has(this.holdPtr)) this.holdPtr = null;
    const hold = this.holdKey !== null || this.holdPtr !== null ? 1 : 0;
    const out = { lean: drag && held >= 2 ? 0 : lean, tap: this.qTap, swipe: this.qSwipe, drag, hold };
    this.qTap = 0; this.qSwipe = 0;
    return out;
  }
}
