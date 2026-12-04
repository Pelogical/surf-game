# Actual browser check (headless desktop Chrome via Playwright, 844x390, touch emulation)

Script: `tests/browser/graybox_check.py` against `python3 -m http.server 8765`. Not a real device.

- Page loads with no console errors.
- Three real Space key taps -> 3 pump events.
- Space held 0.9 s with Up -> load 1024; release -> `snap`, aim 127.
- Emulated touch drag down 100 px then lift -> `drive`, aim -127.
- touchCancel while holding -> down 0, load 0. Window blur while Space held -> down 0.
- Resize mid-ride -> canvas re-sized, ride continues.
- R restarts.
- Expert bot (seed 3) ride in the browser: score 6895, checksum bd69d7cb — identical to the Node fixture `newport_rep-expert`. In-page "Verify replay" passes.
- requestAnimationFrame rate 60.3 fps on this headless desktop. This says nothing about phones.
