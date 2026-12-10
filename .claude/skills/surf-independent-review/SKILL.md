---
name: surf-independent-review
description: Independent review of a SURF.EXE change by an agent that did not write it. Use when a gameplay, camera/rendering, save, economy/monetization or release-engineering change needs review before merge, or when asked to review another thread's branch or PR.
---

# Independent review

Rule (Jack, 2026-12-10): the agent that implemented a change is never its only reviewer. Use this for gameplay,
rendering/camera, save system, monetization/economy and release-engineering changes. Docs, art drops and data-only
tuning with fixtures do not need it.

## Who reviews (what actually works, verified 2026-12-10)
- **Works now:** a separate Claude thread or session that did not write the code (thread "Set up independent AI code
  review" is the standing reviewer). Same model family as the implementer: say so in the verdict.
- **Not reachable from cloud threads:** the OpenAI Codex plugin for Claude Code (`openai/codex-plugin-cc`). The plugin
  installs, the `codex` CLI installs from npm, but api.openai.com, auth.openai.com and chatgpt.com are blocked by the
  environment's network policy and there is no OpenAI login. It would also need Jack's ChatGPT login or an API key.
- **Works now, second model family:** Codex code review on GitHub (Jack's ChatGPT plan, enabled 2026-12-10; bot
  `chatgpt-codex-connector[bot]`). Automatic review is on, so it reviews a PR when it is opened or marked ready. Ask
  again after new commits with a PR comment `@codex review` (or `@codex security review`). Its summary comment
  carries `<!-- codex-review-state:v1 {...} -->` with `commit_sha`, `status` and `has_unresolved_findings`; the
  quality gate counts a completed review with no unresolved findings as a pass. It uses Jack's Codex allowance: ask
  only on gameplay, camera/rendering, save, economy and release PRs. It reads AGENTS.md "Code Review Rules".
- **Not enabled (paid or needs a key):** the Codex GitHub Action (`OPENAI_API_KEY` = paid API usage); Claude Code Code
  Review (Team/Enterprise plans, billed per review); `anthropics/claude-code-action` (API key or OAuth token).
- Best combination: a Claude reviewer thread (runs probes, measures) plus Codex on the PR (reads the diff cold).
  Reproduce each Codex finding with a probe before acting on it, and both verdicts must be clean before merge.

## What the implementer hands over
Branch + exact head commit, the acceptance criteria (Jack's words, not the implementer's summary), the test commands
with their actual output, before/after clips or frame folders with the same seeds, stance, board and inputs, and the
known gaps. A reviewer that gets less asks for it before reviewing.

## How to review (attack, don't summarise)
1. Read the actual diff (`git diff BASE HEAD`), not the PR text. Look for control-flow slips (an `else` that now pairs
   with a new `if`), state not reset between rides, double steps on a tick, globals/statics without a device switch.
2. Re-run the suite on a clean build (`rm -rf game/SurfCore/.build`; Docker swift:6.0, see surf-gameplay-testing).
   Confirm the claimed counts.
3. Write probe tests that try to break it, driven by real phone input (`PhoneThumb` / `ThumbGesture`, never hand-made
   FreeInput): natural thumb motion (wrist arcs, drift, return after a flick), every wave size and both stances,
   interruptions (lift, second flick, wipeout, tube), the feature held for a whole ride, A/B against the switch off.
   Measure every frame, not only the frames the author's test filters to (e.g. camera blend transitions).
4. Keep probes print-only (`REVIEW|` rows) and save them with the report in `/mnt/project-files/reviews/`; offer them to
   the author as regression tests. Do not edit the author's branch.
5. Verdict per finding with severity (HIGH = Jack would feel it in normal play), evidence numbers, and a fix idea.
   List what nobody has tested yet (native run, device, sizes).

## Recording the verdict
Comment on the PR (footer required) with the gate marker the quality-gates evaluator reads (`tools/quality`, PR 64):
`<!-- surf-independent-review: reviewer=claude-independent verdict=approve|changes commit=<head sha> -->`.
A marker for an older commit does not count: re-review after new pushes. Without a PR, message the implementing
thread and keep the report in `/mnt/project-files/reviews/`.

## Field notes
- 2026-12-10: first reviews (PR 61 assisted top turn, feel/barrel-cam). Probes found what the authors' tests missed:
  brake 127 after an air flick (origin.y never re-anchored), camera test filtering out the frames with open sky,
  World.tubePitch surviving RideAdapter.reset(), Newport seed 4242 never barrelling at 4-12 ft.
- 2026-12-10: on PR 61 at 1444b52 my probes and the full suite were clean, but Codex found 2 real P2s the probes
  missed (fire() resetting origin.x drops the arc allowance: right flick with a downward arc then hold = brake 39;
  upT frozen through committed maneuvers). Lesson: probe the state right after each gesture fires, not only steady
  gestures, and request Codex on every head the gate will read.
