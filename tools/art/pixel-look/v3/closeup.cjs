// close-up review: every frame of the given moves, cropped around the rider at 4x
const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch(); const pg = await b.newPage({ viewport: { width: 1280, height: 1000 } });
  const errs = []; pg.on('pageerror', e => errs.push(e.message));
  await pg.goto('file:///tmp/bl/v3/index.html'); await pg.waitForTimeout(1500); if (process.env.OLD) await pg.evaluate(() => window.__dbg.old(1));
  const c = await pg.$('#scr'); const out = [];
  for (const m of process.argv[2].split(',')) {
    await pg.evaluate(m => { window.__dbg.go(m, 0); }, m); await pg.waitForTimeout(80);
    const n = await pg.evaluate(m => window.__dbg.n(m), m);
    const step = Math.max(1, Math.ceil(n / (+process.argv[3] || 8)));
    for (let i = 0; i < n; i += step) {
      await pg.evaluate(([m, i]) => window.__dbg.go(m, i), [m, i]); await pg.waitForTimeout(70);
      const px = await pg.evaluate(() => window.__rpx);
      const f = `/tmp/bl/c_${out.length}.png`; await c.screenshot({ path: f }); out.push([f, px[0], px[1], m]);
    }
  }
  require('fs').writeFileSync('/tmp/bl/closeup.json', JSON.stringify(out));
  console.log('errors', errs.slice(0, 3), 'frames', out.length); await b.close();
})();
