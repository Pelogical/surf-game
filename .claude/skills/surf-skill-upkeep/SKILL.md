---
name: surf-skill-upkeep
description: How SURF.EXE threads add discoveries to the shared skill library. Use at the end of a task, or whenever you find an effective technique, a defect you have now seen twice, a useful workflow, a tool fact, or a decision from Jack that changes how something is built.
---

# Keeping the SURF.EXE skills current

The skills in `.claude/skills/` are how this project stops rediscovering the same lessons. Every thread that works on
SURF.EXE is expected to feed them. Project memory (the coordinator's notes) records *state and decisions*: who owns
what, which PR is open, what Jack approved. Skills record *durable know-how*: methods, numbers that held up, traps,
tests. When in doubt: "will this still be true and useful after the current PRs merge?" Yes -> skill. No -> memory.

## What qualifies

- A technique that measurably worked (before/after numbers or clips exist).
- A defect class seen a second time, with its cause and the check that catches it.
- A workflow that saved real time (a CI trick, a capture recipe, a script).
- A tool fact (works / does not work from a cloud thread), with the command that proved it.
- A design insight or an explicit decision from Jack that changes how a system should be built (quote him briefly,
  date it; the decisions brief stays the authority for decisions themselves).

Not: progress reports, PR status, guesses, anything only true for one branch, secrets, personal details.

## How to add it (5 minutes)

1. Pick the one skill it belongs to (index in `.claude/README.md`). If it fits none, propose a new skill in your PR
   description rather than creating one silently.
2. Append to that skill's `## Field notes`: `- YYYY-MM-DD: what was learned; evidence (PR, run, clip, file).`
   One or two lines. If it changes a rule in the body (a method, a number, a mistake to avoid), edit the body too and
   say so in the note.
3. Ship it:
   - **Same PR as the work** when the note comes from that work (preferred; one place to review).
   - Otherwise a tiny docs-only PR: branch `skills/<topic>` from `integration/rc`, title `skills: <topic>`, base
     `integration/rc`. `.claude/**` changes trigger no CI, so the integration thread can merge it at once.
4. One skill per docs-only PR when possible; field notes are append-only, so parallel PRs rarely conflict. On a
   conflict, keep both notes in date order.

## Curation (integration thread or the tooling thread, about weekly)

- Promote a field note into the body when it has held twice or Jack confirmed it; delete notes that became false.
- Keep each `SKILL.md` under ~300 lines; move long reference material into a file beside it and link it.
- Keep descriptions short and trigger-focused (they are loaded into every session's context).
- Check that file paths, workflow names and owners in the skills still exist (`git ls-files` / `ls .github/workflows`).

## Agents

The agent definitions in `.claude/agents/` preload skills. When a skill is renamed or added, update the `skills:`
lists there.

## Field notes

- 2026-12-09: Library created (thread "Build SURF.EXE skill library and tooling"). Verified that a cloud thread loads
  repo skills after `register_repo_root` from the checked-out branch.
