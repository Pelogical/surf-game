# Progression, gear and packs (owner direction 2026-12-04; model below is a proposal, not approved)

## What the owner has decided

- **Packs.** Opening a pack gives gear. Surfboards are the main prize and the rarest, hardest items to get.
  Packs also give boardshorts, rare hairstyles and head accessories (separate from the basics everyone has), and fins.
  Packs are meant to be a big part of the game. Later, players can also spend in-game coins.
- **What matters most:** working out how the character's in-game stats, their board setup and their fin setup fit
  together, alongside many cosmetic options.
- **Fins change performance "a bit".**
- **Tone.** Everything starts as normal surfing gear: lots of boardshorts, wetsuits as an option, a wetsuit hood as a
  head accessory. Really rare novelty items (example given: a shark-head hat) come later.
- Related, already recorded: surfer stats skill / speed / style, selectable turn animations per speed tier, player
  level with a progress bar, globe spot-select with locked spots, customisation screen (`art/style-target.md`).

## Proposed model (awaiting owner approval; nothing below is implemented)

Three layers decide how the surfer rides. Cosmetics are a fourth layer with no effect on riding.

| Layer | Comes from | What it changes | Existing rules it would feed |
| --- | --- | --- | --- |
| Surfer | Levelling up through play | skill (tighter turns), speed (more drive from the wave), style (wider timing window) | `stats` block in `data/free.json`, already working |
| Board | Packs (rarest) | The board's character: top speed, how fast it pivots, drive through the bottom turn, and which wave sizes it suits | `vCapMmps`, `dragK`, `turnRate`, `charge`, and animation `minWaveHeightMm` |
| Fins | Packs | Small trims on the board: drive, hold (speed kept through a turn), release (looseness, pop for airs) | `charge`, trick `speedKeepQ10`, `turnRate`, `air.vzQ10` |
| Cosmetics | Basics free; rarer ones from packs | Looks only: boardshorts, wetsuit, hair, head accessory, board art | none |

Rules of the model:

1. Every item is a row of integers in a data file (`data/equipment.json`), added to the base numbers when a ride
   starts. No item needs its own code.
2. Each layer has a capped range so gear shifts feel without deciding the score: proposal is boards within about
   +/-10% of base on any one number, fins within about +/-4%.
3. Boards are trade-offs, not straight upgrades: a board that is faster pivots slower, and so on. Rarity buys a better
   trade-off and a look, inside the cap.
4. Board type ties to wave size, which the game already enforces for big turn animations: small-wave boards for
   Newport-size surf, longer boards for the big spots on the globe.
5. The Swift core and the JavaScript rules take the same equipment data, and the fixtures cover rides with gear on.

## Open decisions

- Board types and how many of each rarity at launch.
- Fin templates (thruster / twin / quad are candidates) and their numbers.
- What is in a pack, the odds, and whether packs are earned, bought, or both.
- Coins: how they are earned and what they buy.
- Whether gear stats count on a shared leaderboard or boards are normalised there.

## Store rule that applies to packs

Apple's App Review Guideline 3.1.1 requires apps that sell randomised virtual items to show the odds of receiving each
type of item before purchase (developer.apple.com, checked 2026-12-04). Apple's age-rating questionnaire also lists
loot boxes under chance-based activities. Some countries restrict paid random items further; not researched yet.

## Research doc (2026-12-04)

Packs, rarity, pity, duplicates, coins, pay-to-win rule, regulation and pacing estimates are written up in the doc
"SURF.EXE — Packs, rarity and progression: research and design": https://claude.ai/artifact/JH5UUDBYU9WTmhTMTCKgdd
Headline proposals (not approved): packs earned only, never sold at launch; 3 items per pack; odds 68/24/6.5/1.5;
board in 5% of packs; guarantees (Epic+ in 10 packs, Legendary in 40, board in 25, Legendary board by 12th board);
no duplicates of Epic+ or boards; coins buy specific items from a rotating shop; rarity bonus off in competitive mode.

## Update 2026-12-04 (round 15): skills, levels, boards

Owner direction:
- Going back and forth (linked turns) is the most fun way to build speed and should be the way big tricks are set up.
- Level up -> one token, placed on a stat. Named by the owner: **technique** (turn tightness; also unlocks new
  animations for purchase) and **stoke** (speed), "maybe a few more".
- Stat differences can be small but must scale so an un-upgraded player struggles at the bigger breaks.
- Wants animations for each of the four board classes.
- **Fins are dropped for now.** The fin layer in the model above is on hold.
- Board classes shortboard, midlength, gun, longboard; fish treated as a tail option, not a class (owner leaning this
  way; Claude agreed when asked).
- How much play a level takes is to be decided later.

Design doc with research (proposals, not approved, nothing built):
"SURF.EXE — Skills, levels and board performance": https://claude.ai/artifact/86UswuDThZAjC8VPxoBhZ7
Headline proposals: five stats x ten ranks (Technique, Stoke, Style, Air, Nerve; the last three are Claude's
suggestions); unlocks every second rank; level cap 40 with 50 ranks on offer; stats never sold; breaks in five size
tiers each demanding ~6-28% more than Newport; linked-turn flow bonus; XP curve 3 x level^1.3 waves per level.
Conflict recorded: the kickoff removed longboarding; the owner's current direction includes a longboard class.
- Owner addition (2026-12-04): Technique also gives **control back sooner after a manoeuvre**. Owner approved the
  five-stat design in principle ("i love what you've come up with here"). In the rules this maps to the hand-back
  delay after a trick (`slot.returnTicks` and the end of each animation).
- Owner addition (2026-12-04): **Style also speeds up levelling and earns more coins.** Consequence to tune for: a
  stat that raises XP and coin income pays for itself, so it will tend to be taken first unless its bonus is small.
