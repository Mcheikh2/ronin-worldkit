# Adoption in RONIN Labs games

Which code in `games/` could use Ronin WorldKit, how its layers map, and what it would cost. The games were
read, not changed; nothing here has been tried in a game. Read on 2026-12-25.

## Summary

| Game | Own world generation | Fit | What WorldKit would add |
|---|---|---|---|
| `ronin-genesis` | `src/sim/world_gen.gd` (`WorldGen.generate(g, seed, preset)` into a 256 x 160 `WorldGrid`) | good | drainage that always reaches the sea, real lakes, climate in °C and mm, biomes, deposits |
| `ronin-empires` | `src/sim/world_gen.gd` (`WorldGen.generate(seed, size)` builds terrain, then provinces, peoples and realms) | good for the terrain half | lakes and climate-driven rivers, physical climate, eroded relief, settlement sites as province seats |
| `ronin-factory` | `scripts/sim/terrain_gen.gd` (`TerrainGen`, 32 x 32 chunks generated on demand) | no | WorldKit makes one bounded map at once; it cannot generate an endless plain chunk by chunk |
| `ronin-agent-arena`, `ronin-startup-wars` | none found (no world, terrain or noise generation in their GDScript) | n/a | |

## ronin-genesis

Genesis generates a height field, then rain, river flow, fertility, ore and vegetation, and re-runs
`WorldGen.compute_hydrology()` after the player edits terrain (`god_tools.gd`, `simulation.gd`).

| Genesis (`WorldGrid`) | Meaning there | From WorldKit |
|---|---|---|
| `height` | -1..1, sea level 0 | `elevation / max_elevation_m` on land, `elevation / ocean_depth_m` at sea |
| `rain` | 0..1 mean precipitation | `precipitation` (mm/yr) mapped to 0..1, for example `log(P / 10) / log(400)` clamped |
| `flow` | accumulated flow, rivers above `RIVER_FLOW` = 9 | `discharge` (m³/s), rescaled so the river threshold matches, or recomputed by Genesis from the new height |
| `fertility` | 0..1 | `fertility` |
| `ore` | 0..1 | `resource_layers[&"ore"]` |
| presets `continents`, `archipelago` | land 0.40, 0.27 | `Shape.CONTINENTS`, `Shape.ARCHIPELAGO` with the same `land_fraction` |
| preset `pangaea` | land 0.50 | `Shape.CONTINENTS`, `land_fraction` 0.5 and a lower `feature_scale` (not tried) |
| preset `empty_sea` | no land | not covered (`land_fraction` is at least 0.05): keep Genesis's own |

Params for the same grid: `width = 256`, `height = 160`; `map_width_km` sets how large the world feels
(cells are about 9.4 km at the default 2400 km).

What it would fix: `_fill_pits(g, 3)` makes three local passes, so deeper pits survive, and
`_compute_flow` gives a cell with no lower neighbour no receiver (`down[i] = -1`), so river flow stops in
those pits. `WorldKitHydrology.route(elev, ocean, w, h, cell_m)` (Priority-Flood) gives every land cell a
strictly lower receiver, and the full hydrology stage adds lakes at their spill level with a water balance.
For terrain strokes, `route()` alone could replace `_compute_flow`'s routing; it is a static function over
packed arrays. Its cost on 40,960 cells was not measured (the whole hydrology stage took 87 ms on 65,536 cells,
see [BENCHMARKS.md](BENCHMARKS.md)).

Costs: every existing Genesis seed would give a different world, and Genesis tests that pin generated values
would need new expected values. Genesis saves store the grid (`WorldGrid.to_dict()`), so existing saves keep
their world. A full WorldKit run on 256 x 160 should take about 0.6 s in the debug build (estimated from
the 16 µs per cell measured at 256 x 256; not measured at this size).

## ronin-empires

Empires generates terrain in five steps (`_elevation`, `_climate`, `_terrain`, `_coast_distance`,
`_rivers`) and then builds provinces, adjacency, peoples and realms on top of it.

| Empires (`World`) | Meaning there | From WorldKit |
|---|---|---|
| `elev` | -1..1 relative to sea level (land share 0.37 to 0.44) | `elevation` normalised as for Genesis; `land_fraction` 0.37 to 0.44 |
| `temp` | 0..1 | `temperature` (°C) mapped between `pole_temp_c` and `equator_temp_c` |
| `moist` | 0..1 | `moisture` (P / (P + PET), 0..1) |
| `terrain` | `Defs.T`: OCEAN, PLAINS, GRASSLAND, FOREST, HILLS, MOUNTAINS, DESERT, TUNDRA, MARSH, JUNGLE, SAVANNA, TAIGA | a custom `WorldKitBiomeTable` whose land boxes are Empires' classes (HILLS and MOUNTAINS as elevation boxes listed first; MARSH from wet lowland boxes), so `biome` indexes map one-to-one |
| `coast_dist` | signed cells to the coast, negative at sea | `coast_distance` (same sign convention) |
| `flow`, `downstream`, `river_paths` | Priority-Flood from the sea (2048 buckets), flow from moisture, no lakes | `discharge`, `receiver`, `rivers[i].cells` |
| province seats | `_spread_seeds` | optionally `settlements` (cities and towns as capitals and province seats) |

What it would add: lakes and salt lakes (Empires has none and silts small waters away with
`_silt_small_waters`), river discharge from rainfall instead of a moisture proxy, relief cut by erosion,
and rain shadows from a wind model.

Costs: `save_io.gd` rebuilds the world from the seed when it loads a save
(`WorldGen.generate(seed_value, size_name, ...)`), so switching generator would change the world under every
existing save unless saves record which generator made them. Whether the province, people and realm steps
need changes beyond the layer mapping was not checked.
Empires' largest map (320 x 200, 64,000 cells) is about the size of a 256 x 256 WorldKit world, about 1 s.

## ronin-factory

`TerrainGen` builds an endless "soot plain" 32 x 32 chunks at a time and guarantees the starting ores inside
the first claim. WorldKit generates a bounded map in one call and has no chunked mode, so it does not fit.
Nothing to adopt.
