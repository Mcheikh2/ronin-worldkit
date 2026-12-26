# Ronin WorldKit API

Everything lives under `addons/ronin_worldkit/` and is typed GDScript with `class_name`s, so the classes are
available everywhere once the folder is in your project (the editor plugin is optional). Godot 4.5.

```gdscript
var params := WorldKitParams.new()          # or load("res://my_world.tres")
params.world_seed = 42
var world: WorldKitData = WorldKitGenerator.new().generate(params)
print(world.name, " ", world.summary())
```

Conventions used everywhere:

* A layer is a packed array of `width * height` cells, row-major, `i = y * width + x`, row 0 is north.
* Positions of features (`points`, `position`, `center`) are in **cell coordinates**: the centre of cell
  `(x, y)` is `(x + 0.5, y + 0.5)`. Multiply by your tile size to get pixels.
* Physical units: metres, kilometres, °C, mm per year, m³/s. One cell is `params.map_width_km / width` km.
* Packed arrays are shared by reference in Godot 4. `duplicate()` a layer before editing one you do not own.

## WorldKitParams (Resource)

Every setting of one world, editable in the inspector and savable as `.tres`. The same params, seed
included, give a byte-identical world (see `world_hash`). `width` and `height` set the resolution only; the
physical extent is `map_width_km`, so a small preview and a large bake describe the same continents.

| Group | Property | Default | Meaning |
|---|---|---|---|
| World | `world_seed: int` | 1 | master seed; every stage derives its own seed from it |
| | `width`, `height: int` | 512, 512 | grid size (16 to 2048) |
| | `map_width_km: float` | 2400 | physical width of the map |
| Terrain | `shape: Shape` | CONTINENTS | `CONTINENTS`, `ISLAND`, `ARCHIPELAGO` |
| | `land_fraction` | 0.42 | share of cells above sea level (sea level found by quantile) |
| | `feature_scale` | 1.0 | higher = smaller, more numerous land masses |
| | `noise_octaves` | 7 | fBm octaves |
| | `warp_strength` | 0.55 | domain warp (bends coasts and ranges) |
| | `edge_falloff` | 0.55 | how strongly the border is pushed under the sea |
| | `mountain_strength` | 0.85 | height of the ridged mountain belts |
| | `max_elevation_m`, `ocean_depth_m` | 4200, 4800 | highest land, deepest sea |
| | `elevation_curve` | 1.45 | exponent on land heights (above 1: wider lowlands, sharper peaks) |
| Erosion | `erosion_iterations` | 5 | stream-power iterations |
| | `erosion_strength` | 0.05 | incision strength per iteration |
| | `thermal_iterations`, `talus_angle_deg` | 3, 33 | talus relaxation |
| Climate | `latitude_north_deg`, `latitude_south_deg` | 60, 24 | latitudes of the top and bottom rows |
| | `equator_temp_c`, `pole_temp_c` | 27, -24 | sea-level mean annual temperatures |
| | `lapse_rate_c_per_km` | 6.5 | cooling with height |
| | `wind_mode: WindMode` | ZONAL | `ZONAL` (trade winds, westerlies, polar easterlies) or `FIXED` |
| | `wind_from_deg` | 270 | FIXED mode: direction the wind comes from (270 = west) |
| | `rainfall_scale`, `orographic_strength` | 1.0, 1.0 | overall rain; extra rain on rising air |
| Hydrology | `river_threshold_m3s` | 40 | discharge above which a cell is a river |
| | `lake_min_depth_m`, `lake_min_area_km2` | 6, 120 | smaller depressions are filled with sediment |
| | `evaporation_scale` | 1.0 | lake evaporation (higher = more closed salt lakes) |
| Biomes | `biome_table: WorldKitBiomeTable` | null | null = built-in Whittaker-style table |
| Resources | `resource_abundance`, `deposit_spacing_km` | 1.0, 90 | density scale; spacing of deposits of one kind |
| Settlements | `settlement_count`, `city_count`, `town_count` | 36, 4, 12 | best sites become cities, then towns, then villages |
| | `settlement_spacing_km` | 110 | minimum distance between settlements |
| | `weight_water`, `weight_fertility`, `weight_coast`, `weight_defense`, `weight_resources` | 1, 1, 0.6, 0.35, 0.4 | site score weights |
| | `settlement_edge_cells` | 0 | no settlement within this many cells of the map edge (0 to 64; 0 places them anywhere, as 0.1.0 did). Added in 0.2.0 |
| Roads | `roads_enabled` | true | |
| | `road_detour_factor` | 1.7 | add a shortcut when the network route is this many times the straight line |
| | `road_slope_cost`, `road_river_cost` | 30, 8 | routing penalties |

