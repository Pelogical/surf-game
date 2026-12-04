// Throwaway graybox renderer. Reads simulation state; never writes it.
// Presentation uses floats and Math.random freely — none of it feeds the sim.
import { MODE, GRADES, derived, planRelease } from '../sim/sim.js';
import { derivedFree } from '../sim/free.js';

const COL = {
  skyTop: '#f3d9b8', skyBot: '#f7efe2', sea: '#2c8f93', seaFar: '#57aaa6',
  faceLow: [72, 190, 178], faceHigh: [14, 78, 110], lip: '#eafff7', foam: '#f6fbf7', foamShade: '#cfe6e0',
  ink: '#10222b', board: '#ffd23f', body: '#10222b', accent: '#ff5d3a',
};
const GRADE_COL = { perfect: '#ffd23f', good: '#9be37c', ok: '#eafff7', off: '#ff8d7a', free: '#bfe3e0' };

const lerp = (a, b, t) => a + (b - a) * t;
const sstep = t => { t = t < 0 ? 0 : t > 1 ? 1 : t; return t * t * (3 - 2 * t); };

export class Renderer {
  constructor(canvas) {
    this.cv = canvas; this.ctx = canvas.getContext('2d');
    this.particles = []; this.pops = []; this.rings = [];
    this.camS = 0; this.zoom = 1; this.heading = 0; this.lastPos = null; this.shake = 0;
    this.opts = { ring: true, diag: false, reduced: false };
    this.resize();
  }
  resize() {
    const dpr = Math.min(2, window.devicePixelRatio || 1);
    this.W = this.cv.clientWidth; this.H = this.cv.clientHeight;
    this.cv.width = Math.round(this.W * dpr); this.cv.height = Math.round(this.H * dpr);
    this.ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  }
  reset(sim) {
    this.particles = []; this.pops = []; this.rings = [];
    this.camS = sim.st.s / 65536; this.lastPos = null; this.heading = 0; this.zoom = 1;
    this.typeLip = sim.cfg.sections.map(s => 1);
  }

  // ---- wave shape (presentation only; derived from the same WaveRecord the sim uses)
  lipFrac(sim, content, s, foam) {
    const secs = sim.wave.sections; const sm = s * 1000;
    let i = 0; while (i < secs.length - 1 && sm >= secs[i].startMm + secs[i].lengthMm) i++;
    const lipOf = k => content.sectionTypes.find(t => t.id === secs[k].type).lipQ10 / 1000;
    let f = lipOf(i);
    const toEnd = (secs[i].startMm + secs[i].lengthMm - sm) / 1000, toStart = (sm - secs[i].startMm) / 1000;
    if (toEnd < 4 && i < secs.length - 1) f = lerp(lipOf(i + 1), f, sstep(0.5 + toEnd / 8));
    if (toStart < 4 && i > 0) f = lerp(lipOf(i - 1), f, sstep(0.5 + toStart / 8));
    const d = s - secs[i].sweetMm / 1000;   // metres past the sweet spot
    const type = secs[i].type;
    if (type === 'bowl') f += 0.2 * Math.exp(-(d * d) / 30);
    else if (type === 'ramp') { if (d > -8 && d <= 0) f += 0.34 * sstep((d + 8) / 8); else if (d > 0 && d < 1.6) f += 0.34 * (1 - d / 1.6); }
    else if (type === 'crumble') f -= 0.12 * Math.exp(-(d * d) / 60);
    if (s < 0) f *= sstep(1 + s / 6);
    if (s < foam) f = lerp(f, 0.42 + 0.05 * Math.sin(s * 1.7), sstep((foam - s) / 2.5));
    return f;
  }

