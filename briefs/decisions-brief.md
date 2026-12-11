# SURF.EXE — Decisions brief

As of 2026-12-04, last updated that evening after the first day of play on a real iPhone. Written from the full working conversation with the owner (Jack). This is the single place to read
what has been settled. Detail and history live in the files listed at the end.

**How to read the labels**

- **Decided** — the owner said it. Build to it.
- **Approved in principle** — proposed by Claude, and the owner said he liked it. Numbers are still starting values.
- **Proposed** — Claude's suggestion, not yet confirmed by the owner.
- **Unsure** — collected in section 14. Ask before building on these.

---

## 0b. Owner decisions of 2026-12-10 (these supersede 0a and 0 where they differ)

- **Larger waves are a standing requirement for every workstream.** Standard waves are about 6-8 ft, progressing to
  8-12 ft and larger at advanced breaks or events. Never revert to small beginner waves for career progression.
  Larger waves should open more room for radical maneuvers, not just be harder to survive. Career difficulty comes
  from wave shape, section speed, barrel opportunities, rival ability and scoring expectations.
- Keep the pocket positioning, automatic forward drive, pumping and stalling work. **Thumb pulled down (back) is the
  brake/stall gesture.**
- **Career = Newport Tour (Option A).** A complete career of six-plus events across four difficulty tiers at Newport,
  so career is not blocked by new breaks. Events differ in conditions, time of day, rivals, judging expectations,
  challenges, heat formats and rewards. Every essential board class is earnable with launch content; every event
  has a meaningful reward; perfect 10s rare but achievable and never required to advance; Free Surf never forced
  into Career; unlockable animations and styles are part of long-term progression; frequent rewards in the first
  sessions. Career is data-driven so added breaks slot in without breaking saved progression.
- **Launch break count is not final.** Newport may be the only launch break; the wave team is investigating more
  genuinely distinct breaks that would not significantly delay release.
- Assisted, intent-based maneuvers (founder playtest 2026-12-10): the player signals intent, the game completes a
  convincing maneuver; start with the top turn. "Easy to surf. Fun to rip. Rewarding to master."
- Critical path and open owner decisions: https://claude.ai/artifact/QYLGV5jFsAWFoHyagX3LhR

## 0a. Owner decisions of 2026-12-09, "Operation One More Wave" (these supersede section 0 where they differ)

**Decided** by Jack on 2026-12-09 after playing TestFlight build 0.1.0 (3) on his iPhone. Governing principle:
**"Easy to surf. Difficult to rip."** Automate the dull fundamentals; give the player the expressive parts.

- **No interactive lineup or wave catching** in Free Surf or Career. No watching swells, waiting, tap-to-paddle,
  lineup positioning or timed hold-to-pop-up. Supersedes section 0's "TAP to paddle, HOLD to pop up" and "wave choice
  by what you see" (and PR 27's Free Surf takeoff). Underlying code may stay for reuse.
- **Cinematic takeoff** starts every ride: ~2-3 s, beach-side camera slightly wider than riding, on the actual wave the
  player then rides (paddle, tail lift, pop-up, stance, drop, compress, rail, redirect, cut to riding camera).
  A shorter version for consecutive Free Surf waves; experienced players may shorten or skip it without changing the
  starting conditions. The game picks the wave.
- **One-thumb lateral control**: the player thinks mostly about side-to-side thumb movement; the same gesture feels the
  same regular or goofy, left or right, frontside or backside; the camera never inverts controls.
- **Automatic forward drive**: a smooth pocket-relative speed controller keeps the surfer in a good position; no
  rubber-banding, teleport or visible leash. **Intelligent pocket assistance**, strong while trimming, relaxed during
  intentional bottom turns, cutbacks, top turns and barrels, off during airs.
- **Velocity and momentum are separate**: velocity stays consistent; momentum is a reserve that builds gradually, is
  much harder to lose, is spent on powerful maneuvers and drops meaningfully only after real mistakes.
