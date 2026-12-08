function seg(id, opts, get, set) {
  const el = document.getElementById(id); el.innerHTML = '';
  for (const [v, l] of opts) { const b = document.createElement('button'); b.textContent = l; if (get() === v) b.className = 'on'; b.onclick = () => { set(v); fi = 0; ft = 0; seg(id, opts, get, set); }; el.appendChild(b); }
}
window.addEventListener('load', () => {
  seg('ctlSize', [[3, '3 ft'], [6, '6 ft'], [10, '10 ft'], [15, '15 ft'], [25, '25 ft']], () => waveFt, v => setSize(v));
  seg('ctlPal', [['day', 'Daytime blue'], ['gold', 'Golden hour']], () => pal, v => pal = v);
  { // every move, grouped: the reel, the base set, then the trick library by family
    const el = document.getElementById('ctlMove'); el.innerHTML = '';
    const sel = document.createElement('select'); sel.style.cssText = 'font:inherit;padding:6px 8px;border-radius:8px;max-width:100%';
    const add = (parent, v, l) => { const o = document.createElement('option'); o.value = v; o.textContent = l; parent.appendChild(o); };
    add(sel, '', 'Ride reel (base moves)');
    const groups = {};
    for (const [id, m] of Object.entries(MOVES)) { const g = m.trick ? 'Trick library: ' + m.family.replace(/_/g, ' ') : 'Base set'; (groups[g] = groups[g] || []).push([id, m.name]); }
    for (const [g, list] of Object.entries(groups)) { const og = document.createElement('optgroup'); og.label = g; for (const [id, n] of list) add(og, id, n); sel.appendChild(og); }
    sel.onchange = () => { moveSel = sel.value || null; fi = 0; ft = 0; };
    el.appendChild(sel);
  }
  const sp = document.getElementById('speed'), so = document.getElementById('speedOut');
  sp.oninput = () => { speed = sp.value / 100; so.textContent = Math.round(speed * 100) + '%'; }; sp.oninput();
  const pb = document.getElementById('pause'); pb.onclick = () => { playing = !playing; pb.textContent = playing ? 'Pause' : 'Play'; };
  requestAnimationFrame(frame);
});
// capture hook for review scripts: jump to frame i of move m, paused
window.__dbg = { go(m, i) { moveSel = m; fi = i; ft = 0; playing = false; }, n(m) { return MOVES[m].FS.length; }, px() { return window.__rpx; }, play() { playing = true; }, old(v) { RIG_OLD = v; } };
