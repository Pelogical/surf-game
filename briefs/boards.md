# Surfboards (owner direction 2026-12-04)

## Decided by the owner

- Four board classes: **shortboard, midlength, gun, longboard**.
- Each board is built from parts: a class, a **tail** (normal, swallow, fish and the other standard surf tails) and a
  **nose** (sharp with rocker, rounded, and so on). The owner's intent is an effectively unlimited number of boards.
- **Epic and Legendary boards are randomly generated** combinations.
- The game tells a player when they are **the first to get that combination**.
- **Colour scheme is customisable by the player. The graphic on the board is not.**
- Art bar: `art/style-target.md` (detailed, shaded, outlined pixel art).

## First concept pass (2026-12-04)

`tools/art/boards.py` draws boards procedurally as pixel art (top view, 1.5 px per inch, light from top left):
4 classes x 4 noses (pointed, semi, rounded, full) x 8 tails (squash, square, round, round pin, pin, swallow, fish,
diamond) = 128 shapes; x 10 fixed graphics = 1,280 boards before colour. Six three-colour schemes are examples of
what a player could pick. Output in `art/boards/`, laid out as seven sheets in the owner's Penpot file
(page "Style + icon + title", below the icon and title screen). The maker's mark on each board is a placeholder
diamond; no real brand marks are used.

These are concept sprites for collection, pack and customisation screens. The in-game board (seen from behind in
perspective, under the surfer) is not drawn yet.

## Open

- Whether nose, tail and class change how the board rides, and by how much (ties to `briefs/progression-and-gear.md`).
- Common and Rare boards: fixed designs, or generated too.
- "First to get that combo" needs an online service that records which combinations have been claimed. The game has
  no server today and `AGENTS.md` lists backend work as out of scope, so this needs the owner's go-ahead when it is built.
- Side rocker is shown in the side-profile sprites; whether rocker is its own selectable part is not decided.
