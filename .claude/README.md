# SURF.EXE skill library and specialist agents

Project-level Claude skills (`skills/`) and specialist reviewer agents (`agents/`) for SURF.EXE. They hold the
project's durable know-how: methods, numbers that held up, traps, tests and tool facts, tied to this repo's code,
data and owners. Decisions themselves stay in `briefs/decisions-brief.md`; ownership in `INTEGRATION.md`.

## Getting them in a cloud thread

Cloud threads load `.claude/skills` and `.claude/agents` from the repository checkout when the repository is
registered. The default branch (`main`) is the old browser prototype and has none of this, so:

    git clone --depth 1 --no-single-branch https://github.com/Pelogical/surf-game /home/user/surf-game
    git -C /home/user/surf-game checkout integration/rc        # or your work branch, which branches from it
    # then call register_repo_root for pelogical/surf-game

Attach with `add_repo` access `push` (read access alone does not allow `register_repo_root`).

**Agents:** a fresh-thread check (2026-12-09) found that registering mid-session loads the skills and `AGENTS.md`
but the `surf-*` agent types may not appear in the Agent tool list right away. If they are not listed, Read the agent
file (for example `.claude/agents/surf-qa-verifier.md`) and pass its body, plus the task, as the prompt of a
`general-purpose` agent; tell it to invoke the skills named in the file's `skills:` line first.

Repository `.mcp.json`, hooks, permissions and `env` in `.claude/settings.json` are not applied in cloud threads, so
nothing here depends on them.

## Skills

| Skill | Use it for |
| --- | --- |
| `surf-arcade-design` | Whether a mechanic, scoring rule, board or attribute serves "easy to surf, difficult to rip" |
| `surf-game-feel` | Maneuver feedback: event -> power -> sound, haptic, camera, spray, HUD |
| `surf-biomechanics` | What real surfing moves must look like (pump, turns, airs, FS/BS barrels) |
| `surf-wave-generation` | Procedural waves, sizes, sections, conditions, curated waves, validation |
| `surf-touch-controls` | One-thumb input, flicks, pump gesture, stance/direction consistency |
| `surf-physics-tuning` | FreeSim and `data/free.json` tuning, units, fixtures, simVersion |
| `surf-forward-drive` | Pocket-relative drive and state-dependent pocket assistance |
| `surf-metal-rendering` | Metal renderer evaluation, RenderSnapshot, gpu-bench, GPU budgets |
| `surf-shaders` | MSL in SurfGPU and SKShader effects, porting CPU pixel routines |
| `surf-rig-animation` | Code rig, pose pipeline, blending, takeoff cutscene animation |
| `surf-pixel-art` | Style rules, palettes, generators, budgets, licences |
| `surf-camera` | Riding, barrel and beach cameras, reactions, clipping |
| `surf-audio-haptics` | SFX, music, ocean bed, AHAP haptics, mix and session rules |
| `surf-first-time-player` | Onboarding, first waves, hints, progressive reveal, persona journeys |
| `surf-gameplay-testing` | Proving changes from the cloud: CI, harness, bots, capture tapes, defect log |
| `surf-independent-review` | Reviewing another agent's change: who can review, handover, attack checklist, gate marker |
| `surf-mobile-performance` | Frame time, hitches, memory, thermal, app size, honest numbers |
| `surf-release-readiness` | Internal TestFlight checklist, approval boundaries, App Store gaps |
| `surf-production-tools` | Which tools cloud threads can reach (Blender, simulator, video, audio...) + scripts |
| `surf-skill-upkeep` | How every thread adds discoveries back into these skills |

## Agents (specialist reviewers)

Read-only consultants a thread can call for an unanchored second opinion or a scoped investigation. They preload the
matching skills, do not own files, do not push or message anyone, and return ranked findings with evidence plus
suggested field notes. They do not replace the project coordinator or any workstream thread.

`surf-gameplay-designer`, `surf-gameplay-engineer`, `surf-graphics-engineer`, `surf-technical-artist`,
`surf-animation-director`, `surf-wave-designer`, `surf-player-experience`, `surf-qa-verifier`.

## Continuous improvement

Every thread follows `skills/surf-skill-upkeep`: append a dated field note to the matching skill in the same PR as
the work (or a tiny `skills/<topic>` docs PR into `integration/rc`; `.claude/**` triggers no CI). Curation about
weekly promotes repeated notes into the skill body and removes stale ones.

## Third-party review (2026-12-09)

Sources were read (cloned into a scratch directory, nothing installed or run). Ideas were rewritten for SURF.EXE;
no text or code was copied.

| Repository | Licence | What it is | Verdict |
| --- | --- | --- | --- |
| Xyloforge/claude-game-skills | MIT | 2 skills (a 57 KB "detail bar" for any game, an asset pipeline) + Python/Node scripts that download SFX from free sites | Not installed: browser/Godot/Unity oriented; downloader hosts are blocked from cloud threads and need per-sound licence review. Camera, feedback, teaching and performance principles absorbed. |
| gamedev-skills/awesome-gamedev-agent-skills | Apache-2.0 (+NOTICE) | 79 skills + router for 12 engines | Not installed: no Swift, SpriteKit or Metal coverage; the router would load engine skills we do not use. Discipline topics cross-checked. |
| Donchitos/Claude-Code-Game-Studios | MIT | 49 agents, ~70 skills, 18 hooks, permission settings; builds browser prototypes | Not installed: duplicates the project coordinator, assumes a user approving every step, hooks/settings do not run in cloud threads. Idea of specialist roles and a skill-improvement loop adapted. |
| bindaksu/gamedev-skills | MIT | 46 studio-role skills incl. iOS engineer and Metal graphics engineer | Not installed (its installer writes to `~/.claude/skills`, which cloud threads never read). Most relevant source: TBDR/Metal method, thermal ladder, audio session, SKTexture and UserDefaults hitches absorbed, with its "verify" dates kept in mind. |
| ahujasid/mcp-for-blender | GPL-3.0 from v2.4.0 (MIT up to 2.3.4) | Local MCP server + Blender add-on over a localhost socket; runs arbitrary Python in Blender; optional telemetry; asset-site integrations | Not installed and not usable from cloud threads (local stdio + local socket). Not needed: the rider is a code rig. |
| rotembab/claude-blender-integration | MIT | Blender add-on + MCP server + playbooks + blender-artist subagent (modelling, rigging, export) | Not installed; same reachability limit. Best option if Jack ever wants Blender driven on his own Mac. For cloud work, headless Blender from apt covers pose-reference renders (`surf-production-tools`). |
