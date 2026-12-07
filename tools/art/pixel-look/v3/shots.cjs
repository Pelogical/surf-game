const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch(); const pg = await b.newPage({ viewport: { width: 1280, height: 1000 } });
  const errs = []; pg.on('pageerror', e => errs.push(e.message));
  await pg.goto('file:///tmp/bl/v3/index.html'); await pg.waitForTimeout(1500);
  const c = await pg.$('#scr'); const moves = (process.argv[2] || 'Trim,Bottom turn,Snap,Cutback').split(',');
  let n = 0;
  for (const m of moves) {
    await pg.click(`#ctlMove button:text-is("${m}")`); await pg.waitForTimeout(250);
    for (let i = 0; i < 3; i++) { await c.screenshot({ path: `/tmp/bl/s${n++}.png` }); await pg.waitForTimeout(220); }
  }
  const fps = await pg.evaluate(async () => { const a = window.__frameN; await new Promise(r => setTimeout(r, 2000)); return (window.__frameN - a) / 2; });
  console.log('errors', errs, 'fps', fps, 'frames', n); await b.close();
})();