- **Rhythm pumping**: recognised after about two complete, well-timed back-and-forth cycles, with no input delay;
  frantic spam is not rewarded.
- **Bigger waves**: initial targets 4-6 ft small, 6-8 ft standard, 8-10 ft good sets, 10-12 ft exceptional,
  judged by perceived scale against the surfer. Waves are procedural sequences of readable sections.
- **First minutes**: surfing within seconds, teaching through play, minimal downtime between rides.
- **Unchanged**: native only, Newport only, no paid assets or tools, no public App Store submission (internal
  TestFlight is approved), no merge to `production` without Jack's approval; Career, economy, progression and quiver
  keep working but serve the gameplay.

## 0. Owner decisions of 2026-12-08 (these supersede the sections named)

**Decided** by Jack on 2026-12-08. Where an older section below disagrees, this section wins.

- **Native iOS only.** The browser prototypes are reference implementations. Swift is the gameplay source of truth;
  `/data` JSON is the shared configuration. No new gameplay is built only in the browser. (Supersedes the
  "tuning bench" role of `/prototype` in AGENTS.md.)
- **Five board classes**: shortboard, fish, midlength, longboard, gun, each riding differently, none best everywhere.
  Starters are shortboard, fish and longboard; **midlength is earned** (clear Career Tier 1) and **gun is earned**
  (level 13). Supersedes s8 "fish is a tail, not a class" and "all four classes from the start", and the s15 entry
  "board classes as something to unlock". The tail id `fish` stays distinct from the class id `fish`.
- **Free Surf** is continuous: no paddle-out, no results screen between waves, an overlay, the next wave comes
  automatically, session totals. **TAP to paddle, HOLD to pop up**; hold-to-pop auto-paddle is the default. Wave choice
  by what you see; Stoke helps catching. Supersedes s4a's turn-around button and the 3-second paddle-back on a miss.
- **Streaks** are a defining Free Surf feature: a clean ride under 5.0 or a kick-out keeps the streak without growing
  it; a wipeout resets it to x1. Score, XP and coin multipliers are balanced independently.
- **Career**: a stop is cleared by a **top-2 contest finish**. A perfect 10 is a prestige challenge, never a gate.
  Contests are about wave choice. Mavericks at level 25. Supersedes the 2026-12-07 level + perfect-10 rule (s11).
- **Levels**: cap 25 plus Legend levels; tuned curve 330,850 XP (`progression_proposal_v2.json`, menus thread).
  Respec free below level 10, then 1,000 coins. **Air and Nerve are not being built**: Technique, Stoke, Style only.
- **Riding styles** are whole cosmetic packages (body expression only, no physics, score or tube-fit edge), unlocked by
  Style rank and bought with coins.
- **Front end (v2)**: no tab bar; tap-anywhere title; main menu with avatar and equipped board and four doors (Career and
  Free Surf large, My Surfer, Shop); a returning player surfs in two taps; rewards as overlays.
- **Backside barrel default stays the rail grab** (s6); pig-dog is only a style variant.
- **Production sprint rules**: Newport is the only playable break (architecture for more); no paid services, assets or
  credits; no App Store upload or real-money transactions; no merge to `production` without Jack's approval.

---

## 1. The game

**Decided.** SURF.EXE is a one-thumb arcade surfing game for iPhone, played in **portrait**, in high-quality pixel
art, seen from behind the surfer. You carve up and down a wave, build speed by linking turns, and spend that speed on turns and airs near the
lip. Arcade feel over simulation: "ripping side to side". It should not feel automatic, and you can fall.

## 2. Priorities

**Decided.**

1. First: a game you load into and play, with a menu as light as Ski Safari's.
2. Later: a fuller menu and setup in the spirit of Pixel Pro Golf, with career, character upgrades and bigger waves.
3. "Beta" means built and downloadable through the App Store, like an Xbox Game Preview. The purpose is to validate
   the idea with real players.
