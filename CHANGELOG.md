# Changelog

All notable changes to this project are written here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses
[Semantic Versioning](https://semver.org/). A change that alters generated worlds for existing seeds is
always listed under "Changed" with the words "changes worlds".

## [Unreleased]

Nothing yet.

## [0.2.0] - 2026-12-26

Wave 3 (the hygiene pass before the games adopt the addon) and everything that was listed as unreleased
after 0.1.0. Wave 3 changes no world: the golden hashes of the tests (seed 1234, 77 and 2026) and the
benchmark's seed 7 at 512 and 1024 (`e81672de322730a7`, `89bbed536f203508`) are the same as before it, and
so are the world names. The two world changes of the 2026-12-25 review are listed under "Changed" further
down; a game that copied the addon at commit `904b17c` or later already has them.

### Migration from 0.1.0

* `WorldKitGenerator.stop_after` set to a name that is not one of `STAGES` (a typo such as `&"climat"`):
  `generate()` and `generate_from_elevation()` now push one error and return null. 0.1.0 ran every stage
  without a word. An empty `stop_after` and every stage name work as before.
* Invalid params (a side below 1, too many cells, `map_width_km` not above 0, too many settlements, and now
  a negative `settlement_edge_cells`) are refused with one error and null since the review (see "Fixed").
* The two world changes of the review: rivers no longer run across a salt flat, and null entries of a biome
  table are dropped (see "Changed"). Worlds without salt flats crossed by rivers and without null biome
  entries keep their hashes.
* A `WorldKitParams` saved by 0.2.0 with a non-zero `settlement_edge_cells` stores that property; 0.1.0 has
  no such property, so a game still on 0.1.0 that loads the file places settlements anywhere. The default 0
  is not written to the file.

### Changed (wave 3, 2026-12-26)

* River names: the sort key that picks the ten largest rivers to name kept the river's index in 20 bits,
  so past 1,048,575 rivers an index ran into the discharge bits and the wrong river could be named. It now
  keeps 24 bits, enough for any grid `WorldKitParams` accepts (2^24 cells). The order is the same
  (discharge, then index), so every world below that size names the same rivers; the golden names are
  unchanged.

### Fixed (wave 3, 2026-12-26)

* `stop_after` with an unknown stage name is refused instead of running everything (see "Migration").
* Run from a release export, `tests/run_tests.gd` and `tests/benchmark.gd` wrote their report into the working
  folder (`res://` is the exported pack there): a run from the repository folder replaced `tests/last-run.txt`
  or `docs/benchmark-last-run.txt`. In an exported build they now only print.

### Added (wave 3, 2026-12-26)

* `WorldKitParams.settlement_edge_cells` (0 to 64, default 0): no settlement within this many cells of the
  map's edge, so a map drawn to its frame shows every town whole. 0 keeps 0.1.0's placement and hashes.
  `validate()` refuses a negative value.
* `addons/ronin_worldkit/THIRD_PARTY_NOTICES.md` beside the addon's `LICENSE`, so a game that copies only
  the addon folder keeps both; the release archive `ronin-worldkit-0.2.0-addon.zip` holds them.
* Tests: 72 in all (68 before). New: an unknown `stop_after` is refused, the edge margin keeps settlements
  off the border with the same count, the river name key keeps indices past 20 bits, and the golden cases
  record and check the world name (the name is not in the world hash). Of these, the first three fail on
  0.1.0 (the hydrology suite does not compile there, as the key functions do not exist).
* A live check after the suites (`tests/live_checks.gd`): the inspector preview refreshes once, 0.6 s after
  a burst of three edits, to the edited params' world, and ignores edits of another object. The 0.1.0 tests
  never let a frame pass, so this refresh was never run by a test.
* `tests/demo_input_tour.gd` checks the hover readout of a land cell, a river cell and a sea cell, and that
  moving off the map restores the generation line (29 checks, 25 before).
* `tests/measure_fill.gd`: measures how far the bucket queue's fill differs from an exact Priority-Flood
  (at most 0.09 m higher on the four worlds measured; see VERIFICATION.md, "Wave 3").
* `export_presets.cfg` ("Windows Desktop"), committed, so the test suite and the benchmark can be run in a
  release export with `tools/godot-export.sh`.
* `plugin.cfg` says version 0.2.0.
* `tests/measure_game_sizes.gd`: times a full world and a world up to resources at the grid sizes of the games that may adopt the addon (Empires 128 x 80 to 320 x 200, Genesis 256 x 160) and `WorldKitHydrology.route()` alone. Debug build, min of 3: 0.25 s at 128 x 80, 1.6 s at 320 x 200, 0.79 s at 256 x 160, and 60 ms for the routing alone at 256 x 160.
* `docs/ADOPTION.md` rewritten as step-by-step instructions for the games of wave 3: install from the release archive, the save rule for games that regenerate their world from a seed, per-game mappings, and the pitfalls (determinism, save data, performance).
* `docs/DECISIONS.md` D30 to D39 record the wave-3 choices; `docs/screenshots/15-tests-wave3-termshot.png` shows the wave-3 suite.

### Changed (wave 2, 2026-12-25)

* The demo project imports on one thread (`editor/import/use_multiple_threads=false`): Godot 4.5.1's
  default threaded import crashed in 2 of 6 first imports of fresh clones once Godot had run on the
  machine before, and none of 12 crashed on one thread. The addon's files are unchanged.

### Added (wave 2, 2026-12-25)

* `tests/import_trials.sh`, `.gitignore` entries for `.godot-home/` and `.wave2/`, and a CONTRIBUTING
  section on the workspace's isolation helper.

Fixes from the independent review of 2026-12-25 (see `VERIFICATION.md`).

### Changed (review, 2026-12-25)

* Hydrology: cells of a closed lake's dry bed (the salt flat left when the lake shrank) are no longer
  marked as river, so no river is drawn across a salt flat, and a river that reaches a dry bed ends there
  (mouth `SINK`). This **changes worlds** that have rivers onto salt flats. The `dry_highlands` preset
  (512 x 512) had 65 river cells on its dry beds, all with fish; it now has none, 167 rivers instead of 175,
  and its hash changes from `e1418917db62...` to `02cb52d66613...`. The golden hashes, seed 7 at 256, 512
  and 1024, seed 2026 at 512 and the island and tropical presets are unchanged.
* Biomes: a null entry in a biome table (the inspector's "Add Element" makes one) is dropped from the
  world's own copy of the table before classification. This **changes worlds** made with such a table (the
  biome indices no longer count the null entries); the caller's table is not changed.

### Fixed (review, 2026-12-25)

* A biome table saved in its own `.tres` was shared between the params, every world made from them and
  the editor preview (`duplicate(true)` in Godot 4.5 does not copy external sub-resources): an edit to one
  world's table changed the others, and the biome stage built the lookup on the shared object from worker
  threads. `WorldKitData.setup()` and `WorldKitParams.duplicate_for_size()` now use
  `duplicate_deep(Resource.DEEP_DUPLICATE_ALL)`.
* Invalid params (width 0, a negative side, map width 0 km) no longer produce dozens of script errors or a
  half-built world with a hash: the generator pushes one error and returns null.
* `generate_from_elevation()` with an array of the wrong size relied on an `assert`, which release exports
  strip; it now pushes an error and returns null. `elevation_from_image()` returns an empty array for a
  null or empty image.
* The inspector preview says why it cannot preview (invalid params, or a failed generation) instead of
  failing silently.
* A null entry in a biome table made `WorldKitBaker.biome_image()`, `WorldKitTilePainter.make_swatch_tileset()`
  and `paint_biomes()` fail with script errors (see "Changed").
* The demo and the tests had warnings of the three kinds the project turns on (unsafe method and property
  access on `Node`, `Variant` and `VBoxContainer`); all 51 scripts now pass `--check-only` with those
  warnings raised to errors.

### Added (review, 2026-12-25)

* `WorldKitParams.validate()` (also catches a width and height whose product overflows 64 bits),
  `WorldKitParams.MAX_CELLS` (2^24) and `WorldKitParams.MAX_SETTLEMENTS` (65,535).
* Tests: no rivers on dry lake beds, a world owns copies of an external biome table, invalid params are
  refused, null biome entries are dropped (68 tests). The test framework gains `expect_error()` for tests
  of error paths.
* `tests/demo_input_tour.tscn`: drives the demo with real key and mouse events (view keys, the five
  sliders, G, N, a view button, a layer check box, Export PNG, GENERATE) and checks each result. It needs a
  window, so it is not part of the headless suite.
* Demo: `export_dir` (default `user://exports`) and `last_export_path` on the survey plate.
* Doc comments on the public functions that lacked them (each stage's `run`, `WorldKitBiome.make`,
  `WorldKitData.index`, `cell_xy`, `in_bounds`).

## [0.1.0] - 2026-12-25

First version. Not tagged or published anywhere; the repository has no remote yet.

### Added

* `WorldKitParams` resource (47 settings in nine groups) and `WorldKitGenerator` with eight stages:
  heightmap, erosion, climate, hydrology, biomes, resources, settlements, roads.
* Heightmap: fBm with domain warp, continent, island and archipelago masks, ridged mountain belts, sea
  level by quantile, shelf and slope bathymetry, signed coast distance.
* Erosion: thermal (talus) relaxation, implicit stream-power incision (Braun and Willett 2013), sediment
  infill of pits too small to be lakes.
* Climate: temperature from latitude and lapse rate, zonal or fixed winds, moisture advection with
  orographic rain and rain shadows, potential evapotranspiration, moisture index.
* Hydrology: Priority-Flood routing over a bucket queue, lakes at spill level with a water balance,
  closed salt lakes and salt flats, discharge in m³/s, Strahler order, named river polylines.
* Biomes: a Whittaker-style table as an editable Resource, classified through an exact lookup table.
* Resources: ore, gold, stone, timber, fish and salt layers, fertility, spaced deposits.
* Settlements: weighted site score, spaced best-first placement, city, town and village ranks, populations,
  names.
* Roads: Delaunay candidates per land mass, minimum spanning tree with a completion pass, detour shortcuts,
  `AStarGrid2D` routing over slope and river costs, bridges.
* Determinism: one derived seed per stage, SHA-256 hash per stage and per world, golden hashes in the tests.
* `generate_from_elevation()` and `elevation_from_image()` to run the pipeline on your own terrain.
* `WorldKitBaker` (float heightmap, hillshade, hypsometric tints, biome and layer images) and
  `WorldKitTilePainter` (`TileMapLayer` painting by biome or by any picker, swatch TileSet).
* Editor plugin: a threaded live preview in the inspector of every `WorldKitParams`.
* Demo: a survey-plate map viewer with seven views, threaded generation and a scripted capture tour.
* Examples: minimal generation, layer baking, heightmap import, a TileMapLayer scene, four presets.
* Tests: 64 tests in 11 suites; a benchmark script.
