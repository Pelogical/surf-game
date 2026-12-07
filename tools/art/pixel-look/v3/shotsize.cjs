const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch(); const pg = await b.newPage({ viewport: { width: 1280, height: 1000 } });
  const errs = []; pg.on('pageerror', e => errs.push(e.message));
  await pg.goto('file:///tmp/bl/v3/index.html'); await pg.waitForTimeout(800);
  await pg.click(`#ctlMove button:text-is("Trim")`);
  const c = await pg.$('#scr'); let n = 0;
  for (const s of ['3 ft', '6 ft', '10 ft', '15 ft', '25 ft']) { await pg.click(`#ctlSize button:text-is("${s}")`); await pg.waitForTimeout(700); await c.screenshot({ path: `/tmp/bl/s${n++}.png` }); }
  console.log('errors', errs); await b.close();
})();
