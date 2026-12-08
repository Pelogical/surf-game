// run a scenario in real time and log the physics, with a few screenshots
const { chromium } = require('playwright');
(async () => {
  const [scen, stance, dir, secs, shots] = [process.argv[2] || 'ride', process.argv[3] || 'regular', process.argv[4] || 'R', +(process.argv[5] || 12), +(process.argv[6] || 0)];
  const b = await chromium.launch(); const pg = await b.newPage({ viewport: { width: 390, height: 844 } });
  const errs = []; pg.on('pageerror', e => errs.push(e.message)); pg.on('console', m => { if (m.type() === 'error') errs.push(m.text()); else console.log('  [page]', m.text()); });
  await pg.goto(`file:///tmp/bl/v4/index.html#rec=1&scen=${scen}&stance=${stance}&dir=${dir}&debug=${process.env.DBG || 0}`);
  const t0 = Date.now(); let k = 0, lastStep = '';
  while (Date.now() - t0 < secs * 1000) {
    const r = await pg.evaluate(() => window.__dbg.rs());
    if (r.step !== lastStep) { console.log(((Date.now() - t0) / 1000).toFixed(1), r.move, '|', r.step, 's', r.s.toFixed(2), 'd', r.d.toFixed(1), 'phi', r.phi.toFixed(0), 'v', r.v.toFixed(2), r.air ? 'AIR' : '', 'tube', r.tube.toFixed(2), r.hollow ? 'H' : ''); lastStep = r.step; }
    if (shots && k % shots === 0) await pg.screenshot({ path: `/tmp/bl/p_${k / shots}.png` });
    k++; await pg.waitForTimeout(100);
  }
  console.log('errors', errs.slice(0, 5), 'fps-ish', await pg.evaluate(() => window.__frameN) / secs);
  await b.close();
})();
