# Repository baseline (recorded 2026-12-04, before production work)

- Default branch: `main`
- Commit: `db3f96e72a8397f6b5dcdd44dfa4e45a005c6bf8` ("Regression test gesture climb, snap boost and deterministic replay across breaks")
- Only branch on the remote: `main`
- Files: `README.md` (35 lines), `engine.js` (165), `engine.test.js` (44), `index.html` (224). No subdirectories, no package.json, no vercel.json.
- Deployment: static site, Vercel, repository homepage `https://surf-game-flame.vercel.app`. No build step; Vercel serves the repo root, so `/index.html` is the entry point.
- Existing tests: `node engine.test.js` exits 0 and prints benchmark JSON (Node v22). The README records unmet experimental targets (for example T6 36/50); those are reported by the script as data, not as assertion failures.

## Preservation

- Root files are untouched on `production`, so merging later cannot break the current deployment.
- `lab/water-lab-0.0.5/` is a byte-for-byte archive copy of the four root files at the commit above. `node lab/water-lab-0.0.5/engine.test.js` passes.
- New work lives under `/prototype`; a Vercel deployment of this branch serves it at `/prototype/`.
