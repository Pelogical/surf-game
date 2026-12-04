# /prototype — production gameplay experiments

- `sim/` — the rules engine (integer, 60 Hz). **Not throwaway.** Contract: `briefs/sim-contract.md`.
- `bots/` — Perfect / Expert / Novice bots; inputs only.
- `app/`, `index.html` — browser graybox. The renderer is throwaway.

Run: `python3 -m http.server 8000` from the repo root, open `http://localhost:8000/prototype/`.
`?scene=tube` starts on the tube experiment, `?dev=1` opens developer settings,
`?wave=../data/waves/generated/newport-s1001.json` loads any WaveRecord.

Keys: Space = thumb, Up/Down = aim, R = restart, T = timing ring, D = developer settings.