4. Budget: up to $1,500 a month, if it produces real validation.
5. Career, upgrades and progression to bigger waves matter to the owner for retention and for shareable clips
   (his example: a surfer at a heavy reef wave, tubed on a rail grab, spat out, then a roundhouse).

## 3. Platform and how it gets built

**Decided.**

- Native iOS, built in Swift with SpriteKit. Not a web wrapper, and not Godot.
- Development is AI-driven. The stack and the Mac setup should be whatever is most workable for AI coding.
- Apple: the owner has a developer membership. App record "SURF.EXE" exists; bundle ID `com.pelogical.surfexe`.
- The owner will set up his home Mac himself (Xcode, the repo, Claude Code in the terminal). Do not try to connect
  any other computer.
- Repo: `Pelogical/surf-game`, branch `production`. Do not merge to `main` or change the live deployment without his
  approval. The old browser prototype at the repo root stays untouched.

**Current state (fact, not a decision).** The rules run in a browser prototype used as the tuning bench, and are
ported to a tested Swift package (`game/SurfCore`). The home Mac is set up (Xcode 26.3, Claude Code in the
terminal) and the native app runs on the owner's iPhone with a title screen, the lineup, the ride and a results screen.
The rider sprites, the pixel-art wave and the lineup are in the app, and the riding camera has been pulled in behind the
rider so the sprite is drawn pixel for pixel (2026-12-04, provisional numbers, not yet tried on the phone). Sound and
every other screen are not built.
Nothing has been uploaded to App Store Connect. The Mac is a 2019 Intel model: Apple's April 2027 SDK requirement
needs an Xcode that runs only on Apple silicon, so it cannot upload builds after that.

## 4. Controls and feel

**Decided.**

- **One thumb.** Wherever the thumb lands is neutral. Drag one way to climb the wave, the other to drop. The further
  the drag, the harder the turn, on a curve.
- **Tricks are flicks**, and the flick has to be a clearly larger swipe than a steering correction, so turns do
  not fire by accident. A turn at the top, a carve the other way, an air. The mental model is a skate or snowboard
  half-pipe with the wave face as the wall.
- **Top turn**: carve up, start it about two thirds of the way up, the surfer finishes the turn and you get control
  back at the top. Too late and you go over the top and fall. Too early and you turn under the lip for fewer points.
- **Holding through the turn** drags it out, down and around (the classic cutback / roundhouse). It needs room; without
  room you end in the white water.
- **Airs are timed off the lip.** A leftward (climbing) swipe that ends in an upward flick is an air. Smoother
  movement into an air should also work, not only a sharp flick.
- **After a trick you are returned to the slot** automatically.
- **Stay connected to the wave.** A soft assist keeps you from getting too far ahead or detached. The movement space
  has a boundary that should not feel restrictive.
- **Speed**: you gain it dropping down the face and by charging through a wide bottom turn. Going back and forth,
  linking turns, is the most fun way to build speed and is how big tricks get set up.
- **Speed decides trick size.** The speed you carry sets which tier of move you get; top speed gives the rarest.
- **Pumping is going back and forth.** Each change of direction gives a little boost, and linked changes give more.
  The owner's natural pump (a gentle side-to-side of the thumb) must count. A **wider, slower pump earns more** than
  short quick wiggles. Tapping to pump is removed from the ride.
- **The flats punish you.** Out in the flats you lose speed fast unless you pump. If the white water catches you, the
  ride is over.
- **Forward limit.** You cannot outrun the wave past a set distance ahead of the white water. First built at 16 m;
  the owner asked for it closer, and it is 11 m as of rules 0.12.0.
