// THE FILM — draws frame t as a pure function of t, from the events in score.js.
(function () {
  const U = globalThis.U, G = globalThis.G, S = globalThis.SCORE, Studio = globalThis.Studio, LOGO = globalThis.LOGO;
  const { ev } = S;
  const { clamp, lerp, ease } = U;
  const W = G.W, H = G.H;

  // ---------- the set (designed on the 1080 x 1920 frame) ----------
  const TV = { x: 80, y: 570, w: 920, h: 1010, r: 54 }; // a tall portable set: screen on top, controls below
  const SC = { x: 160, y: 650, w: 760, h: 570, r: 70 }; // the glass, 4:3
  const cx = SC.x + SC.w / 2, cy = SC.y + SC.h / 2;
  const rr = (ctx, x, y, w, h, r) => { ctx.beginPath(); ctx.roundRect(x, y, w, h, r); };

  // ---------- what the tube is showing ----------
  const CH = [[ev.on, 'static'], [ev.ch2, 'bars'], [ev.ch3, 'scramble'], [ev.black, 'black']];
  const chanAt = (t) => { let c = null; for (const k of CH) if (t >= k[0]) c = k; return c; };
  // how lit each part of the mark is (0 = dark): pulses vary in strength, the last one stays
  const tube = (list, t, seed) => { for (let i = 0; i < list.length; i++) { const [a, d] = list[i]; if (t >= a && t < a + d) return d === Infinity || i === 0 ? 1 : 0.45 + 0.3 * U.hash(i, seed); if (i === 0 && t >= a + d && t < a + d + 2 / S.FPS) return 0.5; } return 0; }; // the first strike dies away over two frames
  const mainOn = (t) => tube(S.flicker.main, t, 3), o2On = (t) => tube(S.flicker.o2, t, 5);
  const pulse = (list, t) => list.findIndex(([a, d]) => t >= a && t < a + d);
  const creator = (t) => { const i = pulse(S.flicker.main, t); return i >= 0 && i < S.flicker.creator; }; // "Creator" before it settles on "Created"
  // bloom: rises into the brightest frame, then settles to a steady glow
  const strike = (t) => { const [a, d] = S.flicker.main[0]; return t >= a && t < a + d ? 0.45 : 0; }; // the tube's first strike throws the most light
  const bloom = (t) => t < ev.anim ? 0 : Math.max(0.24 * mainOn(t) + 0.08 * o2On(t) + strike(t), t >= ev.shine ? 0.3 + 0.7 * Math.exp(-(t - ev.shine) * 4.5) : 0);
  // how much light the screen throws into the room, and its colour
  function light(t) {
    const c = chanAt(t); if (!c) return { a: 0, rgb: [150, 200, 255] };
    const fl = 0.85 + 0.15 * U.hash(Math.round(t * 30), 7);
    if (c[1] === 'static') return { a: 0.55 * fl, rgb: [190, 205, 255] };
    if (c[1] === 'bars') return { a: 0.6, rgb: [215, 225, 215] };
    if (c[1] === 'scramble') return { a: 0.5 * fl, rgb: [210, 190, 255] };
    const eerie = 0.16 + 0.03 * Math.sin(t * 5.3) + 0.02 * U.noise1(t * 9, 3); // the dead channel still hums with light
    const b = bloom(t);
    return { a: eerie + 0.95 * b, rgb: [lerp(110, 240, b), lerp(255, 250, b), lerp(205, 255, b)] };
  }

  let noiseCv, barsCv, logoPath, mainPath, o2Path, edPath, orPath, polys;
  function build() {
    noiseCv = G.makeCanvas(300, 225);
    barsCv = G.makeCanvas(SC.w, SC.h);
    const b = barsCv.getContext('2d'), bw = SC.w / 7;
    ['#c8c8c8', '#f2f24a', '#7de8e4', '#8ef060', '#e14fe8', '#ee4a3a', '#1a1ae0'].forEach((c, i) => { b.fillStyle = c; b.fillRect(i * bw - 1, 0, bw + 2, SC.h * 0.68); });
    ['#1a1ae0', '#2a2418', '#e14fe8', '#2a2418', '#7de8e4', '#2a2418', '#c8c8c8'].forEach((c, i) => { b.fillStyle = c; b.fillRect(i * bw - 1, SC.h * 0.68, bw + 2, SC.h * 0.09); });
    [['#2b4a52', 0, .16], ['#f4f4e4', .16, .2], ['#4a1a8c', .36, .2], ['#2a2418', .56, .2], ['#1c1812', .76, .06], ['#2a2418', .82, .18]].forEach(([c, x, w]) => { b.fillStyle = c; b.fillRect(x * SC.w, SC.h * 0.77, w * SC.w + 1, SC.h * 0.23); });
    // the mark: scaled to sit in the middle of the glass
    const k = (SC.w * 0.88) / LOGO.w, ox = cx - (LOGO.w * k) / 2, oy = cy - (LOGO.h * k) / 2;
    logoPath = new Path2D(); mainPath = new Path2D(); o2Path = new Path2D(); edPath = new Path2D(); orPath = new Path2D();
    for (const q of LOGO.polys) {
      const pts = q.pts.map(([x, y]) => [ox + x * k, oy + y * k]);
      const own = q.g === 'o2' ? o2Path : q.g === 'ed' ? edPath : q.g === 'or' ? orPath : mainPath;
      for (const P of q.g === 'or' ? [own] : [logoPath, own]) { P.moveTo(pts[0][0], pts[0][1]); for (const p of pts.slice(1)) P.lineTo(p[0], p[1]); P.closePath(); }
    }
    polys = { L: ox, R: ox + LOGO.w * k };
  }

  function drawNoise(ctx, t, alpha) {
    const n = noiseCv.getContext('2d'), img = n.createImageData(300, 225), d = new Uint32Array(img.data.buffer), r = U.mulberry32(Math.round(t * 30) * 7919 + 1);
    for (let i = 0; i < d.length; i++) { const v = (r() * 235) | 0; d[i] = 0xff000000 | (v << 16) | (v << 8) | v; }
    n.putImageData(img, 0, 0);
    ctx.save(); ctx.globalAlpha = alpha; ctx.imageSmoothingEnabled = true; ctx.drawImage(noiseCv, SC.x, SC.y, SC.w, SC.h); ctx.restore();
  }

  function glowFill(ctx, path, level, b) {
    if (level <= 0) return;
    ctx.save();
    ctx.shadowColor = `rgba(215,255,245,${0.55 + 0.45 * b})`; ctx.shadowBlur = 12 + 50 * b;
    ctx.fillStyle = `rgba(255,255,255,${level})`; ctx.fill(path, 'evenodd');
    ctx.globalCompositeOperation = 'lighter'; ctx.shadowBlur = 30 + 80 * b; ctx.shadowColor = `rgba(190,255,235,${0.6 * level})`;
    ctx.globalAlpha = 0.35 + 0.4 * b; ctx.fill(path, 'evenodd');
    ctx.restore();
  }

  function mark(ctx, t) {
    const b = bloom(t);
    glowFill(ctx, mainPath, mainOn(t), b);   // "Creat" and "Go d"
    glowFill(ctx, creator(t) ? orPath : edPath, mainOn(t), b); // "or" on the first flickers, then "ed"
    glowFill(ctx, o2Path, o2On(t), b);       // the O that catches last
    // a band of light crosses the finished mark
    const s = clamp((t - ev.shine + 0.1) / 0.9);
    if (s > 0 && s < 1) {
      ctx.save(); ctx.clip(logoPath, 'evenodd');
      const x = lerp(polys.L - 120, polys.R + 120, s), g = ctx.createLinearGradient(x - 70, 0, x + 70, 0);
      g.addColorStop(0, 'rgba(160,255,230,0)'); g.addColorStop(0.5, 'rgba(170,255,235,0.6)'); g.addColorStop(1, 'rgba(160,255,230,0)');
      ctx.fillStyle = g; ctx.transform(1, 0, -0.35, 1, 0.35 * cy, 0); ctx.fillRect(SC.x - 200, SC.y, SC.w + 400, SC.h); ctx.restore();
    }
    // the flare as the last O catches
    const f = t >= ev.shine ? Math.exp(-(t - ev.shine) * 3.2) : 0;
    if (f > 0.02) {
      ctx.save(); ctx.globalCompositeOperation = 'lighter';
      const g = ctx.createRadialGradient(cx, cy, 0, cx, cy, SC.w * 0.62);
      g.addColorStop(0, `rgba(255,255,255,${0.55 * f})`); g.addColorStop(1, 'rgba(200,255,240,0)');
      ctx.fillStyle = g; ctx.fillRect(SC.x, SC.y, SC.w, SC.h);
      const g2 = ctx.createLinearGradient(SC.x, 0, SC.x + SC.w, 0);
      g2.addColorStop(0, 'rgba(255,255,255,0)'); g2.addColorStop(0.5, `rgba(255,255,255,${0.7 * f})`); g2.addColorStop(1, 'rgba(255,255,255,0)');
      ctx.fillStyle = g2; ctx.fillRect(SC.x, cy - 3 - 5 * f, SC.w, 6 + 10 * f);
      ctx.restore();
    }
  }

  function screen(ctx, t) {
    const c = chanAt(t);
    ctx.save(); rr(ctx, SC.x, SC.y, SC.w, SC.h, SC.r); ctx.clip();
    ctx.fillStyle = '#030405'; ctx.fillRect(SC.x, SC.y, SC.w, SC.h);
    if (c) {
      const since = t - c[0], j = c[1] === 'black' ? 0 : 1 - clamp(since / 0.1); // the jolt of a channel change
      ctx.save();
      if (j > 0) { ctx.translate(0, cy); ctx.scale(1, 1 - 0.1 * j); ctx.translate(0, -cy - 46 * j); }
      if (c[1] === 'static') drawNoise(ctx, t, 1);
      if (c[1] === 'bars') {
        ctx.drawImage(barsCv, SC.x, SC.y);
        drawNoise(ctx, t, 0.1);
        const hy = SC.y + ((since * 520) % (SC.h + 160)) - 120, g = ctx.createLinearGradient(0, hy, 0, hy + 120);
        g.addColorStop(0, 'rgba(0,0,0,0)'); g.addColorStop(0.5, 'rgba(0,0,0,0.35)'); g.addColorStop(1, 'rgba(0,0,0,0)'); ctx.fillStyle = g; ctx.fillRect(SC.x, hy, SC.w, 120);
      }
      if (c[1] === 'scramble') {
        const f = Math.round(t * 30), roll = (since * 900) % SC.h, rows = 30, rh = SC.h / rows;
        for (let i = 0; i < rows; i++) {
          const dx = (U.hash(i, f, 1) - 0.5) * 70 + 90 * Math.sin(i * 0.5 + t * 23), sy = (i * rh + roll) % SC.h;
          ctx.drawImage(barsCv, 0, sy, SC.w, rh, SC.x + dx, SC.y + i * rh, SC.w, rh + 1);
          ctx.drawImage(barsCv, 0, sy, SC.w, rh, SC.x + dx - SC.w, SC.y + i * rh, SC.w, rh + 1);
        }
        drawNoise(ctx, t, 0.45);
      }
      if (c[1] === 'black') {
        const g = ctx.createRadialGradient(cx, cy, 0, cx, cy, SC.w * 0.7); // a dead channel is never quite black
        g.addColorStop(0, `rgba(40,110,90,${0.16 + 0.04 * Math.sin(t * 5.3)})`); g.addColorStop(1, 'rgba(10,30,26,0)');
        ctx.fillStyle = g; ctx.fillRect(SC.x, SC.y, SC.w, SC.h);
        if (t >= ev.anim) mark(ctx, t);
      }
      ctx.restore();
      if (j > 0) { ctx.fillStyle = `rgba(255,255,255,${0.5 * j})`; ctx.fillRect(SC.x, SC.y, SC.w, SC.h); ctx.fillStyle = `rgba(255,255,255,${j})`; ctx.fillRect(SC.x, SC.y + SC.h * (0.25 + 0.5 * j), SC.w, 10); }
      // power-on: the picture opens from a line
      const o = clamp((t - ev.on) / 0.12);
      if (o < 1) { const hh = SC.h * (1 - ease.outCubic(o)) / 2; ctx.fillStyle = '#030405'; ctx.fillRect(SC.x, SC.y, SC.w, hh); ctx.fillRect(SC.x, SC.y + SC.h - hh, SC.w, hh); }
    }
    // the tube: scan lines, dark corners, a curve of reflected room light
    ctx.fillStyle = 'rgba(0,0,0,0.16)'; for (let y = SC.y; y < SC.y + SC.h; y += 4) ctx.fillRect(SC.x, y, SC.w, 1.5);
    const v = ctx.createRadialGradient(cx, cy, SC.h * 0.3, cx, cy, SC.w * 0.72); v.addColorStop(0, 'rgba(0,0,0,0)'); v.addColorStop(1, 'rgba(0,0,0,0.6)'); ctx.fillStyle = v; ctx.fillRect(SC.x, SC.y, SC.w, SC.h);
    const gl = ctx.createLinearGradient(SC.x, SC.y, SC.x + SC.w * 0.6, SC.y + SC.h * 0.7); gl.addColorStop(0, 'rgba(255,255,255,0.07)'); gl.addColorStop(0.35, 'rgba(255,255,255,0)'); ctx.fillStyle = gl; ctx.fillRect(SC.x, SC.y, SC.w, SC.h);
    ctx.restore();
  }

  const label = (ctx, str, x, y, size, color, align = 'center', sp = 2) => { ctx.save(); ctx.font = `700 ${size}px Inter, sans-serif`; ctx.fillStyle = color; ctx.textAlign = align; ctx.textBaseline = 'middle'; try { ctx.letterSpacing = sp + 'px'; } catch (e) {} ctx.fillText(str, x, y); ctx.restore(); };
  const screw = (ctx, x, y, a) => { ctx.fillStyle = '#2a2826'; ctx.beginPath(); ctx.arc(x, y, 9, 0, 7); ctx.fill(); ctx.fillStyle = '#8a857a'; ctx.beginPath(); ctx.arc(x, y, 7, 0, 7); ctx.fill(); ctx.save(); ctx.translate(x, y); ctx.rotate(a); ctx.fillStyle = '#2f2c28'; ctx.fillRect(-6, -1.2, 12, 2.4); ctx.restore(); };

  function antenna(ctx, col, La) {
    const bx = cx, by = TV.y - 4;
    const rods = [[bx - 26, by - 30, bx - 300, by - 330], [bx + 26, by - 30, bx + 250, by - 270]];
    for (const [x0, y0, x1, y1] of rods) {
      // three telescoping sections, thinner toward the tip
      [[0, 0.42, 11], [0.42, 0.74, 8], [0.74, 1, 5.5]].forEach(([a, b, w]) => {
        const ax = lerp(x0, x1, a), ay = lerp(y0, y1, a), ex = lerp(x0, x1, b), ey = lerp(y0, y1, b);
        ctx.lineCap = 'round'; ctx.strokeStyle = '#3b3a38'; ctx.lineWidth = w + 3; ctx.beginPath(); ctx.moveTo(ax, ay); ctx.lineTo(ex, ey); ctx.stroke();
        const g = ctx.createLinearGradient(ax, ay, ax + 10, ay - 8); g.addColorStop(0, '#8c8a86'); g.addColorStop(1, '#d9d7d2');
        ctx.strokeStyle = g; ctx.lineWidth = w; ctx.beginPath(); ctx.moveTo(ax, ay); ctx.lineTo(ex, ey); ctx.stroke();
      });
      ctx.fillStyle = '#3b3a38'; ctx.beginPath(); ctx.arc(x1, y1, 13, 0, 7); ctx.fill();
      const bg = ctx.createRadialGradient(x1 - 4, y1 - 4, 1, x1, y1, 11); bg.addColorStop(0, '#f1efe9'); bg.addColorStop(1, '#8f8c86'); ctx.fillStyle = bg; ctx.beginPath(); ctx.arc(x1, y1, 10.5, 0, 7); ctx.fill();
      // the tube's light catches the rods
      ctx.save(); ctx.globalCompositeOperation = 'lighter'; ctx.strokeStyle = col(0.25 * La); ctx.lineWidth = 3; ctx.beginPath(); ctx.moveTo(x0, y0); ctx.lineTo(x1, y1); ctx.stroke(); ctx.restore();
    }
    // swivel base
    ctx.fillStyle = '#23211f'; rr(ctx, bx - 78, by - 44, 156, 50, [26, 26, 6, 6]); ctx.fill();
    const dg = ctx.createLinearGradient(0, by - 44, 0, by); dg.addColorStop(0, '#6c675f'); dg.addColorStop(1, '#3a3733'); ctx.fillStyle = dg; rr(ctx, bx - 72, by - 40, 144, 42, [22, 22, 4, 4]); ctx.fill();
    for (const dx of [-26, 26]) { ctx.fillStyle = '#1b1a18'; ctx.beginPath(); ctx.arc(bx + dx, by - 26, 13, 0, 7); ctx.fill(); ctx.fillStyle = '#a7a39a'; ctx.beginPath(); ctx.arc(bx + dx, by - 26, 7, 0, 7); ctx.fill(); }
  }

  function knob(ctx, x, y, R, rot, ticks, nums) {
    ctx.fillStyle = '#161514'; ctx.beginPath(); ctx.arc(x, y, R + 30, 0, 7); ctx.fill();
    ctx.strokeStyle = '#9a9588'; ctx.lineWidth = 4; ctx.beginPath(); ctx.arc(x, y, R + 24, 0, 7); ctx.stroke();
    for (let i = 0; i < ticks; i++) {
      const a = -Math.PI / 2 + (i / ticks) * Math.PI * 2, big = i % (ticks / (nums || 1)) === 0;
      ctx.strokeStyle = big ? '#d8d3c4' : '#77736a'; ctx.lineWidth = big ? 3 : 2; ctx.beginPath();
      ctx.moveTo(x + Math.cos(a) * (R + 8), y + Math.sin(a) * (R + 8)); ctx.lineTo(x + Math.cos(a) * (R + (big ? 20 : 16)), y + Math.sin(a) * (R + (big ? 20 : 16))); ctx.stroke();
    }
    // knurled skirt, then the chrome cap and grip bar
    ctx.fillStyle = '#2b2927'; ctx.beginPath(); ctx.arc(x, y, R + 4, 0, 7); ctx.fill();
    for (let i = 0; i < 36; i++) { const a = (i / 36) * Math.PI * 2 + rot; ctx.strokeStyle = 'rgba(255,255,255,0.13)'; ctx.lineWidth = 2; ctx.beginPath(); ctx.moveTo(x + Math.cos(a) * (R - 6), y + Math.sin(a) * (R - 6)); ctx.lineTo(x + Math.cos(a) * (R + 3), y + Math.sin(a) * (R + 3)); ctx.stroke(); }
    const g = ctx.createRadialGradient(x - R * 0.3, y - R * 0.35, 3, x, y, R * 0.8); g.addColorStop(0, '#f0ede4'); g.addColorStop(0.6, '#8d897f'); g.addColorStop(1, '#4b4843'); ctx.fillStyle = g; ctx.beginPath(); ctx.arc(x, y, R * 0.76, 0, 7); ctx.fill();
    ctx.save(); ctx.translate(x, y); ctx.rotate(rot);
    ctx.fillStyle = '#1f1d1b'; rr(ctx, -11, -R * 0.86, 22, R * 1.72, 10); ctx.fill();
    ctx.fillStyle = '#e8e2cf'; rr(ctx, -3, -R * 0.8, 6, R * 0.34, 3); ctx.fill(); ctx.restore();
  }

  function set(ctx, t) {
    const L = light(t), col = (a) => `rgba(${L.rgb.map(Math.round).join(',')},${a})`;
    // the room
    ctx.fillStyle = '#040405'; ctx.fillRect(0, 0, W, H);
    const amb = ctx.createRadialGradient(cx, cy, 80, cx, cy, 1350);
    amb.addColorStop(0, col(0.42 * L.a)); amb.addColorStop(0.45, col(0.12 * L.a)); amb.addColorStop(1, col(0));
    ctx.fillStyle = amb; ctx.fillRect(0, 0, W, H);
    // the table edge and the light that falls on it
    const ty = TV.y + TV.h + 34;
    const tg = ctx.createLinearGradient(0, ty, 0, ty + 300); tg.addColorStop(0, '#0f0e0d'); tg.addColorStop(1, '#040404'); ctx.fillStyle = tg; ctx.fillRect(0, ty, W, H - ty);
    ctx.fillStyle = 'rgba(255,255,255,0.05)'; ctx.fillRect(0, ty, W, 2);
    ctx.save(); ctx.translate(cx, ty + 24); ctx.scale(1, 0.16);
    const sp = ctx.createRadialGradient(0, 0, 0, 0, 0, 640); sp.addColorStop(0, col(0.55 * L.a)); sp.addColorStop(1, col(0)); ctx.fillStyle = sp; ctx.fillRect(-700, -10, 1400, 900); ctx.restore();
    antenna(ctx, col, L.a);
    // feet
    for (const fx of [TV.x + 90, TV.x + TV.w - 190]) { ctx.fillStyle = '#1a1917'; rr(ctx, fx, TV.y + TV.h - 6, 100, 42, [0, 0, 12, 12]); ctx.fill(); }
    // the cabinet: cream shell, charcoal face
    ctx.fillStyle = '#8f8974'; rr(ctx, TV.x - 10, TV.y - 10, TV.w + 20, TV.h + 20, TV.r + 10); ctx.fill();
    const shell = ctx.createLinearGradient(0, TV.y, 0, TV.y + TV.h); shell.addColorStop(0, '#d2cbb2'); shell.addColorStop(1, '#a9a28b');
    ctx.fillStyle = shell; rr(ctx, TV.x - 6, TV.y - 6, TV.w + 12, TV.h + 12, TV.r + 6); ctx.fill();
    const body = ctx.createLinearGradient(0, TV.y, 0, TV.y + TV.h); body.addColorStop(0, '#5d5953'); body.addColorStop(0.6, '#47443f'); body.addColorStop(1, '#37342f');
    ctx.fillStyle = body; rr(ctx, TV.x + 14, TV.y + 14, TV.w - 28, TV.h - 28, TV.r - 10); ctx.fill();
    ctx.strokeStyle = 'rgba(255,255,255,0.10)'; ctx.lineWidth = 2; rr(ctx, TV.x + 16, TV.y + 16, TV.w - 32, TV.h - 32, TV.r - 12); ctx.stroke();
    // top vents
    ctx.fillStyle = 'rgba(0,0,0,0.4)'; for (let x = cx - 150; x <= cx + 150; x += 20) { rr(ctx, x - 5, TV.y + 28, 10, 24, 5); ctx.fill(); }
    // the screen surround: stepped bezel with a chrome trim line
    ctx.fillStyle = '#242220'; rr(ctx, SC.x - 58, SC.y - 58, SC.w + 116, SC.h + 116, SC.r + 40); ctx.fill();
    ctx.strokeStyle = '#b5af98'; ctx.lineWidth = 5; rr(ctx, SC.x - 50, SC.y - 50, SC.w + 100, SC.h + 100, SC.r + 34); ctx.stroke();
    const bz = ctx.createLinearGradient(0, SC.y - 40, 0, SC.y + SC.h + 40); bz.addColorStop(0, '#0a0a0b'); bz.addColorStop(1, '#17171a');
    ctx.fillStyle = bz; rr(ctx, SC.x - 40, SC.y - 40, SC.w + 80, SC.h + 80, SC.r + 26); ctx.fill();
    ctx.strokeStyle = 'rgba(255,255,255,0.07)'; ctx.lineWidth = 3; rr(ctx, SC.x - 14, SC.y - 14, SC.w + 28, SC.h + 28, SC.r + 10); ctx.stroke();
    for (const [sx, sy, a] of [[TV.x + 44, TV.y + 44, 0.6], [TV.x + TV.w - 44, TV.y + 44, 2.1], [TV.x + 44, TV.y + TV.h - 44, 1.2], [TV.x + TV.w - 44, TV.y + TV.h - 44, 0.2]]) screw(ctx, sx, sy, a);

    // ---------- control panel ----------
    const py = SC.y + SC.h + 78, ph = TV.y + TV.h - 34 - py; // recessed panel
    ctx.fillStyle = '#1d1c1a'; rr(ctx, TV.x + 40, py, TV.w - 80, ph, 26); ctx.fill();
    const pg = ctx.createLinearGradient(0, py, 0, py + ph); pg.addColorStop(0, '#34322e'); pg.addColorStop(1, '#2a2825'); ctx.fillStyle = pg; rr(ctx, TV.x + 44, py + 4, TV.w - 88, ph - 8, 22); ctx.fill();
    const ky = py + ph / 2 + 2, kL = TV.x + 152, kR = TV.x + TV.w - 152;
    const turns = CH.filter((c) => t >= c[0]).length, last = chanAt(t), tw = last ? ease.outBack(clamp((t - last[0]) / 0.12), 2) : 1;
    knob(ctx, kL, ky, 62, -0.9 + 0.52 * (turns - 1 + tw), 24, 12);
    knob(ctx, kR, ky, 62, 0.7, 24, 4);
    label(ctx, 'CHANNEL', kL, py + 22, 15, '#a7a294'); label(ctx, 'VOLUME', kR, py + 22, 15, '#a7a294');
    [['5', -0.52], ['9', 0.52]].forEach(([n, a]) => label(ctx, n, kL + Math.cos(a) * 112, ky + Math.sin(a) * 104, 13, '#7d796f', 'center', 0));
    // speaker grille between the dials
    const gx0 = kL + 124, gx1 = kR - 124, gy0 = py + 36, gy1 = py + ph - 84;
    ctx.fillStyle = '#161514'; rr(ctx, gx0, gy0, gx1 - gx0, gy1 - gy0, 12); ctx.fill();
    for (let y = gy0 + 9; y < gy1 - 6; y += 11) { ctx.fillStyle = '#3d3a36'; rr(ctx, gx0 + 10, y, gx1 - gx0 - 20, 5, 2.5); ctx.fill(); ctx.fillStyle = 'rgba(255,255,255,0.06)'; ctx.fillRect(gx0 + 12, y, gx1 - gx0 - 24, 1); }
    // push buttons, slider, power lamp
    const by2 = py + ph - 46;
    ['VHF', 'UHF', 'AFT'].forEach((n, i) => { const bx = gx0 + 6 + i * 62; ctx.fillStyle = '#121110'; rr(ctx, bx, by2 - 15, 50, 30, 6); ctx.fill(); const g = ctx.createLinearGradient(0, by2 - 13, 0, by2 + 11); g.addColorStop(0, i === 0 ? '#e0d9c2' : '#bdb7a3'); g.addColorStop(1, '#8a8573'); ctx.fillStyle = g; rr(ctx, bx + 3, by2 - 13 + (i === 0 ? 3 : 0), 44, 22, 4); ctx.fill(); label(ctx, n, bx + 25, by2 + 27, 11, '#8d897d', 'center', 1); });
    const sx0 = gx1 - 150; ctx.fillStyle = '#121110'; rr(ctx, sx0, by2 - 5, 110, 10, 5); ctx.fill(); ctx.fillStyle = '#c9c3ae'; rr(ctx, sx0 + 62, by2 - 14, 18, 28, 4); ctx.fill(); label(ctx, 'TONE', sx0 + 55, by2 + 27, 11, '#8d897d', 'center', 1);
    const on = t >= ev.on; ctx.fillStyle = '#121110'; ctx.beginPath(); ctx.arc(gx1 - 12, by2, 11, 0, 7); ctx.fill();
    ctx.save(); if (on) { ctx.shadowColor = '#ff5a3c'; ctx.shadowBlur = 16; } ctx.fillStyle = on ? '#ff6a4a' : '#4a211a'; ctx.beginPath(); ctx.arc(gx1 - 12, by2, 6.5, 0, 7); ctx.fill(); ctx.restore();
    // badge plate under the glass
    const bw = 190, bgx = cx - bw / 2, bgy = SC.y + SC.h + 44;
    const pl = ctx.createLinearGradient(0, bgy, 0, bgy + 26); pl.addColorStop(0, '#d9d5c8'); pl.addColorStop(0.5, '#9c988c'); pl.addColorStop(1, '#c5c1b4'); ctx.fillStyle = pl; rr(ctx, bgx, bgy, bw, 26, 5); ctx.fill();
    label(ctx, 'SOLID STATE', cx, bgy + 14, 14, '#2b2926', 'center', 4);

    // the screen's light catching the cabinet
    ctx.save(); rr(ctx, TV.x - 6, TV.y - 6, TV.w + 12, TV.h + 12, TV.r + 6); ctx.clip(); ctx.globalCompositeOperation = 'lighter';
    const sh = ctx.createRadialGradient(cx, cy, SC.h * 0.5, cx, cy, 900); sh.addColorStop(0, col(0.32 * L.a)); sh.addColorStop(1, col(0)); ctx.fillStyle = sh; ctx.fillRect(TV.x - 6, TV.y - 6, TV.w + 12, TV.h + 12); ctx.restore();
    // the eerie halo hugging the glass
    if (L.a > 0.01) {
      ctx.save(); ctx.globalCompositeOperation = 'lighter';
      for (const [blur, a] of [[50, 0.9], [150, 0.6]]) { ctx.shadowColor = col(Math.min(1, a * L.a * 1.5)); ctx.shadowBlur = blur; ctx.fillStyle = col(0.25 * L.a); rr(ctx, SC.x, SC.y, SC.w, SC.h, SC.r); ctx.fill(); }
      ctx.restore();
    }
    screen(ctx, t);
  }

  Studio.film({
    init() { build(); },
    draw(ctx, t) {
      set(ctx, t);
      // the light spills past the set on the brightest frame
      const f = t >= ev.shine ? Math.exp(-(t - ev.shine) * 2.6) : 0;
      if (f > 0.02) { ctx.save(); ctx.globalCompositeOperation = 'lighter'; const g = ctx.createRadialGradient(cx, cy, 0, cx, cy, 1300); g.addColorStop(0, `rgba(235,255,250,${0.3 * f})`); g.addColorStop(1, 'rgba(200,255,240,0)'); ctx.fillStyle = g; ctx.fillRect(0, 0, W, H); ctx.restore(); }
      const out = clamp((t - ev.out) / (S.DURATION - ev.out - 0.02));
      if (out > 0) { ctx.fillStyle = `rgba(0,0,0,${out})`; ctx.fillRect(0, 0, W, H); }
    },
    fadeOut: 0,
    post: { paper: 0, vignette: 0.45, grain: 0.05 },
  });
})();
