# Architecture

Ronin WorldKit is a typed GDScript library under `addons/ronin_worldkit/` plus a demo project at the
repository root. The library turns one `WorldKitParams` resource into one `WorldKitData` object through a
fixed chain of stages. Every stage is a public static function over the same data object, so a game can run
the whole chain, run a single stage on its own heightmap, or replace a stage.

## Data flow

```mermaid
flowchart LR
    P[WorldKitParams<br/>Resource] --> G[WorldKitGenerator]
    G --> H[Heightmap<br/>fBm + warp + masks<br/>sea level by quantile]
    H --> E[Erosion<br/>thermal talus, implicit<br/>stream power, infill]
    E --> C[Climate<br/>latitude, lapse rate,<br/>wind moisture sweep]
    C --> Y[Hydrology<br/>priority-flood, receivers,<br/>discharge, lakes, rivers]
    Y --> B[Biomes<br/>Whittaker table LUT]
    B --> R[Resources<br/>geology-aware layers<br/>+ deposits]
    R --> S[Settlements<br/>site score + Poisson spacing]
    S --> W[Roads<br/>Delaunay spanner + A*]
    W --> D[WorldKitData<br/>packed layers + features<br/>+ stage hashes]
    D --> K[WorldKitBaker<br/>Image / ImageTexture]
    D --> T[WorldKitTilePainter<br/>TileMapLayer]
    D --> V[Demo survey plate<br/>shader + vector overlay]
```

Climate runs before hydrology because river discharge and lake evaporation need precipitation and
temperature. Biomes run after hydrology because lakes and dry lake beds (salt flats) are biome classes.
`WorldKitGenerator.generate_from_elevation()` enters the same chain at the erosion stage with your own
terrain.

## Modules

| Path | Class | Role |
|---|---|---|
| `core/worldkit_params.gd` | `WorldKitParams` (Resource) | every exported setting, grouped; `duplicate_for_size()` for previews |
| `core/worldkit_data.gd` | `WorldKitData` (RefCounted) | packed layers, feature lists (`Lake`, `River`, `Settlement`, `Road`, `Deposit`), stage timings and hashes |
| `core/worldkit_generator.gd` | `WorldKitGenerator` | runs the stages, times them, hashes them, emits `stage_completed` |
| `core/worldkit_seed.gd` | `WorldKitSeed` | overflow-free 32-bit mixing to derive one seed per stage from the master seed |
| `stages/heightmap.gd` | `WorldKitHeightmap` | noise terrain, shape masks, sea level, ocean mask, shelf and slope bathymetry, coast distance |
| `stages/erosion.gd` | `WorldKitErosion` | thermal relaxation, fluvial stream-power incision (Braun-Willett implicit), sediment infill of small pits |
| `stages/climate.gd` | `WorldKitClimate` | temperature (°C), precipitation (mm/yr), potential evapotranspiration, moisture index |
| `stages/hydrology.gd` | `WorldKitHydrology` | priority-flood routing, depressions at spill level, lakes with water balance, discharge (m³/s), Strahler order, river polylines |
| `stages/biomes.gd` | `WorldKitBiomes` | exact lookup-table classification against a `WorldKitBiomeTable` |
| `stages/resources.gd` | `WorldKitResources` | ore, gold, stone, timber, fish and salt layers, fertility; discrete deposits |
| `stages/settlements.gd` | `WorldKitSettlements` | site score layers, 4-connected land masses, greedy best-first placement with a minimum spacing, ranks, names |
| `stages/roads.gd` | `WorldKitRoads` | Delaunay edges, minimum spanning tree with a completion pass, detour shortcuts, terrain-cost A* paths, bridges |
| `biome/*.gd` | `WorldKitBiome`, `WorldKitBiomeTable` | configurable Whittaker-style table (Resources, editable in the inspector) |
| `bake/worldkit_baker.gd` | `WorldKitBaker` | float heightmap, hillshade, hypsometric tint, biome and data-layer Images and ImageTextures |
| `bake/worldkit_tile_painter.gd` | `WorldKitTilePainter` | paints biomes (or any picker) into a `TileMapLayer`, by region; builds a swatch TileSet |
| `util/grid_ops.gd` | `WorldKitGridOps` | chamfer distance transform, box blur, component labelling, quantiles, spaced picking |
| `util/names.gd` | `WorldKitNames` | seeded syllable place names |
| `plugin.gd`, `editor/params_inspector.gd`, `editor/preview_panel.gd` | editor plugin (optional) | inspector preview of any `WorldKitParams`: a 160-cell copy generated on a worker thread |

The demo (`demo/`) is not part of the addon:

| Path | Role |
|---|---|
| `demo/survey_plate.gd` / `.tscn` | main scene: parameter panel, record of the generated world, stage times; generation on a worker `Thread`; the scripted RoninCapture tour |
| `demo/map_plate.gd` | the map: `plate.gdshader` over data textures, vector rivers, roads, deposits, settlements, labels without overlaps, the TileMapLayer view, the graduated frame |
| `demo/plate.gdshader` | hypsometric or thematic tint, multidirectional hillshade, contours, bathymetric lines, water lining, paper grain |
| `demo/legend.gd` | colour scale, symbols, scale bar, north arrow, and a diagram drawn from the world (hypsographic curve, climate space, or histogram) |
| `demo/carto.gd`, `demo/plate_theme.gd` | palette, fonts, symbols; a Theme with square corners and drawn icons |

## Data model

All layers are packed arrays of `width * height` cells, index `i = y * width + x`, row 0 at the top (north).

