# Ronin WorldKit

Deterministic procedural world generation for Godot 4.5: terrain, erosion, rivers and lakes, climate, biomes,
resources, settlements and roads from one seed, in typed GDScript.

![Survey plate of a generated world: seed 7, 512 x 512 cells](docs/screenshots/01-relief-seed7-512.png)

*The demo's survey plate of seed 7 (512 x 512 cells, 2400 km across), generated in 4.2 s on a worker
thread. Real capture; see [docs/screenshots](docs/screenshots/README.md).*

WorldKit turns a `WorldKitParams` resource into a `WorldKitData` object: over twenty raster layers
(elevation in metres, temperature in °C, rainfall in mm per year, discharge in m³/s, biomes, resources, site
scores, roads) plus feature lists (lakes, rivers, settlements, roads, deposits). The same params and seed
give a byte-identical world, checked by SHA-256 hashes per stage. It bakes to `Image` and `ImageTexture`,
paints `TileMapLayer`s, previews live in the inspector, and runs on a worker thread.

**Status: alpha (0.1.0).** All features below are implemented and exercised by 68 headless tests, a windowed
input tour of the demo and the captures in `docs/screenshots/`, on Windows only. It has not been used in a
shipped game yet, has not been run on Linux or macOS, and the API may still change before 1.0. An independent
review reproduced the tests, examples and benchmark on 2026-12-25: see [VERIFICATION.md](VERIFICATION.md).

## What it generates

| Stage | What you get |
|---|---|
| Heightmap | fBm terrain with domain warp; continents, single island or archipelago; ridged mountain belts; sea level set by the land fraction you ask for; continental shelf and slope |
| Erosion | thermal (talus) relaxation, implicit stream-power incision that carves dendritic valleys, infill of pits too small to be lakes |
| Climate | temperature from latitude and height, zonal or fixed winds carrying sea moisture inland, orographic rain and rain shadows, potential evapotranspiration, a moisture index |
| Hydrology | every land cell drains (Priority-Flood); lakes at their spill level; closed salt lakes that shrink until evaporation matches inflow, leaving salt flats; discharge in m³/s; Strahler order; named river polylines |
| Biomes | a Whittaker-style table as an editable Resource (by default 14 land biomes plus deep ocean, shallow sea, lake and salt flat); classification is exact |
| Resources | ore and gold in uplifted mountain belts (plus placer gold downstream), stone on steep ground, timber in wet forests, fish on shelves and in large rivers, salt in closed basins and on arid coasts; soil fertility with floodplains; spaced deposits |
| Settlements | a site score from water, fertility, coast, defence and resources; spaced best-first placement; cities, towns and villages with populations and names |
| Roads | a connected network per land mass (Delaunay, minimum spanning tree, detour shortcuts), routed with `AStarGrid2D` over slope and river costs, with bridges |

| | |
|---|---|
| ![Biomes view](docs/screenshots/02-biomes.png) | ![Rainfall view](docs/screenshots/03-rainfall.png) |
| Biomes, with each biome's share of land and the land cells in climate space | Annual rainfall on a log scale: wet windward coast, dry lee interior |
| ![Archipelago, seed 2026](docs/screenshots/06-archipelago-seed2026.png) | ![TileMapLayer view](docs/screenshots/05-tilemap-layer.png) |
| Seed 2026 as an archipelago: road networks stop at the sea | The same world painted into a `TileMapLayer` |
| ![Inspector preview](docs/screenshots/08-editor-inspector-preview.png) | ![TileMapLayer example scene](docs/screenshots/11-tilemap-example-window.png) |
| The inspector preview of a `WorldKitParams` preset, generated on a thread | `examples/tilemap_world.tscn`: biome tiles, river and road tiles, settlement pins |

More: [resources](docs/screenshots/04-resources.png), [1024 x 1024](docs/screenshots/07-relief-seed7-1024.png),
[temperature](docs/screenshots/13-temperature-seed7-1024.png),
[site score with a hovered cell](docs/screenshots/14-sites-hover-seed7-1024.png),
[test run](docs/screenshots/09-tests-termshot.png), [benchmark run](docs/screenshots/10-benchmark-termshot.png),
[example output](docs/screenshots/12-minimal-generate-termshot.png).

## Requirements

* Godot 4.5 (developed and tested with 4.5.1-stable). No other dependency: no GDExtension, no C#, no
  compute shaders.
* The addon renders nothing itself and works headless. The demo uses the GL Compatibility renderer.
* Memory: the layers of a 512 x 512 world take 21.7 MB, of a 1024 x 1024 world 86.7 MB.

