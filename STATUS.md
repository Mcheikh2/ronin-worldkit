# Ronin WorldKit: status

Updated 2026-12-25. Status: **alpha** (0.1.0). Independent review: **verified with issues**
(see [VERIFICATION.md](VERIFICATION.md)).

All nine required features (heightmaps, biomes, rivers, climate, terrain, settlements, resource
distribution, deterministic seeds, Godot integration) are implemented and exercised by tests, the
benchmark, the examples or the captures. Everything ran on Windows 11 with Godot 4.5.1. The addon has not
been used in a game yet, has not run on Linux or macOS, and no exported build exists.

## Evidence

| What | Result | Where |
|---|---|---|
| Tests | 68 passed, 0 failed, 0 skipped in 10.0 s (64 before the review; the review reproduced them, also from a fresh clone after `--import`) | `tests/last-run.txt`, `docs/screenshots/review-tests-termshot.png` |
| Benchmark (min of 3, wall) | builder: 256: 1.04 s · 512: 4.24 s · 1024: 16.95 s; review re-run: 1.06 s · 4.15 s · 16.73 s; same hashes, 1 hash per size over 3 runs | `docs/BENCHMARKS.md`, `docs/benchmark-last-run.txt`, `VERIFICATION.md` |
| Demo captures | 7 views, 3 worlds, hover readout; a re-run of the tour gave pixel-identical map plates | `docs/screenshots/01-07, 13, 14` |
| Demo input | keys 1-7, G, N, five slider drags, view button, layer check box, Export PNG and GENERATE driven by real input events: 25 checks passed | `tests/demo_input_tour.tscn`, `docs/screenshots/review-input-*.png` |
| Editor | inspector preview in the real editor | `docs/screenshots/08-editor-inspector-preview.png` |
| Examples | all five run (minimal_generate, bake_layers, heightmap_import, tilemap_world, make_presets); TileMapLayer scene captured in its window | `docs/screenshots/11`, `12` |

## Fixed by the review (2026-12-25)

* Rivers were drawn across the dry beds of closed salt lakes (65 river cells in the dry-highlands preset).
  The fix changes worlds with salt flats; the golden hashes and documented worlds are unchanged.
* A biome table saved in its own `.tres` was shared between the params, every world and the preview.
* Invalid sizes (width 0, a negative side, map width 0 km) produced broken worlds after dozens of errors.
  They are now refused with one error (`WorldKitParams.validate()`).
* Null entries in a biome table crashed the biome baker and the TileMapLayer painter.
* The README lacked the import step that a fresh clone needs before anything runs. Screenshot 05's caption
  was wrong. The demo and tests had warnings of the kinds the project turns on.

## Wave 2 fixes (2026-12-25)

* The demo project imports on one thread: Godot 4.5.1's default threaded import crashed in 2 of 6
  first imports of fresh clones whose Godot home held a copy of a used one, and none of 12 crashed
  on one thread (`VERIFICATION.md`, "Wave 2 fixes"). The addon's own files are unchanged.
* A fresh clone of the fix imported (exit 0, 6.8 s) and passed all 68 tests; the demo started
  headless without errors.

## Not verified

* Linux, macOS, mobile and Web (the CI workflow is written but has never run).
* Release-export speed (no export templates on this machine).
* The preview's automatic refresh after an inspector edit.
* Grids above 1024 x 1024.

## Next steps

1. Run the CI workflow on Linux and compare the golden hashes.
2. Settlement sites that stay put across resolutions (and off the map's outermost cells).
3. Faster erosion and routing.
4. Regions or provinces with adjacency, for strategy games (see `docs/ADOPTION.md`).

See `ROADMAP.md` for the longer list, `docs/DECISIONS.md` for the choices made so far and `VERIFICATION.md`
for the open issues.
