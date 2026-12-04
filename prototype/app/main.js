import { fetchContent } from '../sim/content.js';
import { createSim, step, MODE, derived, checksum } from '../sim/sim.js';
import { makeReplay, verifyReplay, inputFnFromList } from '../sim/replay.js';
import { hex8 } from '../sim/hash.js';
import { makeBot } from '../bots/bots.js';
import { TouchInput, FreeInput, bindInput } from './input.js';
import { createFree, stepFree, derivedFree, checksumFree } from '../sim/free.js';
import { Renderer } from './render.js';
import { PixelOTS } from './render_ots.js';

const TICK_MS = 1000 / 60;
const $ = id => document.getElementById(id);
const params = new URLSearchParams(location.search);
const WAVES = { newport: '../data/waves/newport_rep.json', tube: '../data/waves/tube_lab.json', big: '../data/waves/big_wave_test.json' };
const loadout = { turn: null };
// Load in and play: tapping the title starts a Newport wave straight away, a different one each ride.
const QUICK = ['../data/waves/newport_rep.json', '../data/waves/generated/newport-s1001.json', '../data/waves/generated/newport-s1002.json', '../data/waves/generated/newport-s1003.json'];
let rides = 0, lastEnd = 0;
const getBest = () => { try { return +localStorage.getItem('surfexe.best') || 0; } catch (_) { return 0; } };
const setBest = v => { try { localStorage.setItem('surfexe.best', String(v)); } catch (_) { /* storage unavailable: best lasts for this visit only */ } };
let best = getBest();
async function quickStart() {
  if (!app.content || performance.now() - lastEnd < 450) return;
  app.scene = 'newport'; app.wave = await (await fetch(QUICK[rides++ % QUICK.length])).json();
  start(null);
}

const canvas = $('game');
const input = new TouchInput();
const freeInput = new FreeInput();
const inputRef = { current: freeInput };
const surfer = { skill: 5, speed: 5, style: 5 };
let scheme = params.get('scheme') === 'timed' ? 'timed' : 'free';   // 'free' = lean + swipe, 'timed' = hold-aim-release
const side = new Renderer(canvas), ots = new PixelOTS(canvas);
let camera = params.get('cam') === 'side' ? 'side' : 'ots';   // free-carve view: over-the-shoulder pixel art, or the old side view
let renderer = side;
const pickRenderer = sim => { const r = sim.kind === 'free' && camera === 'ots' ? ots : side; r.opts = side.opts; if (r !== renderer) { renderer = r; r.resize(); } return r; };
const settings = { controlMode: 'A', trackGenerosity: 100 };
const app = { content: null, wave: null, sim: null, scene: 'newport', running: false, inputs: [], prevIn: [0, 0],
  acc: 0, last: 0, prev: null, hitStop: 0, timeScale: 1, source: null, replay: null, lastReplay: null };

function snap(st) { return { s: st.s, h: st.h, z: st.z, foam: st.foam, rot: st.rot }; }

async function loadScene(scene) {
  app.scene = scene;
  const url = params.get('wave') || WAVES[scene];
  app.wave = await (await fetch(url)).json();
}

function start(source) {
  // source: null = player, function = bot or replay input
  const free = scheme === 'free' && !source;
  app.sim = free ? createFree(app.content, app.wave, { surfer: Object.assign({}, surfer), loadout: { turn: loadout.turn.slice() } }) : createSim(app.content, app.wave, { settings: Object.assign({}, settings) });
  inputRef.current = free ? freeInput : input; freeInput.width = window.innerWidth; freeInput.releaseAll();
  app.inputs = []; app.prevIn = [0, 0]; app.acc = 0; app.hitStop = 0; app.source = source || null;
  pickRenderer(app.sim);
  app.prev = snap(app.sim.st); app.running = true; app.replay = null;
  input.mode = settings.controlMode; input.releaseAll();
  renderer.reset(app.sim);
  $('overlay').classList.add('hidden');
}

function tickFree() {
  const sim = app.sim, inp = freeInput.sample();
  if (inp.lean || inp.tap || inp.swipe || inp.drag || inp.hold) app.inputs.push([sim.st.tick, inp.lean, inp.tap, inp.swipe, inp.drag, inp.hold]);
  app.prev = snap(sim.st);
  const ev = stepFree(sim, inp);
  if (ev.length) {
    renderer.onEvents(ev, sim);
    if (!renderer.opts.reduced && ev.some(e => e.type === 'trick_hit' && e.tier === 2)) app.hitStop = 50;
    if (window.__surfLog) window.__surfLog.push(...ev);
  }
  if (sim.st.mode === MODE.DONE) finish();
}

