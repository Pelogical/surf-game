# SURF.EXE — Decisions brief

As of 2026-12-04, updated the same day after round 19. Written from the full working conversation with the owner (Jack). This is the single place to read
what has been settled. Detail and history live in the files listed at the end.

**How to read the labels**

- **Decided** — the owner said it. Build to it.
- **Approved in principle** — proposed by Claude, and the owner said he liked it. Numbers are still starting values.
- **Proposed** — Claude's suggestion, not yet confirmed by the owner.
- **Unsure** — collected in section 14. Ask before building on these.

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
ported to a tested Swift package (`game/SurfCore`). The native game view, menus, art and sound are not built. A
Capacitor wrapper exists only as a stopgap for putting a build on the owner's own phone.

## 4. Controls and feel

**Decided.**

- **One thumb.** Wherever the thumb lands is neutral. Drag one way to climb the wave, the other to drop. The further
  the drag, the harder the turn, on a curve.
- **Tricks are flicks**: a turn at the top, a carve the other way, an air. The mental model is a skate or snowboard
  half-pipe with the wave face as the wall.
- **Top turn**: carve up, start it about two thirds of the way up, the surfer finishes the turn and you get control
  back at the top. Too late and you go over the top and fall. Too early and you turn under the lip for fewer points.
- **Holding through the turn** drags it out, down and around (the classic cutback / roundhouse). It needs room; without
  room you end in the white water.
- **Airs are timed off the lip.**
- **After a trick you are returned to the slot** automatically.
- **Stay connected to the wave.** A soft assist keeps you from getting too far ahead or detached. The movement space
  has a boundary that should not feel restrictive.
- **Speed**: you gain it dropping down the face and by charging through a wide bottom turn. Going back and forth,
  linking turns, is the most fun way to build speed and is how big tricks get set up.
- **Speed decides trick size.** The speed you carry sets which tier of move you get; top speed gives the rarest.
- **Pumping is going back and forth.** Each change of direction gives a little boost, and linked changes give more.
  Tapping to pump is removed.
- **The flats punish you.** Out in the flats you lose speed fast unless you pump. If the white water catches you, the
  ride is over.
- **Forward limit.** You cannot outrun the wave past a set distance ahead of the white water. The limit sits far
  enough out to leave room for big carves and cutbacks.
- **Hand or butt drag** to slow down exists (second finger today).
- Turns should stay tight and in one spot, with the animation really shown.

## 5. Camera and look

**Decided.**

- Over-the-shoulder, three-quarter view from behind the surfer. Side view is abandoned.
- Camera sits a bit further out, higher, and closer to shore than the first version, for visibility.
- Barrel camera should eventually look down the line.
- **Art bar**: a specific portrait pixel snowboarding game is "the perfect example" and "the minimum" for players to
  care about their character. As Claude read that reference: a detailed, shaded, outlined character about a quarter
  of the screen tall whose clothing reads piece by piece, a ground shadow, detailed scenery, almost no HUD.
  Details in `art/style-target.md`.
- Visible spray on turns.

## 6. Animations

**Decided.**

- Every animation has a fixed completion time and a fixed distance covered. Players learn them and pick their own set
  to build a personal style.
- One turn animation is chosen per speed tier.
- The biggest turns need big waves. No massive carves on a 3 ft wave.
- Stance and style are inspired by how real surfers ride.
- Each of the four board classes gets its own animations.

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
- **Epic and Legendary boards are randomly generated.** The game tells you when you are the first to get a combination.
- The **graphic on a board is fixed**. Colour follows the rule in section 9.
- **Fins are dropped for now.**
- Surfboards are the main prize in packs and the hardest thing to get.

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

**Proposed.** Minimal HUD in play, following the art reference.

## 13. Real people, brands and places

**Decided.** No real surfers' names or likenesses and no real brands without a licence. Real place names are used
for breaks. Styles and stances can be inspired by real surfing.

**Proposed.** The owner's own label is the one brand that could appear on shorts and boards without a licence.

## 14. Things Claude is unsure the owner wants

Ask before building on any of these.

1. **What breaks cost, if anything.** Deferred by the owner. (Coins being sold is now decided.)
2. **Is every board class obtainable without paying?** Needed for packs to stay clear of pay-to-win. Not stated.
3. **Air and Nerve**: approved in principle, but the names and the level cap of 40 were never confirmed one by one.
4. **Common, Uncommon and Rare boards**: fixed designs, or generated like Epic and Legendary?
5. **"First to get that combo"** needs an online service. The game has none and backend work was out of scope.
6. **Wave direction.** Real breaks go left or right; the game rides one way today.
7. **Barrels.** Several chosen breaks are barrel waves. Barrel riding is only a test scene.
8. **Campaign**: how it is structured and what unlocks a break. **Competitive mode**: what it is.
9. **Which cosmetic categories ship first**, and when Legendary sci-fi outfits arrive given "normal surf gear first".
10. **The Consolidated Game Brief (D1–D15)** named in the original kickoff was never supplied. Unknown whether it still governs anything.
11. **Midlength**: the owner was leaning toward keeping it; Claude agreed. Not stated as final.
12. **Real-surfer details** such as a specific pro's haircut: the owner floated it; it runs into the licence rule.
13. **Selling to younger players and in countries that restrict paid random items**: not discussed.

## 15. Ideas that were replaced

Do not revive these without asking.

- Holding the left or right side of the screen to lean; keyboard double-taps as the main control.
- Timed hold-and-release control from the original kickoff; "free steering permanently removed"; "longboarding removed".
- Side-view camera.
- Godot as the engine; the web wrapper as the shipped product.
- Fins as gear.
- Four rarities; colour free on everything; rare hairstyles in packs.
- Landscape play; tails and noses changing performance; packs that are earned only.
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
