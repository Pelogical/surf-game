# Touch traces from the owner's iPhone

Recorded by the app's debug overlay (`DBG`) on 2026-12-04, one row per 60 Hz tick. `x`,`y` are the thumb in
view points (empty while lifted); `steer`, `swipe` are what the input made of it; the rest is what the rules
did at the time. The first line names the rules version that was running.

| File | Rules | What is in it |
| --- | --- | --- |
| `owner-a.csv` | free-0.10.0 | One ride: his natural pump (ticks 140-330), top turns, three up-flicks that gave no air. Recording starts at tick 71 |
| `owner-b.csv` | free-0.11.0 | Four rides: flick airs, carves, two late top turns. The first ride was already under way when recording started |

How they are used: `tools/make-free-fixtures.mjs` turns every ride into a rules fixture (Swift must match tick for
tick) and a touch fixture (Swift `ThumbInput` must match JS `FreeInput`); `tests/feel-targets.test.mjs` replays
parts of them against the owner's feedback. The rules change, so a replay is not expected to repeat what happened
on the day. Add new traces here; never edit a recorded row.