Methods: `cell_km() -> float`, `duplicate_for_size(new_width: int) -> WorldKitParams` (same extent and
aspect, another resolution; the copy owns its own biome table), `resolved_biome_table() -> WorldKitBiomeTable`,
`validate() -> PackedStringArray` (empty when the params can be generated; otherwise one line per problem:
a side below 1, more than `MAX_CELLS` cells, `map_width_km` not above 0, more than `MAX_SETTLEMENTS`
settlements, a negative `settlement_edge_cells`).

Constants: `MAX_CELLS = 16777216` (2^24, for example 4096 x 4096: cell indices are packed into 24 bits of
the sort keys) and `MAX_SETTLEMENTS = 65535` (settlement indices are packed into 16 bits by the roads stage).
The inspector caps `width` and `height` at 2048. Seed 7 has been generated at 2048 x 2048 (156 s, 347 MB of
layers) and 4096 x 4096 (515 s, 1.39 GB of layers, 2.46 GB peak static memory) in the debug editor binary;
see VERIFICATION.md, "Wave 3".

## WorldKitGenerator (RefCounted)

| Member | |
|---|---|
| `generate(params) -> WorldKitData` | runs every stage. Touches no scene tree and no global random state, so it may run on a worker `Thread`. Returns null after one `push_error` when `params` is null, `params.validate()` reports a problem or `stop_after` names no stage |
| `generate_from_elevation(params, elevation: PackedFloat32Array, uplift := PackedFloat32Array()) -> WorldKitData` | your own terrain (metres, `width * height` values); the noise stage is skipped, erosion and every later stage run. `uplift` (0..1) marks mountain belts for the resource stage. Returns null after one `push_error` for invalid params or an array of the wrong size |
| `static elevation_from_image(image: Image, params, min_m: float, max_m: float) -> PackedFloat32Array` | grayscale image to metres, resized to the params' grid. Returns an empty array after one `push_error` for a null or empty image or invalid params |
| `signal stage_completed(stage: StringName, msec: float)` | after each stage, on the thread that runs `generate` |
| `const STAGES` | `heightmap, erosion, climate, hydrology, biomes, resources, settlements, roads` |
| `stop_after: StringName` | stop after this stage (later layers stay empty). A name that is not in `STAGES` makes `generate` and `generate_from_elevation` return null after one `push_error` (0.1.0 ran every stage) |
| `hash_stages: bool` | SHA-256 after each stage (default true) |

## WorldKitData (RefCounted)

### Raster layers

| Layer | Type | Unit or values | Written by |
|---|---|---|---|
| `elevation` | PackedFloat32Array | metres relative to sea level | heightmap, erosion |
| `uplift` | PackedFloat32Array | 0..1 mountain-belt intensity | heightmap |
| `ocean` | PackedByteArray | 1 = open sea | heightmap |
| `coast_distance` | PackedFloat32Array | cells to the coast, + land, - sea | heightmap |
| `slope` | PackedFloat32Array | rise over run | erosion |
| `temperature` | PackedFloat32Array | °C, mean annual | climate |
| `precipitation` | PackedFloat32Array | mm/yr | climate |
| `pet` | PackedFloat32Array | potential evapotranspiration, mm/yr | climate |
| `moisture` | PackedFloat32Array | P / (P + PET), 0..1 | climate |
| `filled` | PackedFloat32Array | depression-filled surface (water level over lakes), m | hydrology |
| `receiver` | PackedInt32Array | downstream cell; -1 for ocean and off-map outlets | hydrology |
| `drainage_order` | PackedInt32Array | land cells, downstream first (a receiver comes before its donors) | hydrology |
| `discharge` | PackedFloat32Array | m³/s, routed flow on every land cell; cells on a lake or on a closed lake's dry bed carry flow but are never `RIVER` | hydrology |
| `water` | PackedByteArray | `Water.LAND`, `OCEAN`, `LAKE`, `RIVER` | hydrology |
| `lake_id` | PackedInt32Array | lake index + 1 on water, -(index + 1) on a dry salt bed, 0 elsewhere | hydrology |
| `strahler` | PackedByteArray | stream order on river cells | hydrology |
| `biome` | PackedByteArray | index into `biome_table.biomes` | biomes |
| `fertility` | PackedFloat32Array | 0..1 | resources |
| `resource_layers` | Dictionary | `&"ore", &"gold", &"stone", &"timber", &"fish", &"salt"` to PackedFloat32Array 0..1 | resources |
| `site_score` | PackedFloat32Array | 0..1 settlement suitability | settlements |
| `road_mask` | PackedByteArray | 1 = road | roads |

