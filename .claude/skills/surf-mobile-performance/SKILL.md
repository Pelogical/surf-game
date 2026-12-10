---
name: surf-mobile-performance
description: Mobile performance for SURF.EXE on iPhone. Use when a change could cost frame time, memory, battery or heat (the CPU pixel renderer, particles, textures, audio, first-use hitches, long sessions, frame pacing, app size, or when reporting performance numbers).
---

# Mobile performance

Target: steady 60 fps on the owner's iPhone with headroom, no hitches on first use, stable memory over long Free
Surf sessions, no heat spiral. The ride is a CPU pixel renderer (130 x 282) in SpriteKit; a Metal renderer is only
being evaluated (`surf-metal-rendering`).

## What is measured today

- `PerformanceUITests` (simulator): launch, riding CPU, memory, clock; printed in the ios-native run summary
  (`game/ci/perf-report.sh`, app-size budget 200 MB). Simulator numbers are trends, not phone numbers.
- Linux CI ride frame timing (e.g. drawWave memo took RideView from 11.0 to 6.4 ms per frame on Linux CI with
  identical pixels). Linux and Mac VM numbers are not phone numbers either.
- **Real play, every build (PlayPerf):** frame interval, main-thread work and ride render cost per phase (riding,
  barrel, takeoff, results, menus), hitches over 33 ms with the last game mark (ride_request, control, barrel_in,
  results, resume), memory every 2 s with a trend, thermal changes, process start -> first frame, bundle size.
  Core in SurfRide `PerfRecorder` (Linux tests); app glue `game/App/Ride/PlayPerf.swift` (signposts, MetricKit
  payloads to Documents/perf). On the phone: Graphics Lab -> Play report.
- Budgets: `game/ci/perf-budgets.json` (targets vs verified device numbers vs CI reference; never mix them).
- Device: only Jack can capture (Instruments on his Mac with the phone, or a TestFlight build with a debug frame-time
  readout). Ask for it with one precise request, not a generic checklist.

## Rules

- **Measure before and after; report milliseconds**, the worst frame and p99, not FPS. Name the device or runner.
- **Budgets:** 16.67 ms frame at 60 fps; keep sustained CPU+GPU work near 70-80% of it. Game logic well under
  2 ms. No frame over ~50 ms on first-time events (first barrel, first spray burst, first sound, first menu).
- **Warm up one-time costs** behind the studio intro, title or takeoff cutscene: texture creation (`SKTexture` off the
  main thread), shader compiles, audio buffers, haptic engines, pools.
- **No per-frame allocation in hot paths** (pixel loops, particles, rig capsules): reuse buffers and arrays; pool
  particles with a hard cap; cull off-screen work.
- **Rate-limit sounds and haptics**; one audio engine with pooled players.
- **Fixed-step sim, interpolated drawing**: clamp the frame delta after background (~0.25 s) and reset the clock on
  resume so the sim never catches up seconds at once.
- **Thermal ladder:** observe `ProcessInfo.thermalState`; at serious, reduce particle density and effects first; never
  change gameplay rules by thermal state.
- **UserDefaults for small settings only;** saves in small files, written on change, not every frame.
- **App size:** watch `perf-report.sh` "largest resources"; sprite and audio budgets are owned by WS05.

## Pixel-renderer specifics

- Most frame cost has been the wave draw; memoise per-column work that does not change within a frame, keep inner
  loops free of dictionary lookups, enums with associated values and closures.
- Build with `-O` (SurfRide is optimised even in Debug). Prove render optimisations are pixel-identical by
  byte-comparing snapshot frames from two runs.
- Uploading the 130 x 282 buffer to a texture each frame is cheap; scaling to the screen must be nearest-neighbour.

## Common mistakes

- Reporting simulator or CI timings as iPhone performance.
- Effects added without a cap; particles that never die.
- First-use hitch hidden by a warmed-up test run (always test from a fresh launch).
- Long-session leaks (textures, nodes, observers) only visible after 20+ waves.

## Testing

- `PerformanceUITests` trend in each ios-native run; a long-session capture (20+ consecutive Free Surf waves) to watch
  memory and responsiveness; snapshot byte-compare for render refactors.

## Field notes

- 2026-12-08: drawWave was most of the RideView frame; flat FWX memo and friends cut it 11.0 -> 6.4 ms on Linux CI.
- 2026-12-09: gpu-bench means over 7 ride/camera combos (Mac VM, not a phone): CPU render 6.4 / 12.6 / 19.9 / 41.9 ms
  at 130 / 195 / 260 / 390 wide; Metal GPU 1.8-2.1 ms, enhanced 3.0-3.2 ms, flat. Phone numbers come only from
  the Graphics Lab benchmark (three-finger long press in a ride) on a TestFlight build.
- 2026-12-10: Real-play recorder added (PlayPerf + PerfRecorder): ask Jack for "Play report" after normal play, not
  only the synthetic Graphics Lab benchmark. Spans use summed frame time, so pauses over 1 s are excluded.
