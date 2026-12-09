---
name: surf-release-readiness
description: Commercial release readiness for SURF.EXE. Use when preparing an internal TestFlight build, auditing what blocks external testers or App Store submission, privacy manifest, App Review risks, placeholders, signing secrets, or writing the release handoff.
---

# Commercial release readiness

Authority boundaries (do not cross without Jack's explicit word in the thread):
- **Internal TestFlight uploads are approved** after a coherent green batch: push a green `integration/rc` commit to
  `release/testflight` (`.github/workflows/testflight.yml`, macos-15-intel, build number = run number, secrets
  `ASC_KEY_ID` / `ASC_ISSUER_ID` / `ASC_KEY_P8`). The integration thread runs uploads.
- **Not approved:** external TestFlight testers, App Store submission, merging into `production` or `main`, real-money
  purchases or live product ids, paid services.
- Never print, copy or commit secrets; never add new secrets without Jack.

## Release candidate checklist (integration/rc)

1. `ios-native` green on the exact commit (compile, unit, UI with `ui-tests`, unsigned Release device build).
2. `swift-core`, `surf-meta`, `release-readiness` (`tools/release/check-privacy.mjs`: privacy manifest matches
   required-reason APIs; no tracking, ads or networking) green.
3. No placeholder mechanics, animations or art in the core loop; anything unimplemented is marked
   (`"status": "unimplemented"` / `"awaiting_brief"`), and listed in `HANDOFF.md`.
4. Saves: old saves load (new Profile fields optional with defaults), payouts happen exactly once.
5. Lifecycle on device (Jack): call/interruption mid-ride pauses audio and resumes to a pause state; background 10
   minutes and return without a sim jump; Low Power Mode; airplane mode (game is offline anyway).
6. `HANDOFF.md` and `game/SHIPPING.md` updated: what changed, what was verified and how (four categories), known
   gaps, focused device test tasks for Jack (3-5 items).

## Before external testers or the App Store (needs Jack)

- Privacy policy URL and App Privacy answers ("Data Not Collected" while that stays true).
- Final icon, screenshots, description; age rating questionnaire.
- Any randomized paid items would need odds disclosure (App Review 3.1.1); money interfaces are dormant protocols
  today (`SurfMeta/Monetization.swift`), so there is nothing to declare yet.
- The home Mac is a 2019 Intel model: uploads from it stop when the next mandatory SDK needs Apple silicon (expected
  April 2027). CI uploads from GitHub's Intel pool have the same horizon; plan an Apple-silicon path before then.

## Common mistakes

- Uploading an untested or red commit; uploading mid-batch while PRs are still landing.
- Claiming device validation that only happened in the simulator.
- Release notes that hide known gaps.

## Field notes

- 2026-12-09: First CI TestFlight upload 0.1.0 (3) succeeded (internal only); Jack played it on his iPhone.