## Install

1. Copy `addons/ronin_worldkit/` into your project's `addons/` folder. (Do not copy `addons/ronin_capture/`;
   it is a screenshot tool for this repository's demo.)
2. Optional: enable **Ronin WorldKit** in Project > Project Settings > Plugins for the inspector preview.
   The classes work without the plugin.
3. If you add the folder while the editor is closed, run `godot --headless --path . --import` once (or open
   the editor) so Godot registers the `class_name`s.

## Quick start

```gdscript
extends Node

func _ready() -> void:
	var params := WorldKitParams.new()          # or load("res://my_world.tres")
	params.world_seed = 42
	params.width = 512
	params.height = 512
	var world: WorldKitData = WorldKitGenerator.new().generate(params)
	print(world.name, ": ", world.summary())

	# A shaded relief texture for a map screen or a minimap.
	$Map.texture = WorldKitBaker.texture(WorldKitBaker.relief_image(world))

	# Cells are indexed y * width + x; feature positions are in cell units.
	var capital: WorldKitData.Settlement = world.settlements[0]
	print(capital.name, " (", world.biome_at(capital.cell).display_name, ") at ", capital.position)
```

A 512 x 512 world takes about 4 s, so in a game generate it on a thread:

```gdscript
var thread := Thread.new()
thread.start(func() -> WorldKitData: return WorldKitGenerator.new().generate(params))
# ...later, once thread.is_alive() is false:
var world: WorldKitData = thread.wait_to_finish()
```

Paint it into a `TileMapLayer` (with the built-in swatch tiles, or your own TileSet and each biome's
`tile_atlas_coords`):

```gdscript
var ground := TileMapLayer.new()
ground.tile_set = WorldKitTilePainter.make_swatch_tileset(world.biome_table, 8)
add_child(ground)
WorldKitTilePainter.paint_biomes(world, ground)
```

## Launch the demo and the examples

The repository root is a Godot project whose main scene is the demo. On a fresh clone, import it once first:
the scripts use `class_name`s that Godot registers only when it imports the project, and without that step
every script fails with `Could not find type "WorldKitParams"`.

```sh
godot --headless --path . --import    # once per clone
godot --path .                        # the survey plate: G generates, N picks a new seed, 1 to 7 switch views
```

Change the seed, grid size (256, 512, 1024), shape and the sliders, then press Generate; hover the map to
read a cell. Examples (details in [examples/README.md](examples/README.md)):

```sh
godot --headless --path . -s res://examples/minimal_generate.gd -- --preset=res://examples/presets/island_realm.tres
godot --headless --path . -s res://examples/bake_layers.gd -- --seed=7 --size=512 --out=output/layers
godot --headless --path . -s res://examples/heightmap_import.gd
godot --path . res://examples/tilemap_world.tscn
```

On Windows use the `_console.exe` Godot binary in a terminal to see the printed output.

## Configuration

Everything is in `WorldKitParams`, a Resource you can edit in the inspector and save as `.tres`. Its 47
settings are grouped as World (seed, grid, map width in km), Terrain, Erosion, Climate, Hydrology, Biomes,
Resources, Settlements and Roads; all are listed with their defaults and units in [docs/API.md](docs/API.md).

* **Resolution and extent are separate.** `width` and `height` set the grid; `map_width_km` sets the size of
  the world. A 160-cell preview and a 1024 bake show the same continents.
* **Presets:** `examples/presets/` has a temperate continent, an island realm, a tropical archipelago and dry
  highlands.
* **Your own biomes:** assign a `WorldKitBiomeTable` resource (start from `WorldKitBiomeTable.create_default()`)
  and edit its boxes in temperature, rainfall and elevation. The first box that contains a cell wins; a cell
  outside every box gets the table's first land biome. `validate()` reports empty boxes and missing water kinds.
* **Your own terrain:** `WorldKitGenerator.generate_from_elevation(params, elevation_m)` runs erosion and every
  later stage on a heightmap you supply; `elevation_from_image()` converts a grayscale image.
* **Part of the pipeline:** set `stop_after` on the generator (for example `&"climate"`), or call any stage's
  static `run(world)` yourself.

## Tests and benchmarks

```sh
godot --headless --path . --import                              # once per clone (see above)
godot --headless --path . -s res://tests/run_tests.gd          # exit code = number of failures
godot --headless --path . -s res://tests/benchmark.gd -- --sizes=256,512,1024 --repeats=3 --seed=7
```

