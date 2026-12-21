# SURF.EXE: App Store listing (2026-12-21, arcade version)

Filled into App Store Connect on 2026-12-21 through the API (tools/release/asc-listing.mjs on the scratch branch
claude/asc-listing-scratch): name, subtitle, privacy URL, categories, copyright, manual release, description, keywords,
promotional text, support and marketing URLs, and the five 6.9-inch screenshots. Nothing was submitted for review.
Still the owner's in App Store Connect: agreements, App Privacy, age rating answers, content rights, App Review
contact, choosing the build, and Submit for Review. Limits are Apple's.

## App information

| Field | Value | Limit |
| --- | --- | --- |
| Name | SURF.EXE | 30 |
| Subtitle | Arcade surfing in 60 seconds | 30 |
| Category | Games, with the game subcategories Sports and Casual (Apple has no Arcade subcategory) | |
| Content rights | Does not contain, show or access third-party content | |
| Age rating | 4+ (answer "None" to every content question; no web access, no user-generated content, no gambling, no contests for prizes) | |
| Copyright | 2026 Created Good | must match the seller |

## Version 1.0

**Promotional text** (170, can change without a review):
60 seconds on one wave. Chain snaps, airs and barrels for up to five times the points, finish your three goals and beat your best.

**Description** (4000):

SURF.EXE is arcade surfing you play with one thumb.

Every run is 60 seconds on the wave. Steer along the face, pump for speed, snap off the lip and flick up for an air. Every move you land raises your multiplier, all the way to five times the points. Wipe out or stall and the combo is gone.

When the wave stands up, let the lip throw over you and fight to stay in the barrel. Ride it out and it counts double.

• Quick 60-second runs: one tap and you're on the wave, one tap to go again
• Combo multiplier up to x5
• Three goals every run; stars unlock new boards
• Lefts and rights, regular or goofy
• Shortboard, fish, longboard and more, each rides its own way
• Bright pixel art, side-on, with a real barrel to ride
• No ads, no purchases, no account. Works offline.

**Keywords** (100, comma separated, no spaces):
surf,surfing,surfer,wave,barrel,tube,pixel,retro,combo,arcade,board,ocean,beach,score,sports

**Support URL:** https://surfexe.netlify.app/support
**Marketing URL:** https://surfexe.netlify.app
**Privacy policy URL:** https://surfexe.netlify.app/privacy

**What's new in this version:** First release.

## App Privacy (App Store Connect > App Privacy)

"Do you or your third-party partners collect data from this app?" **No, we do not collect data from this app.**
The label then reads "Data Not Collected". This matches `game/App/PrivacyInfo.xcprivacy` (no tracking, nothing
collected; UserDefaults CA92.1 and system boot time 35F9.1 for frame timing).

## Export compliance

Already answered in the build (`ITSAppUsesNonExemptEncryption = NO`): the app uses no encryption beyond what iOS provides.

## App Review information

- Sign-in required: **No**.
- Contact: Created Good, jack@createdgoodtech.com, phone (Apple's form asks; not shown publicly).
- Notes for the reviewer:
  > SURF.EXE is a single-player arcade surfing game. No account, no network access, no purchases. On first launch,
  > pick REGULAR or GOOFY on the title (or tap anywhere), then TAP TO SURF: the phone turns to landscape and a
  > 60-second run starts on the wave. Controls, one thumb: on a left, drag it up or left to climb the wave and
  > down or right to drop (a right is the mirror image); swipe hard sideways to turn, swipe up for an air; pull it
  > down and away from the climb to slow down. The run ends with a results card (AGAIN or MENU). Pause is the button at the top right while riding; Settings has the privacy policy and support links.

## Screenshots

iPhone 6.9" landscape (2868 × 1320), uploaded as the 6.7/6.9-inch set; Apple scales it for smaller iPhones. Five,
in order: combo multiplier (CHAIN MOVES. STACK X5.), the barrel (FIGHT TO STAY IN THE BARREL), a goal done (3 GOALS
EVERY RUN), x4 near the end of a run (60 SECONDS. ONE MORE GO.), the results card (EARN STARS. UNLOCK BOARDS.).
Evidence: iPhone 16 Pro Max simulator renders of the real game, a Debug build ridden by the debug arcade bot with the
DBG corner hidden (no other difference from Release on screen); a pixel-style caption band is added on top. Not filmed
on a device. Files: art/store/screenshots on claude/asc-listing-scratch.

## Release

Manual release after approval (so the release day is Jack's call).
