function seg(id, opts, get, set) {
  const el = document.getElementById(id); if (!el) return; el.innerHTML = '';
  for (const [v, l] of opts) { const b = document.createElement('button'); b.textContent = l; if (get() === v) b.className = 'on'; b.onclick = () => { set(v); seg(id, opts, get, set); }; el.appendChild(b); }
}
const SCEN_NAMES = [['ride', 'Full ride (all moves)'], ['trim', 'Trim'], ['pump', 'Pumping'], ['bt_snap', 'Bottom turn into snap'], ['carve', 'Power carve'], ['roundhouse', 'Roundhouse cutback'], ['air', 'Straight air'], ['barrel', 'Barrel (reads the space)'], ['barrel_force', 'Force a barrel with no room'], ['closeout', 'Barrel into a closeout'], ['free', 'Free ride: arrow keys']];
window.addEventListener('load', () => {
  const q = new URLSearchParams(location.hash.slice(1));
  if (q.has('rec')) document.body.classList.add('rec');
  if (q.get('scen')) scen = q.get('scen'); if (q.get('stance')) stance = q.get('stance'); if (q.get('dir')) waveDir = q.get('dir');
  if (q.get('debug')) debugOn = q.get('debug') === '1'; if (q.get('slow')) timeScale = +q.get('slow'); if (q.get('ft')) setSize(+q.get('ft')); if (q.get('style')) styleId = q.get('style'); if (q.get('kind')) waveKind = q.get('kind');
  const reseg = () => {
    seg('ctlScen', SCEN_NAMES, () => scen, v => { scen = v; resetRider(); });
    seg('ctlStance', [['regular', 'Regular'], ['goofy', 'Goofy']], () => stance, v => { stance = v; });
    seg('ctlDir', [['R', 'Right-hander'], ['L', 'Left-hander']], () => waveDir, v => { waveDir = v; });
    seg('ctlSize', [[3, '3 ft'], [4.5, '4.5 ft'], [6, '6 ft'], [8, '8 ft'], [10, '10 ft'], [15, '15 ft']], () => waveFt, v => { setSize(v); resetRider(); });
    seg('ctlKind', Object.entries(KINDS).map(([k, v]) => [k, v.name]), () => waveKind, v => { waveKind = v; FWC.clear(); resetRider(); });
    seg('ctlStyle', Object.entries(STYLES).map(([k, v]) => [k, v.name]), () => styleId, v => { styleId = v; });
    seg('ctlPal', [['day', 'Daytime'], ['gold', 'Golden hour']], () => pal, v => pal = v);
    seg('ctlDbg', [[false, 'Off'], [true, 'On']], () => debugOn, v => debugOn = v);
    seg('ctlSlow', [[1, 'Normal'], [0.35, 'Slow motion']], () => timeScale, v => timeScale = v);
  };
  reseg();
  const pb = document.getElementById('pause'); if (pb) pb.onclick = () => { playing = !playing; pb.textContent = playing ? 'Pause' : 'Play'; };
  addEventListener('keydown', e => { if (e.key.startsWith('Arrow')) { ctl.key[e.key] = 1; e.preventDefault(); } });
  addEventListener('keyup', e => { ctl.key[e.key] = 0; });
  resetRider();
  requestAnimationFrame(frame3);
});
window.__dbg = { set(o) { Object.assign(window.__S = window.__S || {}, o); if (o.scen) { scen = o.scen; resetRider(); } if (o.stance) stance = o.stance; if (o.dir) waveDir = o.dir; if ('debug' in o) debugOn = o.debug; if (o.slow) timeScale = o.slow; if (o.style) styleId = o.style; if (o.kind) { waveKind = o.kind; FWC.clear(); } if (o.ft) { setSize(o.ft); resetRider(); } }, rs() { return { step: RS.step, move: RS.move, s: RS.s, d: RS.X - Xb, phi: RS.phi, v: RS.v / PEEL, air: RS.air, tube: RS.tube, hollow: RS.camInHollow, cls: TS.cls, covered: TS.covered, clr: TS.clearance, head: RS.headH, depth: TS.depth, wipe: RS.wipe, why: RS.wipeWhy, score: SC.ride, toasts: SC.toasts.map(t => t.s + ' ' + t.sc), comp: RS.comp, cam: camS.p, F: camS.F };  }, px() { return window.__rpx; } };
window.__dbg.geo = (kind, ft) => {
  waveKind = kind; setSize(ft); FWC.clear();
  const rows = [];
  for (const q of [0.15, 0.3, 0.45, 0.6, 0.75]) {
    const X = Xb - q * LP; let row = 'q ' + q.toFixed(2) + ':';
    for (const s of [0.1, 0.2, 0.3, 0.4, 0.5, 0.6]) {
      const F = faceFrame(X, s), t = tubeSpace(X, F.p), k = classify(t);
      row += `  s${s}: ${t.covered ? t.clearance.toFixed(2) + '/' + t.depth.toFixed(2) + ' ' + k.cls.replace(' barrel', 'B') : '-'}`;
    }
    rows.push(row);
  }
  return { h: [bodyH(0.35), bodyH(0.75), bodyH(1)].map(v => v.toFixed(2)).join(' '), rows };
};
Object.assign(window, { stepsNow: () => stepsNow(), get ctl() { return ctl; }, get RS() { return RS; }, get TS() { return TS; }, dRel: () => dRel(), get PEEL() { return PEEL; }, get lineS() { return lineS; }, get camS() { return camS; }, section: X => section(X), hollowPoly: X => hollowPoly(X), tubeCamDbg: (P0) => { const out = []; const head = [P0[0], P0[1] + RS.headH * 0.85, P0[2]]; for (const back of [0.4, 0.8, 1.2, 1.6, 2.0, 2.6, 3.2]) for (const hf of [0.8, 0.6, 0.4]) { const X = P0[0] - back, z = P0[2], ceil = underside(X, z); if (ceil === null) { out.push(back + ":nopoly"); continue; } const S2 = section(X), s = (z - S2.FT[0]) / (S2.fw - S2.FT[0]), floor = s >= 0 && s <= 1 ? S2.FT[1] * (1 - s) * (1 - s) : 0; const q = [X, floor + (ceil - floor) * hf, z]; out.push(back + "/" + hf + " ceil " + ceil.toFixed(2) + " fl " + floor.toFixed(2) + " in " + inHollow(q, 0.14) + " h " + clearLine(q, head)); } return out; } });
