---
name: surf-metal-rendering
description: Metal and GPU rendering for SURF.EXE. Use when working on the Metal renderer evaluation (SurfGPU, RenderSnapshot, gpu-bench), SpriteKit/Metal integration, render resolution, frame pacing on the GPU, or deciding whether a visual should run on CPU or GPU.
---

# Metal graphics and GPU rendering

Status (2026-12-09): the approved riding look is a **CPU** pixel renderer (`SurfRide`, 130 x 282 buffer, World +
drawRider) shown through SpriteKit. A Metal renderer is **under evaluation**, not adopted (thread "Evaluate a Metal
GPU renderer", branch `gpu/metal-prototype`). SpriteKit stays the production platform; no other engine.

## The evaluation architecture (branch `gpu/metal-prototype`)

- `SurfRide/RenderSnapshot.swift`: the **rendering-state contract**. Everything one riding frame needs (camera,
  capsule rig, head, board, particles, wave params, palette), read after the scene update and never written back.
  `RideScene.frame(dt:body:draw:)` with `draw = false` updates without painting; `snapshot()` hands the frame to
  another renderer; `redrawCPU()` paints with the approved CPU path.
- `SurfGPU/GPURideRenderer.swift` + `SurfGPU/Shaders.swift` (MSL source compiled at run time with
  `device.makeLibrary(source:)`, so SwiftPM needs no metallib step). Uniform slots are documented at the top of
  `Shaders.swift`; keep that table in sync with `uniforms()`.
- `SurfGPUBench` + `.github/workflows/gpu-bench.yml` (macOS runner): replays recorded rides through the real rules,
  draws CPU and GPU at several internal resolutions, publishes timings, videos and stills to `qa/gpu/<branch>`.
  Mac VM numbers only, never iPhone performance.

## Rules for this project

- **The approved pixels are the spec.** A GPU path must reproduce the CPU look at the native 130 x 282 grid
  (quantised, same palette ramps, same outline rules) before any "enhanced" mode is shown to Jack. Byte-compare or
  diff stills against `redrawCPU()` on the same snapshot.
- **Renderers read state, never write it** (AGENTS.md). New visual elements go through `RenderSnapshot`, and the
  Metal thread wants to hear about any new element the feel or wave threads add so both paths stay in step.
- **Additive and isolated.** Nothing in the app uses SurfGPU until Jack decides; the CPU path stays the default and the
  comparison stays one launch argument away.
- **Pixel art on GPU:** render to an offscreen texture at the pixel grid, nearest-neighbour upscale to the view
  (integer scale where possible), no MSAA or filtering on the art, UI drawn after at native resolution.

## Apple GPU method (tile-based deferred renderers)

- Capture before changing: decide CPU-bound, GPU-bound or stalled. On device use Xcode GPU frame capture, Instruments
  Game Performance / Metal System Trace, Metal Performance HUD (needs Jack's device and Mac).
- Three frames in flight with a semaphore, per-frame uniform buffers, no `waitUntilCompleted` in the frame, acquire
  the drawable as late as possible.
- Attachments: `.memoryless` and `.dontCare` store for anything not sampled later (depth), `.clear`/`.dontCare` load
  instead of full-screen clear draws; `.private` storage for GPU-only textures.
- Build pipelines at load (no compile in gameplay). Runtime-compiled source is fine for evaluation; for production
  precompile a `.metallib` in the Xcode build and consider binary archives.
- Budget: 60 fps = 16.67 ms; keep sustained GPU and CPU around 70-80% of the frame for thermal headroom. ProMotion
  120 Hz only with headroom (`CADisableMinimumFrameDurationOnPhone`, `preferredFrameRateRange`).
- Integration with SpriteKit: either draw into an `MTLTexture` shown by an `SKSpriteNode`/`SKTexture`, or host an
  `MTKView` under a transparent `SKView`. Measure both; texture upload every frame is the cost to watch on the CPU path.

## Common mistakes

- Reporting Mac CI or simulator GPU timings as phone performance.
- Letting the GPU path drift from the approved look ("enhanced" by default).
- Per-frame allocation of buffers/textures; synchronous CPU-GPU waits; shader compile on first use mid-ride.
- Adding scene state to the renderer instead of the snapshot.

## Testing

- `gpu-bench` workflow (push to `gpu/**` or dispatch; `[quick]` in the commit message for a smoke run).
- Linux CI cannot run Metal; SurfCore tests still compile the rest (`#if canImport(Metal)` guards).
- Device numbers need Jack (Instruments on his Mac with the phone attached) or a TestFlight build with an in-app
  frame-time readout behind a debug flag.

## References

- https://developer.apple.com/metal/ ; Metal Best Practices / "Understanding the Metal 4 core API" (verify versions).
- Pattern source reviewed 2026-12-09 (ideas only): bindaksu/gamedev-skills `gamedev-metal-graphics-engineer` (MIT).

## Field notes

- 2026-12-09: Evaluation landed as additive targets; World grid size became settable for the resolution experiment
  (default 130 x 282 unchanged, so the approved pixels are unchanged).
- 2026-12-09: Full gpu-bench (run 48371867039, Mac VM): Metal port matches the CPU look at 130x282 in chase cam; in
  tube/beach cams the Metal rider is smoother and the board reads larger than CPU (parity gap to fix before a default
  switch). Beach cam uploads ~251k verts/frame in enhanced mode; move wave generation to the GPU before shipping it.