function tick() {
  if (app.sim.kind === 'free') return tickFree();
  const sim = app.sim, t = sim.st.tick;
  const human = input.sample();
  const inp = app.source ? app.source(t, sim) : human;
  const d = inp.down ? 1 : 0, a = Math.max(-127, Math.min(127, inp.aim | 0));
  if (d !== app.prevIn[0] || a !== app.prevIn[1]) { app.inputs.push([t, d, a]); app.prevIn = [d, a]; }
  app.prev = snap(sim.st);
  const ev = step(sim, { down: d, aim: a });
  if (ev.length) {
    renderer.onEvents(ev, sim);
    // Hit-stop is presentation: it pauses the tick clock, it never changes what a tick does.
    if (!renderer.opts.reduced && ev.some(e => e.type === 'maneuver_grade' && e.grade === 'perfect')) app.hitStop = 50;
    if (window.__surfLog) window.__surfLog.push(...ev);
  }
  if (sim.st.mode === MODE.DONE) finish();
}

function finish() {
  app.running = false;
  const sim = app.sim, free = sim.kind === 'free';
  app.replay = free ? null : makeReplay(app.content, sim, app.inputs);
  const d = free ? derivedFree(sim) : derived(sim);
  const good = d.outcome === 'completed' || d.outcome === 'closeout';
  const isBest = !app.source && d.score > best;
  if (isBest) { best = d.score; setBest(best); }
  lastEnd = performance.now();
  $('title').textContent = good ? 'RIDE COMPLETE' : d.outcome === 'foam' ? 'CAUGHT INSIDE' : d.outcome === 'fall_lip' ? 'OVER THE TOP' : 'WIPEOUT';
  $('sub').textContent = `${(d.score / 1000).toFixed(1)} points` + (isBest && d.score > 0 ? '  ·  NEW BEST' : '');
  $('best').textContent = `best ${(best / 1000).toFixed(1)}  ·  ${free ? sim.st.nTricks + ' tricks' : sim.st.nMoves + ' moves'}`;
  $('go').textContent = 'TAP TO GO AGAIN';
  $('replayRow').classList.toggle('hidden', free);
  $('verify').textContent = '';
  setTimeout(() => $('overlay').classList.remove('hidden'), 500);
}

function frame(now) {
  requestAnimationFrame(frame);
  const dtMs = Math.min(100, now - (app.last || now)); app.last = now;
  if (!app.sim) return;
  if (app.running) {
    if (app.hitStop > 0) app.hitStop -= dtMs;
    else {
      app.acc += dtMs * app.timeScale;
      let n = 0;
      while (app.acc >= TICK_MS && app.running && n < 5) { tick(); app.acc -= TICK_MS; n++; if (app.hitStop > 0) break; }
      if (n === 5) app.acc = 0;
    }
  }
  const st = app.sim.st, p = app.prev, k = app.running && app.hitStop <= 0 ? Math.min(1, app.acc / TICK_MS) : 1;
  const L = (a, b) => a + (b - a) * k;
  renderer.draw(app.sim, app.content, { s: L(p.s, st.s) / 65536, h: L(p.h, st.h), z: L(p.z, st.z) / 65536, foam: L(p.foam, st.foam) / 65536, rot: L(p.rot, st.rot) }, dtMs / 1000);
}

function restart() { if (app.wave) { lastEnd = 0; start(null); } }