- **Hand or butt drag** to slow down exists (second finger today). It is ignored inside the barrel (2026-12-05).
- **The barrel** (owner, 2026-12-05; `owner-direction-2026-12-05-barrel.md`). It is the best thing a player can do.
  One thumb: inside, the only job is steering left and right. The sweet spot is about 35 degrees round the curve from
  the bottom of the screen, higher on bigger waves. Points rack up on screen from depth, time and wave size and bank
  on the exit; no exit, no points, and a fall inside pays nothing. A deep, long, clean barrel pays about 20 big turns.
  Slow motion on the pull-in, very powerful haptics. Barrels can happen at any break, more often at bigger ones.
  **Proposed** (sprint A, not yet tried on the phone): a narrowing band round the sweet spot with a short grace
  outside it, an upper limit that follows the band's top and a lower limit, an upward drift, reduced steering; lining
  up in the band near a throwing barrel pulls you in. Newport throws only on its largest waves (1.5 m and over).
  Numbers in `data/free.json` `tube` and `data/presentation.json` `barrel`, `barrelHaptics`, `slowMotion`.
- Turns should stay tight and in one spot, with the animation really shown.
- **Turn rhythm, on every turn: whip, pause, drive.** One fast uninterrupted swing, then a brief regather right
  after the turn ends, then a boost down the face. The pause never sits in the middle of the swing.
- **Haptics** hit at the end of a turn, harder the more powerful the trick, with a small camera effect.
- **After letting go, the board holds its heading briefly** instead of stopping.
- **Linking tricks** should be smooth: input for the next trick is accepted as the current one ends.
- **Floater**: steering up onto the lip and holding rides along it, with a small animation, a vibration and a few
  points, then you come down. It rides on the lip itself. A nice touch, not a big-score trick.
- **Wipeouts**: two distinct ones, going over the top and being caught in the white water.
- **Lip spray** is thrown on floaters and top turns.
- **Trick names** show on screen as tricks land and are listed on the results screen.

**Status.** The owner played the native build on his iPhone on 2026-12-04 and called the feel "amazing", then
"really really good" after the turn rhythm and haptics went in. All numbers remain provisional.

## 4a. The lineup (before each wave, non-practice play)

**Decided.**

- Before a ride you sit in the lineup and watch waves come in. The camera looks over the surfer's shoulder toward
  the horizon (turned about 120 degrees from the riding view, over the opposite shoulder).
- You press a button to turn around. The camera zooms out as you paddle by tapping. You hold to pop up. The camera
  then moves into the riding view.
- It is "a very very easy process for the most part".
- **No limit.** No clock and no wave count. Waves keep coming and you choose one. You can wait for a bigger one.
- **If you miss a wave**: a top-down animation of paddling back out for 3 seconds, then back to the seated view.
- Wave sizes are **fairly consistent**. (Earlier the owner said sizes are random and a big one is rare. Claude reads
  the two together as small variation with an occasional bigger wave; confirm before building rare big waves.)
- Bigger waves should take harder paddling to catch.

**Floated by the owner, not confirmed.** Paddle power as an attribute.

**Practice waves** skip the lineup.

## 5. Camera and look

**Decided.**

- Over-the-shoulder, three-quarter view from behind the surfer. Side view is abandoned.
- Camera sits a bit further out, higher, and closer to shore than the first version, for visibility.
- **Barrel camera** (owner, 2026-12-05): third person, behind the surfer, looking down the line. Not a closed tube:
  the fold progresses down the line, the lip's edge is clean white pixel spray, the shore side is open (flats, horizon,
  sky) and the foot of the wave blends smoothly into the flats. Newport waves are about 1.7 m; how tall they are drawn
  is sprint B's. **Proposed** (sprint A): the barrel view swings in on the pull-in and back on the exit, with a tell
  (lines up the face, the section standing taller, the lip whitening, building haptic ticks, no text) before it.
- **Art bar**: a specific portrait pixel snowboarding game is "the perfect example" and "the minimum" for players to
  care about their character. As Claude read that reference: a detailed, shaded, outlined character about a quarter
  of the screen tall whose clothing reads piece by piece, a ground shadow, detailed scenery, almost no HUD.
  Details in `art/style-target.md`.
