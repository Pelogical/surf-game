// capture close-ups through a scenario: a frame every ~0.15 s, labelled with the move step
const { chromium } = require('playwright');
(async () => {
  const [scen, stance, dir, secs] = [process.argv[2], process.argv[3] || 'regular', process.argv[4] || 'R', +(process.argv[5] || 6)];
  const b = await chromium.launch(); const pg = await b.newPage({ viewport: { width: 390, height: 844 } });
  await pg.goto(`file:///tmp/bl/v4/index.html#rec=1&scen=${scen}&stance=${stance}&dir=${dir}&slow=${process.env.SLOW || 0.5}`);
  await pg.waitForTimeout(+(process.env.WAIT || 300));
  const c = await pg.$('#scr'), out = [], t0 = Date.now(); let n = 0;
  while (Date.now() - t0 < secs * 1000) {
    const f = `/tmp/bl/c_${n}.png`; await c.screenshot({ path: f });
    const r = await pg.evaluate(() => [window.__rpx, window.__dbg.rs()]);
    let x = r[0][0]; if (dir === 'L') x = 130 - x;
    out.push([f, x, r[0][1], r[1].step]); n++; await pg.waitForTimeout(+(process.env.GAP || 120));
  }
  require('fs').writeFileSync('/tmp/bl/closeup.json', JSON.stringify(out)); await b.close();
})();
