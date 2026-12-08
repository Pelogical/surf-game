const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch(); const pg = await b.newPage();
  await pg.goto(`file://${require("path").resolve(__dirname, "index.html")}#rec=1&scen=trim`);
  await pg.waitForTimeout(500);
  for (const [kind, ft] of [['reef', 3], ['reef', 4.5], ['reef', 6], ['point', 6], ['reef', 10], ['beach', 5]]) {
    const out = await pg.evaluate(([kind, ft]) => window.__dbg.geo(kind, ft), [kind, ft]);
    console.log(kind, ft, 'bodyH stance/barrel/max', out.h); for (const l of out.rows) console.log('  ' + l);
  }
  await b.close();
})();