- Visible spray on turns.
- **The rider must be bigger** (2026-12-04). The owner: "we need to make the rider bigger for sure. work on the camera
  pull in. lets iron out and smooth out those animations so they're really perfect".

**Proposed** (2026-12-04, camera pull-in brief; not yet seen on the phone). The rider about 18% of the screen tall,
drawn at exactly 2 points per art pixel. Riding camera (`ridingCamera` in `data/presentation.json`): 7.28 m behind the
rider (plus the existing big-wave term), world drawn at the sprite's scale 7.6 m in front of the camera, yaw 0.26 rad,
centre at 0.60 of the frame width, horizon at 0.20 of its height, following 0.72 of the rider's move across from a base
of 0.42 of the face width, and 0.75 of the rider's height from a base of 2.55 m (was 3.98 m; lowered on 2026-12-05 for
the head-high wave, plus the big-wave term). With the white water off screen behind, foam flecks creep up from the
bottom edge as it closes from 8 m to 4 m.

**Decided** (2026-12-05, `briefs/owner-direction-2026-12-05-art.md`).

- The look of style test 01: bright daytime blue, detailed pixel art, about 32 colours (`palette.txt`, now
  `waveArt.palette` in `data/presentation.json`), clean clusters, hue-shifted ramps of 4 to 6 tones.
- Realistic scale, nothing mini or cartoonish; the surfer stays 76 art pixels per 1.7 m, exactly as the sprite tool
  draws them.
- Newport waves are true head-high: the drawn face is about 1.7 m. The drawing changed, not the rules.
- 2D pixel art placed and scaled on the app's computed wave shape, so it reads as 3D.
- The lip arches over toward the shore, furthest over next to the white water, feathering far down the line.
- Lip foam is one connected, lumpy mass in the woodblock great-wave manner: four tones, a dark navy outline, tips
  that hook under.
- Heavy white pixel spray off the lip: thick at the foam, thinning with distance, climbing higher than it spreads.
- The foot of the wave blends smoothly into the flats.

**Not approved yet.** The white water behind the rider. Wanted: pixel-art rushing white water, mostly white with
pale and light-blue flow shapes that curve with the water, dark blue only in small deep pockets. Rejected: flat blocks,
scalloped curls with eyelets, straight vertical streaks, even noise with scattered dark dots. Built as a swappable
tile; two variants (`rapids`, the default, and `swirl`) switch from the debug overlay.

**Proposed** (2026-12-05, sprint B; not yet seen on the phone). Every other wave-art number in `waveArt` (band
positions, rib spacing, shadow depth, lip reach and hook, spray reach and density, white-water tiles) is Claude's
provisional choice, listed in the sprint B report.

## 6. Animations

**Decided.**

- Every animation has a fixed completion time and a fixed distance covered. Players learn them and pick their own set
  to build a personal style.
- **Maneuver loadouts.** Every trick family has three speed tiers, and the player equips a different animation for
  each tier. Speed decides which tier plays; the equipped animation decides the style and how much room and
  preparation the move needs (a drawn-out bottom carve needs earlier setup and more space than a quick top turn).
- **Simple pixel animation.** "Just a few frames of pixelated graphics." The owner then asked for a drawing on every
  half beat, so each move has key drawings plus an in-between after each.
- **Regular and goofy on both lefts and rights.** Frontside and backside are drawn separately and mirrored to cover
  all four cases; frontside and backside keep their distinct mechanics.
- **How the rider is drawn.** A code-driven rig renders the rider as pixel art (`tools/art/sprites/`). The owner
  approved the look and the full shortboard set of 15 moves on 2026-12-04 ("looks great"). It is on the branch
  `art/sprite-tool` and not yet in the game. AI image tools are not used for the rider.