Last run, 2026-12-25 on Windows 11: **68 passed, 0 failed, 0 skipped** ([tests/last-run.txt](tests/last-run.txt)).
The tests check determinism (golden hashes written by a separate process), drainage, the lake water balance,
rain shadows, no rivers on dry lake beds, the biome lookup against a brute-force scan, null entries in a biome
table, settlement spacing, road connectivity, the bakers, the TileMapLayer painter, threaded generation, the
preview panel, that a world owns copies of its params and biome table, and that invalid params are refused.

The demo's keys, sliders and buttons have their own check, which needs a window (it is not part of the
headless suite or CI). It sends real key and mouse events, prints 25 PASS or FAIL lines and exits with the
number of failures; the exported PNG goes to `output/tour/`:

```sh
godot --path . --resolution 1600x900 res://tests/demo_input_tour.tscn
```

Benchmark, minimum of 3 runs, Godot 4.5.1 debug editor binary run headless, AMD Ryzen 9 7900X, one thread
(full method and per-stage numbers in [docs/BENCHMARKS.md](docs/BENCHMARKS.md)):

| Grid | Cells | Generation (wall) | Layers in memory |
|---|---|---|---|
| 256 x 256 | 65,536 | 1.0 s | 5.4 MB |
| 512 x 512 | 262,144 | 4.2 s | 21.7 MB |
| 1024 x 1024 | 1,048,576 | 16.9 s | 86.7 MB |

## Platforms

| Platform | State |
|---|---|
| Windows 11 x86-64 | tests, benchmark, demo, editor preview and examples run (2026-12-25) |
| Linux | not run; a CI workflow is written (`.github/workflows/ci.yml`) but has never run |
| macOS, Android, iOS, Web | not run. Nothing platform-specific is used (pure GDScript, no native code), but speed and hash identity there are not verified |
| Exported projects | not made: no export templates were installed on the build machine |

## Limitations

* **Speed.** GDScript on one thread: about 4 s for 512 x 512 and 17 s for 1024 x 1024 on a fast desktop CPU
  in the debug build. Generate at load time or on a thread; release-export speed was not measured.
* **Settlements depend on resolution.** Land and sea agree across grid sizes (99.5 % of cells), but town sites
  and names do not: pick one working resolution per game.
* **Flat, bounded map.** No wrap-around, no sphere, no plate tectonics; latitude changes linearly from the top
  row to the bottom row; climate is a mean year (no seasons).
* **Roads stay on their land mass.** No ferries or sea routes; bridges only where a road crosses a river cell.
* **Determinism is verified on one platform.** Golden hashes were made on Windows x86-64; identity on other
  operating systems and CPUs is designed for but untested.
* **Not covered by tests:** the editor inspector plugin itself and its 0.6 s auto-refresh (Godot cannot
  instantiate editor classes outside the editor; the preview was checked by hand in screenshot 08).
* **Size limits.** A grid may have at most 16,777,216 cells (4096 x 4096) and at most 65,535 settlements,
  because cell and settlement indices are packed into sort keys. `WorldKitParams.validate()` lists what is
  wrong, and the generator refuses invalid params with one error and returns null. The inspector caps
  `width` and `height` at 2048; grids above 1024 x 1024 have not been run.
* **Settlements can sit on the outermost cells** of the map; the demo then draws a city symbol cut by the
  frame (see [VERIFICATION.md](VERIFICATION.md)).
* **Names** are random syllables from a per-seed sound set; some read oddly.
* **No chunked or infinite generation**: hydrology needs the whole map.

## Documentation

[API reference](docs/API.md) · [Architecture](ARCHITECTURE.md) · [Benchmarks](docs/BENCHMARKS.md) ·
[Decisions](docs/DECISIONS.md) · [Adoption in RONIN games](docs/ADOPTION.md) · [Examples](examples/README.md) ·
[Screenshots](docs/screenshots/README.md) · [Roadmap](ROADMAP.md) · [Changelog](CHANGELOG.md)

## Contributing

Bug reports with a seed and params, fixes and presets are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md)
first, in particular the determinism rules: a change that alters generated worlds must regenerate the golden
hashes and say so in the changelog. Everyone taking part follows the [Code of Conduct](CODE_OF_CONDUCT.md).
Security reports: [SECURITY.md](SECURITY.md).

## Licence

MIT, see [LICENSE](LICENSE) (a copy is inside `addons/ronin_worldkit/` so the addon folder carries it). The
demo bundles EB Garamond, IBM Plex Sans Condensed and IBM Plex Mono under the SIL Open Font License 1.1; see
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
