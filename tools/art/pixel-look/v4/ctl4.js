function seg(id, opts, get, set) {
  const el = document.getElementById(id); if (!el) return; el.innerHTML = '';
  for (const [v, l] of opts) { const b = document.createElement('button'); b.textContent = l; if (get() === v) b.className = 'on'; b.onclick = () => { set(v); seg(id, opts, get, set); }; el.appendChild(b); }
}
const SCEN_NAMES = [['ride', 'Full ride (all moves)'], ['trim', 'Trim'], ['pump', 'Pumping'], ['bt_snap', 'Bottom turn into snap'], ['roundhouse', 'Roundhouse cutback'], ['air', 'Straight air'], ['barrel', 'Barrel: entry, tube, exit'], ['free', 'Free ride: arrow keys']];
window.addEventListener('load', () => {
  const q = new URLSearchParams(location.hash.slice(1));
  if (q.has('rec')) document.body.classList.add('rec');
  if (q.get('scen')) scen = q.get('scen'); if (q.get('stance')) stance = q.get('stance'); if (q.get('dir')) waveDir = q.get('dir');
  if (q.get('debug')) debugOn = q.get('debug') === '1'; if (q.get('slow')) timeScale = +q.get('slow'); if (q.get('ft')) setSize(+q.get('ft'));
  const reseg = () => {
    seg('ctlScen', SCEN_NAMES, () => scen, v => { scen = v; resetRider(); });
    seg('ctlStance', [['regular', 'Regular'], ['goofy', 'Goofy']], () => stance, v => { stance = v; });
    seg('ctlDir', [['R', 'Right-hander'], ['L', 'Left-hander']], () => waveDir, v => { waveDir = v; });
    seg('ctlSize', [[3, '3 ft'], [6, '6 ft'], [10, '10 ft'], [15, '15 ft']], () => waveFt, v => { setSize(v); resetRider(); });
    seg('ctlPal', [['day', 'Daytime'], ['gold', 'Golden hour']], () => pal, v => pal = v);
    seg('ctlDbg', [[false, 'Off'], [true, 'On']], () => debugOn, v => debugOn = v);
    seg('ctlSlow', [[1, 'Normal'], [0.35, 'Slow motion']], () => timeScale, v => timeScale = v);
  };
  reseg();
  const pb = document.getElementById('pause'); if (pb) pb.onclick = () => { playing = !playing; pb.textContent = playing ? 'Pause' : 'Play'; };
  addEventListener('keydown', e => { if (e.key.startsWith('Arrow')) { ctl.key[e.key] = 1; e.preventDefault(); } });
  addEventListener('keyup', e => { ctl.key[e.key] = 0; });
  resetRider();
  requestAnimationFrame(frame2);
});
window.__dbg = { set(o) { Object.assign(window.__S = window.__S || {}, o); if (o.scen) { scen = o.scen; resetRider(); } if (o.stance) stance = o.stance; if (o.dir) waveDir = o.dir; if ('debug' in o) debugOn = o.debug; if (o.slow) timeScale = o.slow; }, rs() { return { step: RS.step, move: RS.move, s: RS.s, d: RS.X - Xb, phi: RS.phi, v: RS.v / PEEL, air: RS.air, tube: RS.tube, hollow: RS.camInHollow }; }, px() { return window.__rpx; } };