- The biggest turns need big waves. No massive carves on a 3 ft wave.
- Stance and style are inspired by how real surfers ride.
- Each of the four board classes gets its own animations. Shortboard is first.
- **Barrel** (owner, 2026-12-05): falls in the barrel get their own animations. The backside default stance is the rail
  grab. The board's nose sits 15 degrees off down-the-line toward the lower part of the wave, mirrored with the wave's
  direction. **Proposed** (sprint A): eight barrel-camera drawings per side (enter, hold, high, low, exit, and falls
  high, low and into the foam ball), backside on the rail grab until the exit.

**Proposed.** Signature sets: shortboard (check turn, snap, layback hack, air), midlength (drawn carve, roundhouse,
floater), gun (big-drop stance, drawn bottom turn, power gouge, massive carve), longboard (cross-step, nose ride,
drop-knee turn). Build order: shortboard, gun, longboard, midlength.

## 7. Skills and levels

**Decided.**

- Levelling up gives one token to place on a stat.
- **Technique**: tighter turns, control back sooner after a manoeuvre, and it unlocks new animations to buy.
- **Stoke**: speed.
- **Style**: a wider window to land turns, faster levelling, and more coins.
- Differences per rank can be small, but must add up so an un-upgraded surfer struggles at the bigger breaks.
- How much play a level takes is to be decided later.

**Approved in principle** ("I love what you've come up with").

- Two more stats: **Air** (pop, landing speed, unlocks airs) and **Nerve** (control on big, steep faces).
- Ten ranks per stat, about 2 to 4% each. Every second rank unlocks something visible.
- Level cap 40 with 50 ranks on offer, so surfers at the cap still differ.
- Stats are earned by playing only. Never sold, never in packs.
- Tokens can be reset: free early, a coin cost later.
- Bigger breaks ask for more speed, tighter turns, steadier timing and more control. Nothing is locked by stats.
- Pace: about level 5 on day one, level 10 in a week, level 40 after roughly five months of daily play.

## 8. Boards

**Decided.**

- Four classes: **shortboard, midlength, gun, longboard**.
- Each board also has a **tail** and a **nose**, chosen from the standard surf shapes. **Fish is a tail**, not a class.
- **Only the board class changes how it rides.** Tails and noses are looks only.
- The aim is a practically unlimited number of boards.
- **Epic and Legendary boards are randomly generated.** Telling a player they are the first to get a combination
  waits for a backend (see below).
- The **graphic on a board is fixed**. Colour follows the rule in section 9.
- **Fins are dropped for now.**
- Surfboards are the main prize in packs and the hardest thing to get. What is collected is the **design**.
- **All four classes are available to every player from the start.** Board designs do not change performance within
  their class.
- **Quiver screen.** The player equips one owned design per class. Before surfing they choose a class and ride its
  equipped design.
- Collectible boards keep their acquisition date and history. Prepare stable instance identifiers and room for
  serial numbers and discovery records. **Do not claim global uniqueness before a backend exists.**

**Current state.** A script draws any class, nose, tail and graphic as pixel art (4 x 4 x 8 x 10 = 1,280 boards
before colour). Seven concept sheets are in the owner's Penpot file. The in-game board under the surfer is not drawn.

## 9. Cosmetics and customisation

**Decided.**

- The character's physical appearance is free to customise, colours included. **Every hairstyle is free.**
- **Common, Uncommon and Rare** items (clothing, gear and boards): colours can be switched freely.
- **Epic and Legendary** items: one fixed colour scheme.
- Five rarities, and what each means:

| Rarity | What sets it apart |
| --- | --- |
| Common | The item's physical shape (different cuts of boardshorts, and so on) |
| Uncommon | A few small designs |
| Rare | More complex, cooler designs |
| Epic | Really sweet designs in a fixed colour scheme |
| Legendary | Moving, glowing patterns; whimsical sci-fi outfits |

- Start with normal surf gear: lots of boardshorts, wetsuits, a wetsuit hood as a head accessory. Rare novelty pieces
  (a shark-head hat) come later.
- The customisation screen looks like a retro paint-program window: item slots beside the character, palette along
  the bottom. **That look is for the customisation screen only.**

