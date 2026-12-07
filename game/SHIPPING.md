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

## Each upload (home Mac, in `~/Projects/surf-game`)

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

## Known gaps in this beta

- One break (Newport) through the lineup, plus the practice spots. No globe, quiver or customisation screen.
- No sound in the game itself; only the studio intro has sound.
- Title and results screens are text placeholders.
- All feel numbers are provisional; barrel numbers have not been tried on a phone.

## The Mac

The home Mac is a 2019 Intel MacBook Pro. Apple raises the SDK an upload must be built with each spring, and the
Xcode that brings it runs only on Apple silicon, so this Mac stops being able to upload builds when the next SDK
becomes mandatory (expected April 2027). Plan to move uploads to an Apple-silicon Mac or a cloud build service before
then.
