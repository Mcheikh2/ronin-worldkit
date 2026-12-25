# Changelog

All notable changes to this project are written here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses
[Semantic Versioning](https://semver.org/). A change that alters generated worlds for existing seeds is
always listed under "Changed" with the words "changes worlds".

## [Unreleased]

### Changed (wave 2, 2026-12-25)

* The demo project imports on one thread (`editor/import/use_multiple_threads=false`): Godot 4.5.1's
  default threaded import crashed in 2 of 6 first imports of fresh clones once Godot had run on the
  machine before, and none of 12 crashed on one thread. The addon's files are unchanged.

### Added (wave 2, 2026-12-25)

* `tests/import_trials.sh`, `.gitignore` entries for `.godot-home/` and `.wave2/`, and a CONTRIBUTING
  section on the workspace's isolation helper.

Fixes from the independent review of 2026-12-25 (see `VERIFICATION.md`).

### Changed

* Hydrology: cells of a closed lake's dry bed (the salt flat left when the lake shrank) are no longer
  marked as river, so no river is drawn across a salt flat, and a river that reaches a dry bed ends there
  (mouth `SINK`). This **changes worlds** that have rivers onto salt flats. The `dry_highlands` preset
  (512 x 512) had 65 river cells on its dry beds, all with fish; it now has none, 167 rivers instead of 175,
  and its hash changes from `e1418917db62...` to `02cb52d66613...`. The golden hashes, seed 7 at 256, 512
  and 1024, seed 2026 at 512 and the island and tropical presets are unchanged.
* Biomes: a null entry in a biome table (the inspector's "Add Element" makes one) is dropped from the
  world's own copy of the table before classification. This **changes worlds** made with such a table (the
  biome indices no longer count the null entries); the caller's table is not changed.

### Fixed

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

### Added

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