  draw(sim, content, view, dt) {
    const ctx = this.ctx, W = this.W, H = this.H, st = sim.st;
    const free = sim.kind === 'free';
    const d = free ? derivedFree(sim) : derived(sim);
    const s = view.s, foam = view.foam, hQ = view.h / 1024, z = view.z;
    const speedN = Math.min(1, d.speed / 80);
    // camera: consistent down-the-line follow with a speed lead; zooms out slightly when fast
    const targetZoom = 1 - 0.14 * speedN;
    this.zoom += (targetZoom - this.zoom) * Math.min(1, dt * 3);
    const big = Math.min(1, Math.max(0, (sim.wave.heightMm - 1400) / 3200));   // bigger waves fill more of the screen and dwarf the surfer
    const ppm = (W / (44 + 14 * big)) * this.zoom, sp = Math.max(10, H * 0.045 * (1 - 0.4 * big));   // sp: surfer scale in px per metre
    const camTarget = s + 3 + 4 * speedN;
    this.camS += (camTarget - this.camS) * Math.min(1, dt * 6);
    const shakeX = this.opts.reduced ? 0 : (Math.random() - 0.5) * this.shake, shakeY = this.opts.reduced ? 0 : (Math.random() - 0.5) * this.shake;
    this.shake *= 0.86;
    const X = sv => (sv - this.camS) * ppm + W * 0.5 + shakeX;
    const yBase = H * 0.8 + shakeY, faceH = H * (0.46 + 0.16 * big) * this.zoom;
    const lipY = sv => yBase - faceH * this.lipFrac(sim, content, sv, foam);
    const sL = this.camS - (W * 0.5) / ppm - 3, sR = this.camS + (W * 0.5) / ppm + 3;

    // sky and far sea
    const g = ctx.createLinearGradient(0, 0, 0, H * 0.5);
    g.addColorStop(0, COL.skyTop); g.addColorStop(1, COL.skyBot);
    ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
    ctx.fillStyle = COL.seaFar; ctx.fillRect(0, H * 0.36, W, H);
    // back of the wave (a darker band above the lip gives the crest thickness)
    ctx.fillStyle = '#1d6f7c'; ctx.beginPath(); ctx.moveTo(0, H);
    for (let sv = sL; sv <= sR; sv += 1) ctx.lineTo(X(sv), lipY(sv) - 7 - 5 * this.zoom);
    ctx.lineTo(W, H); ctx.closePath(); ctx.fill();

    // face: low-poly columns, three shaded bands each so the concave curve reads
    const colW = 2.5, j0 = Math.floor(sL / colW);
    for (let j = j0; j * colW < sR; j++) {
      const a = j * colW, b = a + colW;
      const ya = lipY(a), yb = lipY(b), xa = X(a), xb = X(b);
      const slope = (ya - yb) / (colW * ppm);
      const tint = ((j * 37) % 5) * 0.018 + slope * 0.25;
      for (let k = 0; k < 3; k++) {
        const t0 = k / 3, t1 = (k + 1) / 3;
        // band edges bow outward toward the trough: more face area low, steep near the lip
        const e0 = Math.pow(t0, 1.6), e1 = Math.pow(t1, 1.6);
        const mix = (k + 0.5) / 3 + tint;
        const c = COL.faceLow.map((v, q) => Math.round(lerp(v, COL.faceHigh[q], Math.max(0, Math.min(1, mix)))));
        ctx.fillStyle = `rgb(${c[0]},${c[1]},${c[2]})`;
        ctx.beginPath();
        ctx.moveTo(xa, lerp(yBase, ya, e0)); ctx.lineTo(xb + 0.6, lerp(yBase, yb, e0));
        ctx.lineTo(xb + 0.6, lerp(yBase, yb, e1)); ctx.lineTo(xa, lerp(yBase, ya, e1)); ctx.closePath(); ctx.fill();
      }
    }
    // speed streaks on the face: visible acceleration
    if (!this.opts.reduced) {
      ctx.strokeStyle = `rgba(234,255,247,${0.10 + 0.35 * speedN})`; ctx.lineWidth = 1.5;
      for (let k = 0; k < 7; k++) {
        const fy = 0.18 + k * 0.1, len = 2 + 9 * speedN;
        const sx0 = ((k * 13.7 - (st.tick * (0.05 + 0.25 * speedN))) % 40 + 40) % 40 + sL;
        ctx.beginPath(); ctx.moveTo(X(sx0), lerp(yBase, lipY(sx0), Math.pow(fy, 1.6))); ctx.lineTo(X(sx0 + len), lerp(yBase, lipY(sx0 + len), Math.pow(fy, 1.6))); ctx.stroke();
      }
    }
    // lip highlight
    ctx.strokeStyle = COL.lip; ctx.lineWidth = 3; ctx.lineJoin = 'round'; ctx.beginPath();
    for (let sv = Math.max(sL, foam); sv <= sR; sv += 0.5) { const x = X(sv), y = lipY(sv); if (sv === Math.max(sL, foam)) ctx.moveTo(x, y); else ctx.lineTo(x, y); }
    ctx.stroke();
    // section tells: feathering on crumble and closeout lips
    for (const sec of sim.wave.sections) {
      if (sec.type !== 'crumble' && sec.type !== 'closeout') continue;
      const a = sec.startMm / 1000, b = (sec.startMm + sec.lengthMm) / 1000;
      ctx.fillStyle = COL.foam;
      for (let sv = Math.max(a, foam, sL); sv < Math.min(b, sR); sv += sec.type === 'closeout' ? 1.2 : 2.2) {
        const r = 2.5 + 2.5 * Math.abs(Math.sin(sv * 2.3 + st.tick * 0.05));
        ctx.beginPath(); ctx.arc(X(sv), lipY(sv) + 1, r, 0, 7); ctx.fill();
      }
    }

    // whitewater behind the foam front
    if (foam > sL) {
      ctx.fillStyle = COL.foam; ctx.beginPath(); ctx.moveTo(X(sL), yBase + 4);
      for (let sv = sL; sv <= foam; sv += 0.8) ctx.lineTo(X(sv), lipY(sv) - 4 * Math.abs(Math.sin(sv * 1.9 + st.tick * 0.12)));
      ctx.lineTo(X(foam + 0.8), yBase - faceH * 0.18); ctx.lineTo(X(foam), yBase + 4); ctx.closePath(); ctx.fill();
      ctx.fillStyle = COL.foamShade;
      for (let sv = Math.max(sL, foam - 30); sv < foam; sv += 2.1) { ctx.beginPath(); ctx.arc(X(sv), yBase - faceH * (0.12 + 0.1 * Math.abs(Math.sin(sv * 3.1))), 5, 0, 7); ctx.fill(); }
      // the pitching curl right at the foam front
      const cx = X(foam + 0.4), cy = lipY(foam + 0.4);
      ctx.strokeStyle = COL.lip; ctx.lineWidth = 5; ctx.beginPath(); ctx.arc(cx, cy + faceH * 0.16, faceH * 0.16, -Math.PI / 2, 0.5); ctx.stroke();
    }

    // sweet-spot timing ring (optional)
    const plan = !free && (st.mode === MODE.RIDE || st.mode === MODE.MOVE) ? planRelease(sim, st.load || 1024, st.aim) : null;
    if (this.opts.ring) {
      sim.cfg.sections.forEach((sec, i) => {
        if (st.used[i]) return;
        const sv = sec.sweet / 65536; if (sv < sL || sv > sR || sv < foam) return;
        const x = X(sv), y = lipY(sv) + faceH * 0.08;
        ctx.strokeStyle = 'rgba(16,34,43,0.55)'; ctx.lineWidth = 2; ctx.beginPath(); ctx.arc(x, y, 9, 0, 7); ctx.stroke();
        if (plan && plan.sec === i) {
          const early = Math.max(0, -plan.err);
          ctx.strokeStyle = GRADE_COL[GRADES[plan.grade]]; ctx.lineWidth = 3;
          ctx.beginPath(); ctx.arc(x, y, 9 + early * 1.6, 0, 7); ctx.stroke();
        }
      });
    }

    // particles behind surfer
    this.stepParticles(ctx, dt, X, yBase);

    // surfer
    const lf = this.lipFrac(sim, content, s, foam);
    const px = X(s);
    const pyFace = lerp(yBase, yBase - faceH * lf, Math.min(1.12, hQ)) - z * sp * 1.5;
    if (this.lastPos) {
      const dx = px - this.lastPos.x + (this.camS - this.lastPos.cam) * ppm, dy = pyFace - this.lastPos.y;
      if (Math.abs(dx) + Math.abs(dy) > 0.2) { const a = Math.atan2(dy, dx); this.heading += (a - this.heading) * Math.min(1, dt * 14); }
    }
    this.lastPos = { x: px, y: pyFace, cam: this.camS };
    this.surferPos = { x: px, y: pyFace };
    const drawSurfer = () => {
      ctx.save(); ctx.translate(px, pyFace);
      const rot = free ? -(st.ang / 1024) * 6.2832 - (st.mode === MODE.AIR ? (view.rot / 10) * Math.PI / 180 : 0) : st.mode === MODE.AIR ? this.heading * 0.3 - (view.rot / 10) * Math.PI / 180 : Math.max(-1.1, Math.min(1.1, this.heading));
      ctx.rotate(rot);
      const crouch = st.mode === MODE.TUBE || st.inTube ? 0.55 : st.dragging ? 0.45 : free ? 0.82 : 1 - 0.45 * (st.load / 1024);
      ctx.fillStyle = COL.board; ctx.beginPath(); ctx.ellipse(0, 0, sp * 1.05, sp * 0.14, 0, 0, 7); ctx.fill();
      ctx.strokeStyle = COL.body; ctx.lineWidth = sp * 0.2; ctx.lineCap = 'round';
      ctx.beginPath(); ctx.moveTo(-sp * 0.3, -sp * 0.1); ctx.lineTo(-sp * 0.05, -sp * 0.7 * crouch); ctx.lineTo(sp * 0.3, -sp * 0.1); ctx.stroke();
      ctx.beginPath(); ctx.moveTo(-sp * 0.05, -sp * 0.7 * crouch); ctx.lineTo(sp * 0.1, -sp * 1.35 * crouch); ctx.stroke();
      ctx.fillStyle = COL.body; ctx.beginPath(); ctx.arc(sp * 0.14, -sp * 1.62 * crouch, sp * 0.22, 0, 7); ctx.fill();
      ctx.restore();
    };
    // shadow on the face while airborne
    if (z > 0.02) { ctx.fillStyle = 'rgba(16,34,43,0.25)'; ctx.beginPath(); ctx.ellipse(px, lerp(yBase, yBase - faceH * lf, 1), sp * 0.9, sp * 0.16, 0, 0, 7); ctx.fill(); }
    if (st.dragging && st.tick % 3 === 0) this.spray(s, 2, 90, Math.PI);   // hand-drag wake
    drawSurfer();

    // barrel: roof drawn over the surfer (semi-transparent) and a clear opening at the mouth
    if (d.barrelMm > 0) {
      const mouth = foam + d.barrelMm / 1000;
      ctx.fillStyle = 'rgba(20,96,120,0.62)'; ctx.beginPath();
      for (let sv = foam; sv <= mouth; sv += 0.5) ctx.lineTo(X(sv), lipY(sv) - 4);
      for (let sv = mouth; sv >= foam; sv -= 0.5) { const t = (sv - foam) / Math.max(0.1, mouth - foam); ctx.lineTo(X(sv), lerp(yBase, lipY(sv), 0.34 + 0.2 * (1 - t))); }
      ctx.closePath(); ctx.fill();
      const mx = X(mouth), top = lipY(mouth) - 4, bot = lerp(yBase, lipY(mouth), 0.3);
      ctx.fillStyle = '#0b3a4d'; ctx.beginPath(); ctx.ellipse(mx, (top + bot) / 2, ppm * 1.1, (bot - top) / 2, 0, 0, 7); ctx.fill();
      ctx.strokeStyle = COL.lip; ctx.lineWidth = 4; ctx.beginPath(); ctx.ellipse(mx, (top + bot) / 2, ppm * 1.1, (bot - top) / 2, 0, -Math.PI * 0.5, Math.PI * 0.5); ctx.stroke();
      if (st.mode === MODE.TUBE || st.inTube) { ctx.globalAlpha = 0.55; drawSurfer(); ctx.globalAlpha = 1; }
    }

    // foreground water
    ctx.fillStyle = COL.sea; ctx.fillRect(0, yBase, W, H - yBase);
    ctx.strokeStyle = 'rgba(234,255,247,0.25)'; ctx.lineWidth = 1;
    for (let k = 0; k < 4; k++) { const y = yBase + 8 + k * k * 7; const off = ((this.camS * ppm * (1 + k * 0.3)) % 90); ctx.beginPath(); for (let x = -off; x < W; x += 90) { ctx.moveTo(x, y); ctx.lineTo(x + 34 + k * 8, y); } ctx.stroke(); }

    // aim arc while loading
    if (st.down && st.load > 0 && (st.mode === MODE.RIDE || st.mode === MODE.MOVE) && plan) {
      const apexH = Math.max(0.04, Math.min(1.15, (plan.move.apexH + st.aim * plan.move.apexAimH / 127) / 1024));
      const ax = px + ppm * 3.2, ay = lerp(yBase, lipY(s + 3.2), apexH);
      ctx.strokeStyle = COL.accent; ctx.lineWidth = 2.5; ctx.setLineDash([6, 6]);
      ctx.beginPath(); ctx.moveTo(px, pyFace); ctx.quadraticCurveTo(px + ppm * 1.8, pyFace + 6, ax, ay); ctx.stroke(); ctx.setLineDash([]);
      ctx.fillStyle = COL.accent; ctx.beginPath(); ctx.arc(ax, ay, 4 + 4 * st.load / 1024, 0, 7); ctx.fill();
      // load arc around the surfer
      ctx.strokeStyle = COL.board; ctx.lineWidth = 4; ctx.beginPath(); ctx.arc(px, pyFace - sp * 0.8, sp * 1.7, -Math.PI / 2, -Math.PI / 2 + 6.283 * st.load / 1024); ctx.stroke();
    }

    // landing rings and text pops
    for (const r of this.rings) { r.t += dt; ctx.strokeStyle = `rgba(234,255,247,${Math.max(0, 1 - r.t * 2.2)})`; ctx.lineWidth = 4; ctx.beginPath(); ctx.ellipse(X(r.s), r.y, r.t * 160 + 8, (r.t * 160 + 8) * 0.28, 0, 0, 7); ctx.stroke(); }
    this.rings = this.rings.filter(r => r.t < 0.5);
    ctx.textAlign = 'center'; ctx.font = `800 ${Math.round(H * 0.055)}px system-ui, sans-serif`;
    for (const p of this.pops) { p.t += dt; ctx.globalAlpha = Math.max(0, 1 - p.t / 1.1); ctx.fillStyle = COL.ink; ctx.fillText(p.text, X(p.s) + 2, p.y - p.t * 46 + 2); ctx.fillStyle = p.color; ctx.fillText(p.text, X(p.s), p.y - p.t * 46); }
    ctx.globalAlpha = 1; this.pops = this.pops.filter(p => p.t < 1.1);

    // minimal HUD: score and chain only
    ctx.textAlign = 'left'; ctx.fillStyle = COL.ink; ctx.font = `800 ${Math.round(H * 0.07)}px system-ui, sans-serif`;
    ctx.fillText((d.score / 1000).toFixed(1), 18, H * 0.11);
    if (d.chain > 1) { ctx.fillStyle = COL.accent; ctx.font = `800 ${Math.round(H * 0.05)}px system-ui, sans-serif`; ctx.fillText('x' + d.chain, 20, H * 0.18); }

    if (free) {   // speed meter with the trick-tier thresholds marked
      const bw = Math.min(260, W * 0.3), bx = 18, by = H - 26, f = Math.min(1, d.carryMmps / d.vCap);
      ctx.fillStyle = 'rgba(16,34,43,0.55)'; ctx.fillRect(bx, by, bw, 10);
      ctx.fillStyle = [COL.lip, COL.board, COL.accent][d.tier]; ctx.fillRect(bx, by, bw * f, 10);
      ctx.fillStyle = COL.ink; for (const t of d.tierSpeeds.slice(1)) ctx.fillRect(bx + bw * t / d.vCap - 1, by - 4, 3, 18);
      ctx.font = '700 12px system-ui, sans-serif'; ctx.fillStyle = COL.lip; ctx.fillText(['SMALL', 'SOLID', 'MAX'][d.tier], bx + bw + 8, by + 10);
    }
    if (this.opts.diag && !free) this.drawDiag(ctx, sim, d, plan);
  }

