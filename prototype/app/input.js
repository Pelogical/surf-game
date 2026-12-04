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

export function bindInput(input, el, onKey) {
  const opts = { passive: false };
  el.addEventListener('pointerdown', e => {
    if (e.pointerType === 'mouse' && e.button !== 0) return;
    e.preventDefault();
    if (input.pointerDown(e.pointerId, e.clientX, e.clientY)) { try { el.setPointerCapture(e.pointerId); } catch (_) { /* not capturable */ } }
  }, opts);
  el.addEventListener('pointermove', e => { input.pointerMove(e.pointerId, e.clientX, e.clientY); }, opts);
  el.addEventListener('pointerup', e => { input.pointerUp(e.pointerId); }, opts);
  el.addEventListener('pointercancel', e => { input.pointerCancel(e.pointerId); }, opts);
  el.addEventListener('lostpointercapture', e => { input.pointerCancel(e.pointerId); });
  el.addEventListener('contextmenu', e => e.preventDefault());
  window.addEventListener('blur', () => input.releaseAll());
  document.addEventListener('visibilitychange', () => { if (document.hidden) input.releaseAll(); });
  window.addEventListener('orientationchange', () => input.releaseAll());
  window.addEventListener('keydown', e => {
    if (e.repeat) { if (['Space', 'ArrowUp', 'ArrowDown'].includes(e.code)) e.preventDefault(); return; }
    if (input.key(e.code, true)) e.preventDefault(); else if (onKey) onKey(e);
  });
  window.addEventListener('keyup', e => { if (input.key(e.code, false)) e.preventDefault(); });
}
