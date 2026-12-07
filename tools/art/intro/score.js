// THE SCORE — the single source of truth for sound AND picture.
// A studio ident: an old TV flips through three dead channels, settles on black,
// and half a second later the CREATED GOOD mark draws itself in white light over 1.5 seconds.
(function () {
  const node = typeof require !== 'undefined';
  const U = node ? require('./engine/util') : globalThis.U;
  const MU = node ? require('./engine/music') : globalThis.MUSIC;

  const FPS = 30;
  const FORMAT = U.pickFormat('9:16');
  const [W, H] = U.formatSize(FORMAT);
  const SAFE = U.safeArea(W, H);
  const clock = MU.makeClock({ bpm: 120, offset: 0 });

  // every time below is a whole frame at 30 fps
  const ev = {
    on: 12 / FPS,     // 0.40 TV clicks on: channel 1, static
    ch2: 22 / FPS,    // 0.73 channel 2, colour bars
    ch3: 32 / FPS,    // 1.07 channel 3, scrambled picture
    black: 42 / FPS,  // 1.40 one second of flipping, then the click and thump into black
    anim: 57 / FPS,   // 1.90 0.5 s later the mark starts to flicker on
    shine: 102 / FPS, // 3.40 1.5 s later the last O catches: the brightest frame and the chime
    out: 4.9,         // fade begins
  };
  const DURATION = 5.3;

  // the mark flickers on like a neon tube: [start frame, frames lit] (Infinity = stays lit)
  // 'main' is "Created Go d"; 'o2' is the second O, which catches last, on the brightest frame
  const F = (f) => f / FPS;
  const flicker = {
    main: [[0, 2], [4, 1], [7, 3], [13, 9], [23, Infinity]].map(([f, n]) => [ev.anim + F(f), F(n)]),
    creator: 3, // the first three flickers read "Creator Go d" (the "or" from the note in place of "ed")
    o2: [[35, 1], [38, 2], [42, 1], [45, Infinity]].map(([f, n]) => [ev.anim + F(f), F(n)]),
  };

  const S = { off: [0, ev.on], flip: [ev.on, ev.black], black: [ev.black, ev.anim], reveal: [ev.anim, ev.shine], hold: [ev.shine, DURATION] };

  // the choir chord (D major, opening upward as the light grows): [note, type, enters after anim (s)]
  const choir = [
    ['D3', 'tenor', 0], ['A3', 'tenor', 0], ['D4', 'tenor', 0.15],
    ['F#4', 'alto', 0.35], ['A4', 'alto', 0.6], ['D5', 'alto', 0.85], ['F#5', 'alto', 1.1],
  ];

  const markers = {
    on: { t: ev.on, sync: 'av' },
    ch2: { t: ev.ch2, sync: 'av' },
    ch3: { t: ev.ch3, sync: 'av' },
    black: { t: ev.black, sync: 'av' },
    anim: { t: ev.anim, sync: 'av' },   // first flicker
    lit: flicker.main[4][0],            // "Created Go d" holds
    shine: { t: ev.shine, sync: 'av' }, // the missing O catches: "Created Good", the flare
  };

  const SCORE = { FPS, FORMAT, W, H, SAFE, DURATION, clock, T: clock.T, BEAT: clock.BEAT, S, m: MU.m, ev, choir, flicker, markers };
  if (node) module.exports = SCORE; else globalThis.SCORE = SCORE;
})();
