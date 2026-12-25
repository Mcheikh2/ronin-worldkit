# Changelog

All notable changes to this project are written here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses
[Semantic Versioning](https://semver.org/). A change that alters generated worlds for existing seeds is
always listed under "Changed" with the words "changes worlds".

## [Unreleased]

Nothing yet.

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