  drawDiag(ctx, sim, d, plan) {
    const st = sim.st, lines = [
      `tick ${d.tick}  mode ${Object.keys(MODE)[d.mode]}  move ${d.move || '-'}`,
      `s ${(d.sMm / 1000).toFixed(2)} m  foam ${(d.foamMm / 1000).toFixed(2)} m  gap ${((d.sMm - d.foamMm) / 1000).toFixed(2)} m`,
      `speed ${d.speed}  track ${(d.trackMmps / 1000).toFixed(2)} m/s  peel ${(d.peelMmps / 1000).toFixed(2)} m/s`,
      `h ${d.hQ10}  z ${d.zMm} mm  rot ${d.rotDdeg / 10} deg`,
      `load ${d.load}  aim ${d.aim}  chain ${d.chain}  score ${d.score}`,
      `barrel ${d.barrelMm} mm  depth ${d.tubeDepthMm} mm (${d.tubeDepthQ10}/1024)`,
      plan ? `if released: ${plan.move.id} sec ${plan.sec} err ${plan.err} ticks -> ${GRADES[plan.grade]}` : '',
      `settings ${JSON.stringify(sim.settings)}`,
    ];
    ctx.font = '12px ui-monospace, monospace'; ctx.textAlign = 'left';
    ctx.fillStyle = 'rgba(16,34,43,0.78)'; ctx.fillRect(this.W - 372, 8, 364, lines.length * 16 + 10);
    ctx.fillStyle = '#eafff7'; lines.forEach((l, i) => ctx.fillText(l, this.W - 364, 26 + i * 16));
  }

