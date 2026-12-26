# Ronin WorldKit: status

Updated 2026-12-26. Status: **alpha** (0.2.0). Independent review: **verified with issues** (see
[VERIFICATION.md](VERIFICATION.md), which also records the wave-3 pass of 2026-12-26).

All nine required features (heightmaps, biomes, rivers, climate, terrain, settlements, resource
distribution, deterministic seeds, Godot integration) are implemented and exercised by tests, the
benchmark, the examples or the captures. Everything ran on Windows 11 with Godot 4.5.1. One RONIN game,
`ronin-kingdoms`, uses the addon for its valleys; it has not run on Linux or macOS.

## Evidence

| What | Result | Where |
|---|---|---|
| Tests | 72 passed, 0 failed, 0 skipped (68 before wave 3), in the editor binary and in a Windows release export; the last one is a live check of the inspector preview's refresh | `tests/last-run.txt`, `docs/screenshots/15-tests-wave3-termshot.png` |
| Benchmark (min of 3, wall) | builder: 256: 1.04 s · 512: 4.24 s · 1024: 16.95 s; same hashes, 1 hash per size over 3 runs. Release export against the debug binary (one session, shared machine): 512 4.0 s against 5.1 s, 1024 19.3 s against 21.3 s, same hashes. 2048 and 4096 once each: 156 s and 515 s | `docs/BENCHMARKS.md`, `VERIFICATION.md` |
| The adopting games' sizes | 128 x 80 to 320 x 200 in 0.25 to 1.7 s, 256 x 160 in 0.8 s (debug build, min of 3) | `tests/measure_game_sizes.gd`, `docs/ADOPTION.md` |
| Demo captures | 7 views, 3 worlds, hover readout; a re-run of the tour gave pixel-identical map plates (review) | `docs/screenshots/01-07, 13, 14` |
| Demo input | keys 1-7, G, N, five slider drags, view button, layer check box, Export PNG, GENERATE and the hover readout of a land, a river and a sea cell, driven by real input events: 29 checks passed in two of three runs on 2026-12-26; the other run failed three clicks (open low, VERIFICATION.md) | `tests/demo_input_tour.tscn` |
| Editor | inspector preview in the real editor | `docs/screenshots/08-editor-inspector-preview.png` |
| Examples | all five run (minimal_generate, bake_layers, heightmap_import, tilemap_world, make_presets); TileMapLayer scene captured in its window | `docs/screenshots/11`, `12` |

## Wave 3 (2026-12-26): release 0.2.0

* `addons/ronin_worldkit/` carries `LICENSE` and `THIRD_PARTY_NOTICES.md`; so does the addon archive
  `builds/ronin-worldkit/ronin-worldkit-0.2.0-addon.zip`.
* An unknown `stop_after` is refused (one error, null) instead of running every stage.
* The river-name key keeps 24 bits for the index (20 collided past 1,048,575 rivers).
* `settlement_edge_cells` keeps towns off the map's border on request; the default 0 keeps every world.
* Measured instead of guessed: the bucket-queue fill (at most 0.09 m above an exact Priority-Flood), a
  release export, 2048 and 4096 grids, and the adopting games' grid sizes.
* The golden cases pin the world names; the demo's input check asserts the hover readout; a live check
  runs the inspector preview's refresh.
* Run from a release export, the test runner and the benchmark no longer write their report into the
  working folder (a run from the repository folder replaced `tests/last-run.txt`).
* No world changed: every golden hash and the benchmark hashes are those of 0.1.0's review commit.
* `docs/ADOPTION.md` is the step-by-step guide for the seven games of wave 3.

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

## Not verified

* Linux, macOS, mobile and Web (the CI workflow is written but has never run): cross-platform
  determinism is the open medium issue.
* The editor inspector plugin hook itself (Godot cannot make editor classes outside the editor); the
  preview's refresh is covered by the live check with a stand-in inspector.
* The exported demo was not played; the release export ran the tests and the benchmark.

## Next steps

1. Run the CI workflow on Linux and compare the golden hashes.
2. Settlement sites that stay put across resolutions.
3. Faster erosion and routing.
4. Small cells (rain and river thresholds for 0.1 km cells, asked for by Kingdoms).
5. Regions or provinces with adjacency, for strategy games (see `docs/ADOPTION.md`).

See `ROADMAP.md` for the longer list, `docs/DECISIONS.md` for the choices made so far and `VERIFICATION.md`
for the open issues.
