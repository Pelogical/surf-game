# Shipping a TestFlight beta

The owner's "beta" is SURF.EXE built and downloadable through the App Store, like an Xbox Game Preview
(decisions brief, section 2). TestFlight is the first step. **Nothing is uploaded without the owner's go-ahead**
(`AGENTS.md`); these steps are for him to run on the home Mac.

## What the build already has

| Need | Where |
| --- | --- |
| Bundle ID `com.pelogical.surfexe`, team `3V8DT3XBH6`, automatic signing | `project.yml` |
| App icon, 1024 x 1024, no alpha. **Provisional**: cropped from an in-game frame of the approved look | `App/Assets.xcassets`, remade by `python3 tools/art/icon/make-icon.py` |
| Privacy manifest: no tracking, no data collected; UserDefaults (CA92.1), boot time (35F9.1) | `App/PrivacyInfo.xcprivacy` |
| Export compliance: `ITSAppUsesNonExemptEncryption = NO`, so no question on each upload | `project.yml` |
| Portrait only, iPhone only, iOS 16+ | `project.yml` |
| Debug overlay, trace files, barrel bot and screenshot freeze are compiled out of Release | `#if DEBUG` in `App/` |
| Checks for the above | `AppTests/ReleaseReadinessTests.swift` |

## Upload from CI (no Mac needed)

`.github/workflows/testflight.yml` archives and uploads from a GitHub-hosted Mac. It runs only when a commit is
pushed to `release/testflight`, and only if that commit already passed `ios-native`. Build number = the workflow's
run number (always rising); version = `MARKETING_VERSION`.

One-time setup, owner only:
1. App Store Connect > Apps > + > New App: iOS, bundle ID `com.pelogical.surfexe` (register it under Certificates,
   Identifiers & Profiles > Identifiers first if it isn't listed), SKU anything, name SURF.EXE or a variant if taken.
2. App Store Connect > Users and Access > Integrations > App Store Connect API > Team Keys > +: role **Admin**
   (needed for cloud-managed signing). Download the .p8 (only downloadable once); note the Key ID and Issuer ID.
3. GitHub > repo Settings > Secrets and variables > Actions > New repository secret, three times:
   `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` (paste the whole .p8 file). Never paste these anywhere else.
4. After the first build finishes processing: TestFlight > Internal Testing > add a group with yourself, then
   install the TestFlight app on the iPhone.

Each upload: `git push origin <green integration/rc commit>:release/testflight`.

## Or upload from the home Mac, in `~/Projects/surf-game`)

1. `git pull` on the branch to ship, then run the tests (`game/README.md`). Only ship a green build.
2. Raise the build number. Every upload needs a new one; the version (`MARKETING_VERSION`, 0.1.0) only changes for a
   new release. Pick the next number and pass it in step 4 as `CURRENT_PROJECT_VERSION=<n>`, or edit `project.yml`.
3. `xcodegen generate --spec game/project.yml`
4. Archive:

       xcodebuild -project game/SurfExe.xcodeproj -scheme SURF.EXE -configuration Release \
         -destination 'generic/platform=iOS' -archivePath build/SurfExe.xcarchive \
         -allowProvisioningUpdates CURRENT_PROJECT_VERSION=<n> archive

5. Upload (needs the Apple ID signed in under Xcode > Settings > Accounts):

       xcodebuild -exportArchive -archivePath build/SurfExe.xcarchive \
         -exportOptionsPlist game/ExportOptions.plist -exportPath build/export -allowProvisioningUpdates

   Or open the archive in Xcode's Organizer and press Distribute App > TestFlight & App Store.
6. In App Store Connect > SURF.EXE > TestFlight, wait for processing (usually under half an hour), then add testers.
   Internal testers (people on the developer account, up to 100) can play at once with no review.
   External testers (up to 10,000, by email or public link) need Beta App Review on the first build, plus a beta
   description, a feedback email and a privacy policy URL.

## Before external testers or the App Store

- A privacy policy URL (any simple page saying the game collects nothing), and the App Privacy answers in App Store
  Connect: "Data Not Collected".
- Screenshots and a description, only when going past TestFlight.
- The owner's choice of icon.

## Readiness checks that already run in CI (no upload, nothing signed)

| Check | Where | State on `integration/rc` (2026-12-08) |
| --- | --- | --- |
| Unsigned Release build for a device (what an archive compiles) | `ios-native` workflow, push runs | green since `ec35109` (packages now declare iOS 16) |
| Unit, simulator UI, save-integrity and journey tests | `ios-native`, `surf-meta`, `swift-core` | green |
| Privacy manifest matches the APIs the code uses; no tracking, ads or networking | `release-readiness` (`tools/release/check-privacy.mjs`) | green |
| Launch time, riding CPU and memory, app size vs a 200 MB budget | `PerformanceUITests`, CI summary | simulator numbers only |

## Before the first TestFlight upload (owner, home Mac)

- **Build number**: still `1` in `project.yml`. Use 1 for the first upload, then +1 each time (step 2 above).
- **Version**: `0.1.0`. Fine for a beta.
- **Signing**: automatic, team `3V8DT3XBH6`. The first archive asks Xcode to create the distribution certificate and
  profile (`-allowProvisioningUpdates`); the App Store Connect record for `com.pelogical.surfexe` must exist first
  (App Store Connect > Apps > + > New App).
- **Launch screen**: generated by iOS (`UILaunchScreen_Generation`), so a plain screen shows for a moment before the
  studio intro. Acceptable for TestFlight; a branded launch screen is optional polish.
- **Icon**: still provisional; your pick is needed before external testers.
- **Real money**: none. The money interfaces in `SurfMeta/Monetization.swift` are dormant protocols with no StoreKit
  implementation, so the build has no in-app purchases to declare.

## Known gaps in this beta

Defects and their state live in `game/qa/POLISH-LOG.md`; the summary for the release candidate is in `HANDOFF.md`.

- One break (Newport) by design.
- Feel, haptics, audio mix, frame pacing and heat have only been judged in the simulator; they need your phone.
- Feel numbers (steering, takeoff timing, barrel) are provisional until you play them.
- Front-end v2 wiring gaps tracked as D001-D005 in the polish log (pack credits, outfit save, shop prices,
  double-tap protection, Career screen).

## The Mac

The home Mac is a 2019 Intel MacBook Pro. Apple raises the SDK an upload must be built with each spring, and the
Xcode that brings it runs only on Apple silicon, so this Mac stops being able to upload builds when the next SDK
becomes mandatory (expected April 2027). Plan to move uploads to an Apple-silicon Mac or a cloud build service before
then.