### Feature lists

| List | Element fields |
|---|---|
| `lakes: Array[Lake]` | `id, cells, dry_cells, level_m, area_km2, closed, inflow_m3s, evaporation_m3s, outflow_m3s, outlet, name, center` |
| `rivers: Array[River]` | `cells, points, discharge` (per point), `strahler, mouth` (`Mouth.OCEAN, LAKE, CONFLUENCE, EDGE, SINK`), `name, length_km` |
| `settlements: Array[Settlement]` | `cell, position, name, rank` (`Rank.CITY, TOWN, VILLAGE`), `score, population, coastal, on_river, water_score, fertility_score, coast_score, defense_score, resource_score, landmass` |
| `roads: Array[Road]` | `from_index, to_index` (settlement indices), `cells, points, length_km, bridges, trunk` |
| `deposits: Array[Deposit]` | `kind, cell, position, richness` |

### Other members

`params` (a duplicate of the params used), `width`, `height`, `cell_km`, `name`, `biome_table`,
`stage_msec` (ms per stage), `stage_hashes` (SHA-256 hex per stage), `world_hash` (SHA-256 over the stage
hashes: equal hashes mean byte-identical worlds).

Helpers: `cell_count()`, `index(x, y)`, `cell_xy(i)`, `cell_center(i)`, `in_bounds(x, y)`, `is_dry_land(i)`,
`latitude_of_row(y)`, `sample(layer, pos: Vector2)` (bilinear, cell coordinates), `biome_at(i) -> WorldKitBiome`,
`summary() -> Dictionary`, `static stage_layers(stage) -> PackedStringArray`, `hash_stage(stage)`.

## Biomes: WorldKitBiomeTable and WorldKitBiome (Resources)

A table is an array of `WorldKitBiome` rows. Water kinds (`DEEP_OCEAN`, `SHALLOW_SEA`, `LAKE`, `SALT_FLAT`)
are assigned by hydrology; `LAND` rows are boxes in (temperature °C, precipitation mm/yr, elevation m),
lower bounds inclusive, upper bounds exclusive, and the first box in array order that contains a cell wins.

* `WorldKitBiomeTable.create_default()` is the built-in table (ice sheet, bare rock, tundra, boreal forest,
  cold steppe, temperate desert, grassland, woodland and shrubland, temperate seasonal forest, temperate
  rainforest, subtropical desert, savanna, tropical seasonal forest, tropical rainforest).
* `shelf_depth_m` splits shallow sea from deep ocean.
* `validate() -> PackedStringArray` lists problems (no land biome, a missing or duplicated water kind, an
  empty box, more than 255 biomes). A land cell outside every box gets the table's first LAND biome.
* `classify_land(t, p, e) -> int` uses an exact lookup table (three binary searches per cell);
  `build_lookup()` rebuilds it after you edit the table at runtime. `classify_land_bruteforce` is the
  reference used by the tests.
* `find_key(key) -> int`, `kind_index(kind) -> int`.
* `WorldKitBiome` fields: `key, display_name, kind, color, min/max_temp_c, min/max_precip_mm,
  min/max_elevation_m, fertility, timber, habitability, tile_atlas_coords`; builders `make()`, `box()`,
  `values()`.
* `WorldKitBiomes.land_shares(world) -> Dictionary` gives each biome key's share of land cells.

## Baking: WorldKitBaker (static)

