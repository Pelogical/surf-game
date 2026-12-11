# Founder playtest reports

Internal builds only (Debug and TestFlight; off in App Store builds, `-founderTools NO` turns it off). After a ride,
**shake the phone** (or hold two fingers on a menu or the results screen for a second). The game pauses, asks "What
went wrong?", and offers the share sheet with one file, `surfexe-report-<id>.zip`. AirDrop it, save it to Files, or
attach it in the project chat. "Save on phone only" keeps it in the app's Documents/playtest-reports (the newest 30).
Shaking mid-ride reports the ride so far.

Nothing is sent anywhere by the app: no network calls, no analytics, no third-party service.

## What is in the zip

- `report.json` (SurfCore `PlaytestReport`, format 1):
  - build: version, build number, commit (`build-info.json`, written at build time), configuration, device, iOS,
    launch arguments and A/B switches;
  - rules: rules stamp, rules version, FNV-1a hash of each rules file and of all of them, hash of the rules as ridden;
  - ride: the whole WaveRecord (seed, sections, design tag), where it came from, every FreeOptions field, stance,
    direction, FS/BS, board class, session mode;
  - every input the rules read, one row per 60 Hz tick (the capture-tape format);
  - every rules event (tricks, pumps, airs, barrel, momentum, wipeout);
  - telemetry ten times a second: position, height, heading, speed, momentum, distance ahead of the foam, barrel,
    maneuver, pocket-drive weight, thumb, and the camera (position, yaw, pitch, focal, barrel phase, slow motion, zoom);
  - the end: ticks, outcome, score, the wipeout as shown, the rules' last state;
  - Jack's note.
- `screen.png`: the screen when he shook the phone. `ride-end.png`: the ride's last frame.
- `README.txt`: the same in a few lines.

## Turning a report into work

```sh
python3 tools/founder-report/report.py summary surfexe-report-XXXX.zip            # timeline, last 3 s, camera, data match
python3 tools/founder-report/report.py summary surfexe-report-XXXX.zip --pictures /tmp/pics
python3 tools/founder-report/report.py fixture surfexe-report-XXXX.zip --name top-turn-false-wipeout \
    --outcome-not fall_lip --min-ticks 900 --why "Jack 12-11: wiped out on a top turn nowhere near the lip"
python3 tools/founder-report/report.py tape surfexe-report-XXXX.zip               # game/capture/tapes/report-<id>.json
```

- **Reproduce first.** `summary` says whether this checkout has the same rules data as the build (exact replay) or newer
  rules (a re-ride). On the same data, `fixture --same-as-reported` proves the report reproduces the ride tick for tick.
- **Regression test.** A fixture in `game/SurfCore/Tests/SurfCoreTests/Reports/` is replayed on today's rules by
  `PlaytestReportTests.testReportFixtures` (Linux swift-core, every push). Write the `expect` as what must be true once
  the problem is fixed (`--outcome-not`, `--min-ticks`, `--event`, `--no-event`, `--min-score-milli`). The fixture then
  fails until the fix lands, and keeps the fix from regressing. Do not loosen an `expect` to make it pass.
- **See it natively.** A report tape rides the reported WaveRecord with the reported options. Dispatch `ios-capture`
  with `tapes=report-<id>` to film it in the simulator; for before/after, film it on `integration/rc` and on the fix branch.
- Inputs are ordinary player inputs (the thumb as the rules read it). Nothing in a report gives a replay an advantage.

## Limits

- A replay is exact only on the same rules data and options. A recorded option this build cannot set is listed as
  `unapplied` and fails the fixture test: add it to `PlaytestReport.Options.freeOptions()`.
- Board classes do not change the rules in the app on integration/rc today (the recorded effective-rules hash shows
  this); if they start to, `replay(boards:)` replays on the class's rules when the hashes say so.
- Presentation (camera, slow motion, spray) is sampled for reading, not replayed; the capture tape re-renders it.
