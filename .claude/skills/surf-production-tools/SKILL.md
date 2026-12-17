---
name: surf-production-tools
description: What production tools SURF.EXE cloud threads can actually reach, and how. Use before planning work that needs Blender, the iOS simulator, Xcode/Instruments, video or screenshot inspection, pixel-art tooling, audio analysis, Metal shader builds, profiling, or an MCP server/connector.
---

# Production tools for cloud threads

Checked 2026-12-09 from a cloud thread (Ubuntu 24.04 container, 4 CPUs, 15 GB RAM, no GPU). Re-check anything that
matters with a one-line command before relying on it, and update the table (see `surf-skill-upkeep`).

## How things reach a cloud thread

- **Repo `.claude/skills` and `.claude/agents`:** load from the checkout when the repo is registered. A thread that
  adds `Pelogical/surf-game` mid-task gets them right after its `register_repo_root` call, from **whatever branch is
  checked out at that moment**. The default branch (`main`) is the old browser prototype and has no `.claude/`, so:
  clone, `git checkout integration/rc` (or your work branch), **then** call `register_repo_root`. Attach with
  `add_repo` access `push`; read access alone does not allow `register_repo_root`. Mid-session registration loads
  skills and `AGENTS.md` at once, but the `surf-*` agent types may not be listed: then Read the agent file and use it
  as a `general-purpose` agent's brief (see `.claude/README.md`).
- **Repo `.mcp.json`, `.claude/settings.json` hooks, permissions and env:** NOT loaded in cloud threads. Do not put
  tooling there and expect threads to get it.
- **MCP servers:** only connectors on Jack's claude.ai account reach cloud threads, and only remote (HTTP) servers can
  be connectors. A local stdio server that talks to an app on Jack's Mac (Blender MCP, Xcode tooling) cannot.
- **Command-line tools:** whatever the container has, plus anything installable from Ubuntu apt, PyPI or npm (the
  default network allowlist reaches those registries). Other download hosts (download.blender.org, swift.org,
  freesound.org, polyhaven.com) were blocked.
- **Jack's Mac:** only through a Remote Control session he approves (runs Claude Code on his machine with his tools).

## Tool matrix

| Need | Reachable from a cloud thread? | How |
| --- | --- | --- |
| Swift compile/tests | Yes, after installing the toolchain | `swift-6.0.3` Ubuntu 24.04 tarball from download.swift.org (reachable 2026-12-14; it was blocked on 2026-12-09). Needs `libncurses6`. `swift test --package-path game/SurfCore`. CI `swift-core.yml` remains the shared gate. |
| iOS simulator build, UI tests, screenshots, video | Yes, through CI | `ios-native.yml`, `ios-capture.yml` (macOS runner, ~20 min); read `qa/screens/*` branches |
| Metal shader build and GPU timings | Through CI only (Mac VM numbers) | `gpu-bench.yml` -> `qa/gpu/<branch>`; never phone numbers |
| Xcode Instruments, GPU frame capture, Metal HUD on a phone | No | Jack's Mac + iPhone (Remote Control or his own run); ask with one precise request |
| Haptics, thumb feel, real loudness on device | No | TestFlight build on Jack's phone |
| Video and screenshot inspection | Yes | `ffmpeg`/`ffprobe` are installed; `scripts/contact-sheet.sh VIDEO OUT.png` then Read the PNG |
| Audio analysis | Yes | `scripts/loudness.sh FILE...` (EBU R128 LUFS, true peak); numpy/scipy via pip for spectra |
| Pixel-art checks and generation | Yes | Pillow + numpy present; `pip install scipy` for `tools/art/production/build_all.py`; `scripts/palette_check.py IMG PALETTE`; ImageMagick `convert` installed |
| Procedural assets | Yes | Repo generators (`tools/art/**`, `tools/wavegen`, `tools/wavedesign`) with node 22 / python 3 |
| Blender (modelling, pose reference renders) | Yes, headless, on demand | `apt-get install -y --no-install-recommends blender` (Blender 4.0.2, ~3 min); `blender --background --factory-startup --python script.py`; Cycles on CPU works with `scene.cycles.use_denoising = False`; Workbench/EEVEE need EGL (not installed) |
| Blender MCP servers (ahujasid/mcp-for-blender, rotembab/claude-blender-integration) | No | Local socket to a running Blender; not usable as connectors; not installed (see review in `.claude/README.md`) |
| Figma, Canva, PenPot, Google Drive/Sheets | Yes | Connected on Jack's account (marketing and design boards); not needed for the game build |
| Paid generators or asset stores | Not allowed | No spending without Jack |

## Recipes

- **Look at a CI clip:** `git fetch origin qa/screens/<branch-dashes> && git switch --detach FETCH_HEAD`, find the mp4
  under `attachments/`, run `contact-sheet.sh clip.mp4 /tmp/sheet.png 4 6 2`, Read `/tmp/sheet.png`. For a moment in
  detail: `contact-sheet.sh clip.mp4 /tmp/d.png 15 5 2 260 START_SECONDS`.
- **Pose reference from Blender:** script a simple armature or primitives, render small with Cycles CPU, then
  quantise to the palette with Pillow. References only; production rider art stays the code rig.
- **Audio level pass:** `loudness.sh art/production/audio/sfx/*.caf` and compare event groups; frequent sounds
  should sit lower than big-moment sounds.
- **Third-party code:** read it first, put it in its own empty directory, never run its installer or scripts, and
  record the licence before borrowing any idea (`.claude/README.md` has the 2026-12-09 review).

## Field notes

- 2026-12-09: Fresh-thread check: all 19 skills listed right after `register_repo_root` and the Skill tool loaded
  them; agent types were not listed in that session. add_repo with read access could not be registered.
- 2026-12-09: Verified in a cloud thread: repo skills loaded after `register_repo_root`; headless Blender 4.0.2 from
  apt rendered with Cycles CPU; ffmpeg contact sheets readable with the Read tool.
- 2026-12-14: download.swift.org returned the Swift 6.0.3 Ubuntu 24.04 toolchain (HTTP 200). `swift` needs `libncurses.so.6` (`apt install libncurses6`). `gameplay/free-movement` and `integration/rc` at `afe238d` have the same tree, so a commit on top of the unsquashed branch cherry-picks onto rc.
- 2026-12-17: When download.swift.org is blocked, a cloud thread with root can run `dockerd` itself and pull
  `mirror.gcr.io/library/swift:6.0` (Docker Hub and public ECR refused with 429 / data limit). Mount the repo and run
  `swift test --package-path game/SurfCore`; full suite about 18 min on 4 cores. `MANEUVER_DATA_ROOT=/dir` points the
  maneuver films and tests at a copy of `maneuvers.json`, so pose variants run in parallel without rebuilding.
