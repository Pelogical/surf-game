import asyncio, json
from playwright.async_api import async_playwright
async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
        ctx = await b.new_context(viewport={'width': 844, 'height': 390}, has_touch=True, is_mobile=True, device_scale_factor=2)
        pg = await ctx.new_page()
        errs = []
        pg.on('console', lambda m: errs.append(m.text) if m.type == 'error' else None)
        pg.on('pageerror', lambda e: errs.append(str(e)))
        await pg.goto('http://localhost:8765/prototype/')
        await pg.wait_for_function('window.__surf')
        await pg.evaluate('window.__surfLog=[]')
        await pg.tap('button[data-scene="newport"]')
        await pg.wait_for_timeout(300)
        ev = lambda t: pg.evaluate(f"window.__surfLog.filter(e=>e.type==='{t}').length")
        st = lambda: pg.evaluate("(s=>({tick:s.tick,down:s.down,load:s.load,mode:s.mode,pumps:s.nPumps,moves:s.nMoves}))(window.__surf.app.sim.st)")
        # keyboard: three taps
        for i in range(3):
            await pg.keyboard.down('Space'); await pg.wait_for_timeout(50); await pg.keyboard.up('Space'); await pg.wait_for_timeout(400)
        print('after 3 Space taps', await st(), 'pump events', await ev('pump'))
        # keyboard: hold + aim up + release
        await pg.keyboard.down('Space'); await pg.keyboard.down('ArrowUp'); await pg.wait_for_timeout(900)
        print('holding', await st())
        await pg.screenshot(path='/tmp/shots/kb-loading.png')
        await pg.keyboard.up('ArrowUp'); await pg.keyboard.up('Space'); await pg.wait_for_timeout(250)
        print('released', await st(), await pg.evaluate("JSON.stringify(window.__surfLog.filter(e=>e.type==='maneuver_released'))"))
        await pg.wait_for_timeout(900)
        # touch via CDP: drag down then release (low aim)
        cdp = await ctx.new_cdp_session(pg)
        await cdp.send('Input.dispatchTouchEvent', {'type': 'touchStart', 'touchPoints': [{'x': 400, 'y': 200, 'id': 1}]})
        await pg.wait_for_timeout(300)
        await cdp.send('Input.dispatchTouchEvent', {'type': 'touchMove', 'touchPoints': [{'x': 400, 'y': 300, 'id': 1}]})
        await pg.wait_for_timeout(500)
        print('touch holding', await st(), 'aim', await pg.evaluate('window.__surf.app.sim.st.aim'))
        await cdp.send('Input.dispatchTouchEvent', {'type': 'touchEnd', 'touchPoints': []})
        await pg.wait_for_timeout(200)
        print('touch released', await pg.evaluate("JSON.stringify(window.__surfLog.filter(e=>e.type==='maneuver_released').map(e=>[e.move,e.aim,e.load]))"))
        await pg.wait_for_timeout(1200)
        # touch cancel while holding
        await cdp.send('Input.dispatchTouchEvent', {'type': 'touchStart', 'touchPoints': [{'x': 400, 'y': 200, 'id': 2}]})
        await pg.wait_for_timeout(400)
        d1 = await st()
        await cdp.send('Input.dispatchTouchEvent', {'type': 'touchCancel', 'touchPoints': []})
        await pg.wait_for_timeout(200)
        print('cancel: before', d1['down'], d1['load'], 'after', (await st())['down'], (await st())['load'])
        # focus loss while holding a key
        await pg.keyboard.down('Space'); await pg.wait_for_timeout(300)
        await pg.evaluate("window.dispatchEvent(new Event('blur'))"); await pg.wait_for_timeout(150)
        print('blur: down after', (await st())['down']); await pg.keyboard.up('Space')
        # resize mid-ride
        await pg.set_viewport_size({'width': 667, 'height': 375}); await pg.wait_for_timeout(300)
        print('resized canvas', await pg.evaluate("[document.getElementById('game').width, document.getElementById('game').height]"))
        # frame rate (headless desktop Chrome, software GL) over 3 s
        fps = await pg.evaluate("new Promise(r=>{let n=0,t0=performance.now();const f=()=>{n++; if(performance.now()-t0<3000) requestAnimationFrame(f); else r(n/3)}; requestAnimationFrame(f)})")
        print('rAF fps (headless desktop)', round(fps, 1))
        # R restarts
        t_before = (await st())['tick']; await pg.keyboard.press('KeyR'); await pg.wait_for_timeout(200)
        print('R restart: tick', t_before, '->', (await st())['tick'])
        # let a bot finish and verify the replay in the browser
        await pg.evaluate("window.__surf.app.timeScale=1; window.__surf.start(window.__surf.makeBot('expert',3))")
        await pg.wait_for_function("window.__surf.app.replay", timeout=60000)
        await pg.wait_for_timeout(700)
        await pg.tap('#verifyReplay')
        print('browser replay:', await pg.text_content('#verify'), '| score', await pg.evaluate('window.__surf.app.replay.result.scoreMilli'), 'checksum', await pg.evaluate('window.__surf.app.replay.checksum'))
        await pg.screenshot(path='/tmp/shots/end-card.png')
        print('console errors', errs)
        await b.close()
asyncio.run(main())