async function boot() {
  app.content = await fetchContent('../data/');
  loadout.turn = app.content.free.loadout.turn.slice();
  await loadScene(['tube', 'big'].includes(params.get('scene')) ? params.get('scene') : 'newport');
  app.sim = scheme === 'free' ? createFree(app.content, app.wave, { loadout }) : createSim(app.content, app.wave, { settings }); pickRenderer(app.sim); app.prev = snap(app.sim.st); renderer.reset(app.sim);
  bindInput(inputRef, canvas, e => {
    if (e.code === 'KeyR') restart();
    else if (e.code === 'KeyD') toggleDev();
    else if (e.code === 'KeyT') { renderer.opts.ring = !renderer.opts.ring; $('optRing').checked = renderer.opts.ring; }
  });
  window.addEventListener('resize', () => { renderer.resize(); inputRef.current.releaseAll(); freeInput.width = window.innerWidth; });
  for (const b of document.querySelectorAll('[data-scene]')) b.addEventListener('click', async () => { await loadScene(b.dataset.scene); start(null); });
  $('saveReplay').addEventListener('click', () => {
    const blob = new Blob([JSON.stringify(app.replay)], { type: 'application/json' });
    const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = `${app.replay.waveId}-${app.replay.checksum}.replay.json`; a.click();
  });
  $('watchReplay').addEventListener('click', () => { const r = app.replay; Object.assign(settings, r.settings); start(inputFnFromList(r.inputs)); });
  $('verifyReplay').addEventListener('click', () => {
    const v = verifyReplay(app.content, app.replay);
    $('verify').textContent = v.ok ? `replay verified: checksum ${v.checksum}` : `replay FAILED: ${v.reason}`;
  });
  const HOW = {
    free: [['Hold \u2190 / \u2192', 'rip side to side: left climbs the wave, right drops back down'], ['Double-tap \u2192', 'top turn. Start it about two thirds up. You are put back in the slot after.'], ['...and hold \u2192', 'drags the turn out, down and around. Needs room.'], ['Double-tap \u2190', 'carve back up the face'], ['Double-tap \u2191', 'air, right off the lip'], ['Hold \u2193', 'hand drag to slow down'], ['Run out of room', 'and you are in the white water, or off the back'], ['Touch', 'hold a side to lean, swipe for tricks, two fingers to drag']],
    timed: [['Tap', 'pump for speed'], ['Hold', 'load a turn, drag up or down to aim'], ['Release', 'as the ring closes on a section'], ['In the air', 'hold to spin, let go before you land'], ['In the tube', 'tap toward the mouth, hold to sit deeper'], ['Keyboard', 'Space is the thumb, Up/Down aim, R restarts']],
  };
  const showHow = () => { $('how').innerHTML = HOW[scheme].map(r => `<li><b>${r[0]}</b> ${r[1]}</li>`).join(''); $('optScheme').value = scheme; };
  showHow();
  // top-turn loadout: one animation per speed tier, listed with its time, distance and wave requirement
  const A = app.content.free.animations.turn, ft = mm => Math.round(mm / 304.8);
  ['SMALL', 'SOLID', 'MAX'].forEach((label, i) => {
    const sel = $('optTurn' + i);
    sel.innerHTML = A.map(a => `<option value="${a.id}">${a.name} · ${(a.durationMs / 1000).toFixed(2)} s · ${(a.distanceMm / 1000).toFixed(1)} m${a.minWaveHeightMm ? ' · needs ' + ft(a.minWaveHeightMm) + ' ft' : ''}</option>`).join('');
    sel.value = loadout.turn[i];
    sel.addEventListener('change', e => { loadout.turn[i] = e.target.value; });
  });
  for (const k of ['skill', 'speed', 'style']) $('opt_' + k).addEventListener('input', e => { surfer[k] = +e.target.value; $('surferVal').textContent = `skill ${surfer.skill} · speed ${surfer.speed} · style ${surfer.style} (applies on restart)`; });
  $('optCam').value = camera; $('optCam').addEventListener('change', e => { camera = e.target.value; });
  $('optScheme').addEventListener('change', e => { scheme = e.target.value; showHow(); });
  // load in and play: any tap on the title (not on a button) or Space/Enter starts a ride
  if (best > 0) $('best').textContent = `best ${(best / 1000).toFixed(1)}`;
  $('overlay').addEventListener('click', e => { if (!e.target.closest('button, select, input, .devonly')) quickStart(); });
  window.addEventListener('keydown', e => { if ((e.code === 'Space' || e.code === 'Enter') && !$('overlay').classList.contains('hidden') && !e.repeat) { e.preventDefault(); quickStart(); } });
  // developer panel
  const toggleDev = () => { $('dev').classList.toggle('hidden'); $('devRow').classList.toggle('hidden', $('dev').classList.contains('hidden')); };
  if (params.get('dev') === '1') toggleDev();
  $('devLink').addEventListener('click', e => { e.stopPropagation(); toggleDev(); });
  $('optMode').addEventListener('change', e => { settings.controlMode = e.target.value; input.mode = e.target.value; });
  $('optGen').addEventListener('input', e => { settings.trackGenerosity = +e.target.value; $('genVal').textContent = e.target.value + '% (applies on restart)'; });
  $('optRing').addEventListener('change', e => { renderer.opts.ring = e.target.checked; });
  $('optDiag').addEventListener('change', e => { renderer.opts.diag = e.target.checked; });
  $('optReduced').addEventListener('change', e => { renderer.opts.reduced = e.target.checked; });
  $('optScale').addEventListener('input', e => { app.timeScale = +e.target.value / 100; $('scaleVal').textContent = e.target.value + '%'; });
  for (const b of document.querySelectorAll('[data-bot]')) b.addEventListener('click', () => start(makeBot(b.dataset.bot, 7)));
  $('devRestart').addEventListener('click', restart);
  $('loading').remove();
  // test hook: read-only access for automated browser checks
  window.__surf = { app, derived: () => app.sim.kind === 'free' ? derivedFree(app.sim) : derived(app.sim), checksum: () => hex8(app.sim.kind === 'free' ? checksumFree(app.sim) : checksum(app.sim)), setScheme: v => { scheme = v; }, start, makeBot, loadScene };
  requestAnimationFrame(frame);
}
boot().catch(e => { $('loading').textContent = 'Failed to load: ' + e.message; });