**Proposed.** Categories: boardshorts, wetsuits and rashguards, head accessories, leash and traction pad, booties and
gloves. A few shapes and many patterns, because every wearable has to be drawn on every animation frame.

## 10. Packs and economy

**Decided.**

- The game has packs, and they are a big part of it. Boards are the rarest pull. Packs also hold boardshorts, head
  accessories and other gear.
- Packs and rarities should behave like Rainbow Six Siege's: a pack chance that builds as you play, packs also bought
  with currency earned by playing, duplicates paid back in that currency.
- **Coins are sold in the store.** Coins are spent on a daily refreshing store of cosmetics and on packs.
- **Two packs:** a standard pack, and a more expensive boards-only pack.
- The unlock system should be compelling, with things hard to get, and **must not be pay-to-win**. A competitive mode
  is planned for later.

**What follows from those decisions (fact).** Because only the board class affects riding, a pack never sells
performance as long as every class can be had without paying. Because packs can be bought with purchased coins,
Apple's rule applies: the odds for each type of item must be shown before purchase. Some countries restrict paid
random items further (see the packs doc).

**Proposed.** Guaranteed drops after a run of bad luck. No duplicates of the best items. Published odds. The odds
worked out so far were for four rarities and earned-only packs, and need redoing. Research is in the packs doc.

## 11. Breaks and campaign

**Decided.**

- Eleven breaks, spread around the world, in three groups:

| Group | Breaks |
| --- | --- |
| Easy | Newport, Malibu, Lower Trestles, Snapper Rocks |
| Medium | Jeffreys Bay, Uluwatu, Pipeline, Teahupo'o |
| Hard | Waimea Bay, Jaws, Mavericks (about 25 ft) |

- Newport is the starting break.
- **Every break unlocks through the campaign.** A break can be practised only after it is unlocked there.
- **Spot select is a globe you spin**, with locked spots visible, a panel for the selected spot, and the player's
  level and progress to the next level at the top.
- Whether anything about breaks is paid: **deferred** by the owner.

**Proposed.** Wave sizes from 3 ft at Newport to 25 ft at Mavericks, each step asking for more from the surfer.
The split into easy, medium and hard above is Claude's.

**Current state.** Only Newport and a barrel test scene exist as playable data.

## 12. Screens

**Decided.** Title screen where one tap starts a wave. Globe for spot select. Paint-window customisation screen.
The speed meter must make sense to the player.

**Decided (2026-12-05).** The game opens with the Created Good Technologies studio intro: an old portrait TV with
rabbit ears flips through three dead channels (static, colour bars, a scrambled picture), goes black, and half a
second later the owner's hand-drawn "Created Good" flickers on, reading "Creator Go d" for the first flickers, then
"Created Go d", and ends as "Created Good" when the missing O catches on a bright flare, with a choir swell and no
chime. The owner approved the rendered film as final (`art/intro/created-good-ident.mp4`, source in `tools/art/intro`).

**Proposed.** Minimal HUD in play, following the art reference.

## 13. Real people, brands and places

**Decided.** No real surfers' names or likenesses and no real brands without a licence. Real place names are used
for breaks. Styles and stances can be inspired by real surfing.

**Proposed.** The owner's own label is the one brand that could appear on shorts and boards without a licence.

## 14. Things Claude is unsure the owner wants

Ask before building on any of these.

**Owner answers, 2026-12-07** (after choosing to build the full game: career, packs, store):

- **Stats:** start with Technique, Stoke and Style only. **Style also unlocks better animations.** (Air and Nerve
  are not being built for now.)
- **Paying:** coins are earned only in the beta. Real-money coin purchases come at launch.
- **Boards:** Common, Uncommon and Rare boards are fixed designs. Epic and Legendary are random (as decided).
- **Cosmetics:** take inspiration and best practice from other games.
- **Saves:** on the phone only for now. Accounts come at launch.
- **Campaign:** a break unlocks when the player reaches its level and scores a perfect 10 (one ride of 10.0 points
  or more) at the break before. No barrel goals at the small breaks. The biggest break unlocks at level 25.
  Built in `data/campaign.json`; the levels between are provisional.
