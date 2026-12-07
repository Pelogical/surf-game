function seg(id, opts, get, set) {
  const el = document.getElementById(id); el.innerHTML = '';
  for (const [v, l] of opts) { const b = document.createElement('button'); b.textContent = l; if (get() === v) b.className = 'on'; b.onclick = () => { set(v); fi = 0; ft = 0; seg(id, opts, get, set); }; el.appendChild(b); }
}
window.addEventListener('load', () => {
  seg('ctlSize', [[3, '3 ft'], [6, '6 ft'], [10, '10 ft'], [15, '15 ft'], [25, '25 ft']], () => waveFt, v => setSize(v));
  seg('ctlPal', [['day', 'Daytime blue'], ['gold', 'Golden hour']], () => pal, v => pal = v);
  seg('ctlMove', [[null, 'Ride reel'], ['trim', 'Trim'], ['pump', 'Pump'], ['bottom_turn', 'Bottom turn'], ['snap', 'Snap'], ['cutback', 'Cutback'], ['carve', 'Carve'], ['air', 'Air'], ['floater', 'Floater']], () => moveSel, v => moveSel = v);
  const sp = document.getElementById('speed'), so = document.getElementById('speedOut');
  sp.oninput = () => { speed = sp.value / 100; so.textContent = Math.round(speed * 100) + '%'; }; sp.oninput();
  const pb = document.getElementById('pause'); pb.onclick = () => { playing = !playing; pb.textContent = playing ? 'Pause' : 'Play'; };
  requestAnimationFrame(frame);
});
