# Studio intro source

The Created Good Technologies intro that opens the game: an old TV flips through three dead channels, goes black,
and the owner's hand-drawn "Created Good" flickers on (reading "Creator Go d", then "Created Go d"), the last O
catching on the flare. Approved by the owner on 2026-12-05 as the final version. 5.3 s, 1080 x 1920, 30 fps.

The film the app plays is `art/intro/created-good-ident.mp4`. These files are what made it:

| File | What |
| --- | --- |
| `score.js` | The timeline: every event (channel flips, black, each flicker, the flare) in one place |
| `song.js` | The soundtrack, synthesised from `score.js`: TV static, test tone, clicks, flicker buzz, choir, strings |
| `film.js` | Draws any frame from `score.js`: the TV, the channels, the glow and the flickering lettering |
| `logo.js` | The lettering, traced from the middle line of the owner's sticky note; the "or" from under that line is set in place of "ed" for the first flickers |
| `index.html` | Loads the above for rendering |

They run on the animation-studio engine (headless Chrome, ffmpeg, Node 22), which is not committed here. To change the
intro, put these files in an animation-studio project, render, then re-encode for the app:

    ffmpeg -i out/<project>.mp4 -c:v libx264 -preset slow -crf 21 -pix_fmt yuv420p -movflags +faststart \
      -c:a aac -b:a 160k art/intro/created-good-ident.mp4