  stepParticles(ctx, dt, X, yBase) {
    ctx.fillStyle = COL.foam;
    for (const p of this.particles) {
      p.t += dt; p.x += p.vx * dt; p.y += p.vy * dt; p.vy += 520 * dt;
      ctx.globalAlpha = Math.max(0, 1 - p.t / p.life);
      ctx.beginPath(); ctx.arc(X(p.s) + p.x, p.y, p.r, 0, 7); ctx.fill();
    }
    ctx.globalAlpha = 1; this.particles = this.particles.filter(p => p.t < p.life && p.y < yBase + 30);
  }
  spray(sMetres, n, power, dir) {
    if (!this.surferPos) return;
    for (let i = 0; i < n; i++) {
      const a = dir + (Math.random() - 0.5) * 0.9, v = power * (0.5 + Math.random());
      this.particles.push({ s: sMetres, x: 0, y: this.surferPos.y, vx: Math.cos(a) * v, vy: Math.sin(a) * v, r: 2 + Math.random() * 3.5, t: 0, life: 0.5 + Math.random() * 0.4 });
    }
  }

  // Feedback from simulation events. Read-only with respect to the sim.
  onEvents(events, sim) {
    const s = sim.st.s / 65536, y = this.surferPos ? this.surferPos.y : this.H * 0.5;
    for (const e of events) {
      if (e.type === 'maneuver_grade') {
        const big = e.grade === 'perfect' ? 30 : e.grade === 'good' ? 20 : e.grade === 'off' ? 4 : 12;
        this.spray(s, big, 240 + big * 8, e.move === 'carve' ? -2.2 : -1.9);   // thrown up and back, opposite to travel
        if (e.grade !== 'free') this.pops.push({ s, y: y - 40, t: 0, text: e.grade === 'off' ? 'bog' : e.grade.toUpperCase(), color: GRADE_COL[e.grade] });
        if (e.grade === 'perfect') this.shake = 7;
      } else if (e.type === 'trick_hit') {
        this.spray(s, 14 + e.tier * 14, 260 + e.tier * 90, -2.0);
        this.pops.push({ s, y: y - 40, t: 0, text: e.name.toUpperCase(), color: [GRADE_COL.ok, GRADE_COL.good, GRADE_COL.perfect][e.tier] });
        if (e.tier === 2) this.shake = 8;
      } else if (e.type === 'trick_scored') {
        this.pops.push({ s, y: y - 78, t: 0.15, text: `+${(e.pointsMilli / 1000).toFixed(1)}`, color: '#eafff7' });
      } else if (e.type === 'animation_too_big') {
        this.pops.push({ s, y: y - 110, t: 0, text: 'wave too small for ' + e.name, color: GRADE_COL.free });
      } else if (e.type === 'fell') {
        this.pops.push({ s, y: y - 40, t: 0, text: 'WIPEOUT', color: GRADE_COL.off }); this.spray(s, 40, 320, -1.57); this.shake = 14;
      } else if (e.type === 'swipe_missed') {
        this.pops.push({ s, y: y - 40, t: 0.4, text: 'head up the face first', color: GRADE_COL.free });
      } else if (e.type === 'pump' || e.type === 'tube_pumped') {
        this.spray(s, 5, 120, -2.6);
      } else if (e.type === 'air_started') {
        this.spray(s, 22, 300, -1.7);
        if (e.name) this.pops.push({ s, y: y - 40, t: 0, text: e.name.toUpperCase(), color: [GRADE_COL.ok, GRADE_COL.good, GRADE_COL.perfect][e.tier] });
      } else if (e.type === 'air_landed') {
        this.rings.push({ s, y, t: 0 });
        this.spray(s, e.quality === 'clean' ? 18 : 34, 260, -1.57);
        if (sim.kind !== 'free') this.pops.push({ s, y: y - 50, t: 0, text: e.quality === 'clean' ? (e.spins > 0 ? `${e.spins * 360} CLEAN` : 'CLEAN') : e.quality.toUpperCase(), color: e.quality === 'clean' ? GRADE_COL.perfect : GRADE_COL.off });
        this.shake = e.quality === 'clean' ? 5 : 12;
      } else if (e.type === 'tube_entered') {
        this.pops.push({ s, y: y - 50, t: 0, text: 'BARRELED', color: GRADE_COL.good });
      } else if (e.type === 'tube_exited') {
        this.pops.push({ s, y: y - 50, t: 0, text: e.clean ? `+${(e.pointsMilli / 1000).toFixed(1)}` : 'CLIPPED', color: e.clean ? GRADE_COL.perfect : GRADE_COL.off });
        if (e.clean) this.spray(s, 30, 380, -0.3);
      } else if (e.type === 'maneuver_landed' && e.pointsMilli > 0 && e.move !== 'air') {
        this.pops.push({ s, y: y - 78, t: 0.15, text: `+${(e.pointsMilli / 1000).toFixed(1)}`, color: '#eafff7' });
      } else if (e.type === 'combo_hit') {
        this.pops.push({ s, y: y - 108, t: 0, text: 'COMBO', color: COL.accent });
      }
    }
  }
}