- Still open: which breaks are built first.

1. **What breaks cost, if anything.** Deferred by the owner.
2. **Air and Nerve**: approved in principle, but the names and the level cap of 40 were never confirmed one by one.
   **Paddle** was floated as an attribute for the lineup and overlaps with Nerve's job of gating bigger waves.
3. **Common, Uncommon and Rare boards**: fixed designs, or generated like Epic and Legendary?
4. **Rare big waves in the lineup**: see section 4a.
5. **Barrels.** Decided on 2026-12-05 (sections 4, 5 and 6). Still open: which of the chosen breaks are barrel
   waves and how often each throws, how the barrel's provisional numbers feel on the phone, and whether a pull-in
   that draws a lined-up rider into the pocket is what the owner means by "pull in".
6. **Campaign**: how it is structured and what unlocks a break. **Competitive mode**: what it is, and how random
   lineup waves stay fair in it.
7. **Which cosmetic categories ship first**, and when Legendary sci-fi outfits arrive given "normal surf gear first".
8. **The Consolidated Game Brief (D1–D15)** named in the original kickoff was never supplied.
9. **Midlength**: listed by the owner among the four free classes on 2026-12-04; not separately stated as final.
10. **Real-surfer details** such as a specific pro's haircut: the owner floated it; it runs into the licence rule.
11. **Selling to younger players and in countries that restrict paid random items**: not discussed.
12. **Smooth airs versus "tricks are flicks"**: the build lets an air launch without a flick. Keep both, or only the
    left-then-up gesture?
13. **Motion capture.** The owner asked for research into capture tools and a Blender pipeline. The code rig he then
    approved does not use either. Whether capture is still wanted is open.

## 15. Ideas that were replaced

Do not revive these without asking.

- Holding the left or right side of the screen to lean; keyboard double-taps as the main control.
- Timed hold-and-release control from the original kickoff; "free steering permanently removed"; "longboarding removed".
- Side-view camera.
- Godot as the engine; the web wrapper as the shipped product.
- Fins as gear.
- Four rarities; colour free on everything; rare hairstyles in packs.
- Landscape play; tails and noses changing performance; packs that are earned only.
- A forward limit of 16 m; pumping judged by steep heading swings; a pause in the middle of the turn's swing.
- Board classes as something to unlock or buy (all four are free from the start).
- AI image generators or a Blender rebuild for the rider sprites (the code rig is used instead).
- Locked spots on the globe selling a paid version (now deferred, with breaks unlocking through the campaign).

## 16. Where the detail lives

| What | Where |
| --- | --- |
| Project rules for any AI working in the repo | `AGENTS.md` |
| Day-by-day record of the owner's direction | `briefs/owner-direction-2026-12-04.md` |
| Art bar, globe screen, customisation screen | `art/style-target.md` |
| Boards | `briefs/boards.md`, `tools/art/boards.py`, `art/boards/` |
| Cosmetics, rarities, breaks | `briefs/cosmetics-and-breaks.md` |
| Stats, gear, packs | `briefs/progression-and-gear.md` |
| Packs research doc | https://claude.ai/artifact/JH5UUDBYU9WTmhTMTCKgdd |
| Skills, levels and board performance doc | https://claude.ai/artifact/86UswuDThZAjC8VPxoBhZ7 |
| Market evaluation | `reports/2026-12-04-eval-surf-exe-v2.md` |
| Rules and data | `prototype/sim/free.js`, `data/free.json`, `game/SurfCore` |
| Rider sprite tool and its brief | `briefs/sprite-pipeline-brief.md`, `tools/art/sprites/` (branch `art/sprite-tool`) |
| Surfing moves and animation research | `reports/surf-moves-and-animation.md` |