| Function | Output |
|---|---|
| `height_image(world)` | `FORMAT_RF` elevation in metres (for shaders and 3D terrain tools) |
| `height_image_normalized(world, min_m, max_m)` | elevation mapped to 0..1 |
| `float_layer_image(world, layer)` | any float layer as `FORMAT_RF` |
| `hillshade_values(world, azimuth_deg = 315, altitude_deg = 42, exaggeration = 3)` / `hillshade_image(...)` | shading (flat ground = 1.0, or 160 in the 8-bit image) |
| `hypsometric_image(world, land_ramp = null, sea_ramp = null)` | elevation tints, RGB8 |
| `default_land_ramp()`, `default_sea_ramp()` | the survey-plate Gradients |
| `biome_image(world)` | biome colours, RGB8 |
| `layer_image(world, layer, lo, hi, ramp, log_scale = false, land_only = false)` | any float layer through a Gradient |
| `water_image(world)` | water classes as R8 |
| `relief_image(world, use_biomes = false, shade_strength = 0.75)` | a finished CPU relief map (used by the editor preview) |
| `texture(image)` | `ImageTexture` |
| `ramp_lut(gradient)` | the 1024-entry colour table the bakers use |

## TileMapLayer: WorldKitTilePainter (static)

| Function | |
|---|---|
| `paint_biomes(world, layer, source_id = 0, region = Rect2i(), step = 1) -> int` | one tile per cell (or per `step x step` cells) from each biome's `tile_atlas_coords` |
| `paint_custom(world, layer, picker: Callable, region = Rect2i(), step = 1) -> int` | `picker.call(world, cell) -> Vector3i(source_id, atlas_x, atlas_y)`; a negative source leaves the tile empty |
| `make_swatch_tileset(table, tile_size = 8) -> TileSet` | one flat-colour tile per biome; sets the biomes' `tile_atlas_coords` |

`region` limits painting to a rectangle of cells (paint only what the camera shows on big worlds).

## Seeds: WorldKitSeed (static)

`derive(master_seed, salt) -> int` (32-bit, overflow-free mixing, the same on every platform),
`noise_seed(master_seed, salt)` (positive 31-bit for FastNoiseLite), `rng_for(master_seed, salt)`, `mix32(v)`,
and the stage salts `SALT_CONTINENT`, `SALT_CLIMATE`, `SALT_RESOURCES`, `SALT_SETTLEMENTS`, `SALT_NAMES`,
`SALT_ROADS` and others. Each stage draws its own stream, so changing one stage never shifts another.

## Stages (static, for running or replacing one stage)

Each stage is `static func run(world: WorldKitData) -> void` on `WorldKitHeightmap`, `WorldKitErosion`,
`WorldKitClimate`, `WorldKitHydrology`, `WorldKitBiomes`, `WorldKitResources`, `WorldKitSettlements`,
`WorldKitRoads`, reading the layers of earlier stages and writing its own. Useful public pieces:

* `WorldKitHydrology.route(elev, ocean, w, h, cell_m, epsilon_m = 0.01) -> Route` (Priority-Flood: `filled`,
  `receiver`, `order`), `find_depressions(...)`, `is_lake(...)`, `cell_runoff_m3s(precip_mm, pet_mm, area_m2)`.
* `WorldKitErosion.fluvial_step(world, strength)`, `thermal_step(world, talus_deg)`,
  `fill_small_depressions(world, min_depth_m, min_area_km2)`.
* `WorldKitClimate.sea_level_temperature(params, lat)`, `capacity(temp_c)`, `potential_evapotranspiration(temp_c)`,
  `band_factor(lat)`.
* `WorldKitRoads.plan_links(world) -> Array[Vector3i]` (settlement pairs and whether each is a trunk).
* `WorldKitGridOps`: `distance_to`, `box_blur`, `label_components`, `quantile`, `slope`, `pick_spaced`.
* `WorldKitNames`: seeded syllable names (`tongue_for(seed)`, `make`, `unique`).

## Editor

With the plugin enabled (Project Settings > Plugins > Ronin WorldKit), the inspector of any
`WorldKitParams` resource shows a preview: a 160-cell copy of the world generated on a worker thread, its
shaded relief or biomes, and a one-line summary. It refreshes once, 0.6 s after the last of a burst of
edits (checked by `tests/live_checks.gd` with a stand-in for the inspector). Starting the editor with
`-- --worldkit-inspect=res://path/to/params.tres` opens that resource in the inspector.
