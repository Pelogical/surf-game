const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch(); const pg = await b.newPage({ viewport: { width: 1280, height: 1000 } });
  const errs = []; pg.on('pageerror', e => errs.push(e.message));
  await pg.goto('file:///tmp/bl/v3/index.html'); await pg.waitForTimeout(800);
  const ids = await pg.evaluate(() => [...document.querySelectorAll('#ctlMove option')].map(o => o.value).filter(v => v));
  const want = process.argv[2] ? process.argv[2].split(',') : ids; const c = await pg.$('#scr'); let n = 0;
  for (const id of want) {
    await pg.selectOption('#ctlMove select', id); await pg.waitForTimeout(120);
    for (let i = 0; i < 3; i++) { await c.screenshot({ path: `/tmp/bl/s${n++}.png` }); await pg.waitForTimeout(260); }
  }
  console.log('errors', errs.slice(0, 3), 'frames', n, 'moves', ids.length); await b.close();
})();