| Layer | Type | Unit |
|---|---|---|
| `elevation` | PackedFloat32Array | metres relative to sea level |
| `uplift` | PackedFloat32Array | 0..1 mountain-belt intensity from the heightmap stage |
| `ocean` | PackedByteArray | 1 = open sea: below-sea water touching the border or larger than 0.4 % of the map |
| `coast_distance` | PackedFloat32Array | cells to the coast, positive on land, negative at sea |
| `slope` | PackedFloat32Array | rise over run |
| `filled`, `receiver`, `drainage_order` | Float32 / Int32 / Int32 | depression-filled surface; downstream cell (-1 = ocean or off-map outlet); land cells downstream first (a receiver always comes before its donors) |
| `discharge` | PackedFloat32Array | m³/s |
| `water` | PackedByteArray | 0 land, 1 ocean, 2 lake, 3 river |
| `lake_id`, `strahler` | Int32 / Byte | lake index + 1 on water, -(index + 1) on the dry bed of a closed lake; stream order on river cells |
| `temperature`, `precipitation`, `pet`, `moisture` | PackedFloat32Array | °C, mm/yr, mm/yr, 0..1 (P / (P + PET)) |
| `biome` | PackedByteArray | index into the biome table |
| `fertility`, resource layers | PackedFloat32Array | 0..1 |
| `site_score` | PackedFloat32Array | 0..1 settlement suitability |
| `road_mask` | PackedByteArray | 1 = road |

Feature lists are typed inner classes of `WorldKitData`: `Lake`, `River`, `Settlement`, `Road`, `Deposit`.

## Key decisions

The reasons and the alternatives considered are in [docs/DECISIONS.md](docs/DECISIONS.md).

* **Raster grid, not Voronoi cells.** Godot's own primitives (Image, ImageTexture, TileMapLayer, AStarGrid2D,
  3D heightmap terrain addons) are grids; games index cells as `y * width + x`.
* **World extent in kilometres.** `map_width_km` fixes the physical size; the resolution only sets the cell
  size. Noise is sampled in normalised map space, river thresholds are in m³/s, talus angles and lapse rates
  in physical units, so a 256 preview and a 1024 bake describe the same land and sea (measured: 99.5 % of
  cells agree between 256 and 512, see [docs/BENCHMARKS.md](docs/BENCHMARKS.md)).
* **Priority-Flood with a bucket queue.** Heights are quantised into 65,536 buckets held as linked lists in
  two `PackedInt32Array`s (no allocation per push). Every filled cell is raised by at least epsilon (0.01 m)
  above its parent, so every land cell has a strictly lower receiver and drains to the ocean, the map edge or
  a lake, whatever the pop order within a bucket. The pop order is the topological order used by
  accumulation and by the implicit erosion solver.
* **Implicit stream-power erosion** (Braun and Willett 2013, n = 1, m = 0.5): one O(N) pass per iteration,
  unconditionally stable, so a few iterations carve dendritic valleys in GDScript time. Erosion only lowers
  terrain; inside depressions it works on the filled surface so lake beds stay.
* **Lakes at their spill level.** A depression's water level is the lowest filled height around it, not the
  epsilon-tilted filled surface, so a flat that the gradient tilted holds no water. A depression is a lake
  when it is at least `lake_min_depth_m` deep and `lake_min_area_km2` wide; erosion fills every smaller pit
  with sediment once, after the last incision (incision lowers outlets, so an earlier test could keep pits
  that are no longer lakes).
* **Water balance for lakes.** Lake evaporation (area times potential evaporation) is subtracted at the lake
  outlet; a lake whose inflow cannot match its evaporation is closed, shrinks to the area where they balance,
  and leaves a salt flat. Flow is still routed across the flat on the filled surface, but its cells are never
  classed as river: a river that reaches the flat ends there (mouth `SINK`).
* **Exact biome lookup table.** Rules are axis-aligned boxes in (temperature, precipitation, elevation). All
  rule bounds are collected into three sorted threshold arrays; each interval cell of the product is
  classified once, and a cell is classified with three native `bsearch` calls. This is exact, not binned.
* **Roads per land mass.** Land masses are 4-connected (the road router cannot squeeze diagonally between two
  water cells). Candidate links are Delaunay edges within a land mass; Kruskal builds the trunk network, a
  completion pass adds the shortest same-land-mass pairs when another land mass's settlement split the
  Delaunay edges, and a greedy spanner adds shortcuts where the network route is more than
  `road_detour_factor` times the straight line. `AStarGrid2D` routes each link; road cells get cheaper so
  later roads merge into earlier ones.
* **Determinism.** No global RNG, no time-based input, no thread-order dependence. Each stage derives its
  seed with `WorldKitSeed.derive(seed, stage_salt)`. Feature lists are built in index order and dictionary
  keys are sorted as Strings before hashing (StringName order differs between processes). After each stage
  the generator hashes that stage's layers and features with SHA-256 (`HashingContext`).
* **Native helpers for hot paths.** `FastNoiseLite` (with its native domain warp), packed-key `sort()`,
  `bsearch`, `Geometry2D.triangulate_delaunay`, `AStarGrid2D`, `HashingContext`.
* **Everything `@tool`.** The editor preview runs the real generator, which requires tool scripts.

## Threading

`WorldKitGenerator.generate()` is synchronous and touches no scene tree, so it can run in a `Thread`. The
demo and the editor preview both do this. The demo starts a worker thread, posts stage timings and the
result back with `call_deferred`, and joins the thread when the result arrives. The preview panel starts a
thread on a 160-cell copy of the params and polls it from `_process`, so a panel freed mid-run never gets a
callback (it joins the thread in `_exit_tree`). Stages are single-threaded so that results never depend on
scheduling.
