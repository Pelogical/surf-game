// probe: node probe2.cjs '<hash>' secs [shotEvery]
const { chromium } = require('playwright');
(async () => {
  const [hash, secs, shots] = [process.argv[2], +(process.argv[3] || 12), +(process.argv[4] || 0)];
  const b = await chromium.launch(); const pg = await b.newPage({ viewport: { width: 390, height: 844 } });
  const errs = []; pg.on('pageerror', e => errs.push(e.message)); pg.on('console', m => { if (m.type() === 'error') errs.push(m.text()); });
  await pg.goto(`file://${require("path").resolve(__dirname, "index.html")}#rec=1&${hash}`);
  const t0 = Date.now(); let k = 0, last = '';
  while (Date.now() - t0 < secs * 1000) {
    const r = await pg.evaluate(() => window.__dbg.rs());
    const key = r.step + r.cls + (r.wipe ? 'W' : '');
    if (key !== last) { console.log(((Date.now() - t0) / 1000).toFixed(1), r.move, '|', r.step, 's', r.s.toFixed(2), 'd', r.d.toFixed(1), 'v', r.v.toFixed(2), '|', r.cls, 'clr', r.clr.toFixed(2), 'head', (r.head||0).toFixed(2), 'dep', r.depth.toFixed(2), 'comp', r.comp.toFixed(2), 'camT', r.tube.toFixed(2), r.hollow ? 'H' : '', r.wipe ? 'WIPE ' + r.why : '', 'score', r.score.toFixed(1), r.toasts.join(',')); last = key; }
    if (shots && k % shots === 0) await pg.screenshot({ path: `/tmp/surf_p_${k / shots}.png` });
    k++; await pg.waitForTimeout(100);
  }
  console.log('errors', errs.slice(0, 5), 'fps', (await pg.evaluate(() => window.__frameN) / secs).toFixed(0));
  await b.close();
})();
