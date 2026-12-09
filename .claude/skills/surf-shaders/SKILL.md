---
name: surf-shaders
description: Shader programming for SURF.EXE (Metal Shading Language and SKShader). Use when writing or reviewing MSL in SurfGPU, SpriteKit SKShader effects, palette quantisation, water/foam/spray shading, or porting a CPU pixel routine to the GPU.
---

# Shader programming

Two places shaders can live: the **Metal evaluation renderer** (`SurfGPU/Shaders.swift`, MSL in a Swift raw string,
compiled at run time) and **SpriteKit effects** (`SKShader`, a GLSL-like dialect SpriteKit translates to Metal).
Production rendering of the ride is still the CPU path (`World.swift`, `RideScene`), so every shader must match the
approved CPU look unless Jack approves a change.

## Porting a CPU routine to a fragment shader

1. Find the CPU function (most of the look is in `World.swift`: palette ramps, face bands, foam, flats, sky; the rider
   in `drawRider`). Note every input it reads; anything not in `RenderSnapshot` must be added there first.
2. Keep the same maths order and constants. `hsh()` reproduces JavaScript double/int32 behaviour; on the GPU use an
   integer hash on `uint` and accept that values differ, unless the pattern must match pixel for pixel, in which case
   precompute the noise into a texture on the CPU.
3. Quantise exactly like the CPU: compute a ramp index, clamp, look up the palette colour (uniform array or a 1D
   texture), and output that colour. No blending between palette entries in pixel-art mode.
4. Render at the pixel grid (130 x 282 or the experiment's size) into an offscreen texture; upscale with nearest
   sampling.
5. Compare stills against `redrawCPU()` from the same snapshot; list differing pixels and why.

## MSL conventions in this repo

- Uniforms are `float4` slots with `#define` names; the slot table at the top of `Shaders.swift` is the contract.
  Adding a value = add a slot, update the table, update `uniforms()`, never reuse a slot silently.
- `half` for colour maths where precision allows; `float` for positions and camera rays.
- Avoid dynamic branching on per-pixel noise in hot loops; prefer `select`/`step` and early-out only on large
  coherent regions (sky vs ocean).
- Guard every Metal file with `#if canImport(Metal)` so Linux CI still builds the package.

## SKShader notes

- Uniforms via `SKUniform`; per-node values via `SKAttribute` (avoid recompiling a shader per node).
- Built-ins: `v_tex_coord`, `u_texture`, `u_time`, `u_sprite_size`. Sample with `texture2D(u_texture, v_tex_coord)`.
  Keep textures on `.nearest` filtering for pixel art.
- Create each `SKShader` once and share it; changing its source recompiles and hitches.
- Shaders compile on first use: warm them behind the title or the takeoff cutscene, never mid-ride.

## Common mistakes

- Smooth gradients or bilinear filtering that break the pixel look and palette discipline.
- Time-based animation from wall clock instead of the sim's `tms`/flow time (breaks replays and captures).
- Uniform layout drift between Swift and MSL (wrong slot -> subtle colour bugs).
- Testing only the day palette; always check `gold` too.

## Testing

- `gpu-bench` stills and videos on `qa/gpu/<branch>`; side-by-side with the CPU frame.
- SKShader effects: simulator capture tapes via `ios-capture`; check first-use hitch in the frame-time readout.

## Field notes

- (none yet)
