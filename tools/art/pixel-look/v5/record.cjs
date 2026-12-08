// record real-time clips of the running page: [name, hash, seconds]
const { chromium } = require('playwright'); const fs = require('fs');
const jobs = JSON.parse(process.argv[2]);
(async () => {
  const b = await chromium.launch();
  for (const [name, hash, secs] of jobs) {
    const dir = `/tmp/surf_vid/${name}`; fs.rmSync(dir, { recursive: true, force: true });
    const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, recordVideo: { dir, size: { width: 390, height: 844 } } });
    const pg = await ctx.newPage(); await pg.goto(`file://${require("path").resolve(__dirname, "index.html")}#rec=1&${hash}`);
    await pg.waitForTimeout(secs * 1000); await ctx.close();
    const f = fs.readdirSync(dir).find(x => x.endsWith('.webm')); fs.renameSync(`${dir}/${f}`, `/tmp/surf_vid/${name}.webm`); fs.rmSync(dir, { recursive: true });
    console.log('recorded', name);
  }
  await b.close();
})();
