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
    H --> E[Erosion<br/>stream power, implicit<br/>+ thermal talus]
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

## Modules

| Path | Class | Role |
|---|---|---|
| `core/worldkit_params.gd` | `WorldKitParams` (Resource) | every exported setting, grouped; `duplicate_for_size()` for previews |
| `core/worldkit_data.gd` | `WorldKitData` (RefCounted) | packed layers, feature lists (`Lake`, `River`, `Settlement`, `Road`, `Deposit`), stage timings and hashes |
| `core/worldkit_generator.gd` | `WorldKitGenerator` | runs the stages, times them, hashes them, emits `stage_completed` |
| `core/worldkit_seed.gd` | `WorldKitSeed` | overflow-free 32-bit mixing to derive one seed per stage from the master seed |
| `stages/heightmap.gd` | `WorldKitHeightmap` | noise terrain, shape masks, sea level, ocean mask, coast distance |
| `stages/erosion.gd` | `WorldKitErosion` | fluvial stream-power erosion (Braun-Willett implicit) and thermal relaxation |
| `stages/hydrology.gd` | `WorldKitHydrology` | priority-flood routing, discharge (m³/s), lakes with water balance, Strahler order, river polylines |
| `stages/climate.gd` | `WorldKitClimate` | temperature (°C), precipitation (mm/yr), potential evapotranspiration, moisture index |
| `stages/biomes.gd` | `WorldKitBiomes` | exact lookup-table classification against a `WorldKitBiomeTable` |
| `stages/resources.gd` | `WorldKitResources` | ore, gold, stone, timber, fertile soil, fish and salt layers; discrete deposits |
| `stages/settlements.gd` | `WorldKitSettlements` | site score layers, greedy best-first placement with a minimum spacing, ranks, names |
| `stages/roads.gd` | `WorldKitRoads` | Delaunay edges, minimum spanning tree plus detour shortcuts, terrain-cost A* paths, bridges |
| `biome/*.gd` | `WorldKitBiome`, `WorldKitBiomeTable` | configurable Whittaker-style table (Resources, editable in the inspector) |
| `bake/worldkit_baker.gd` | `WorldKitBaker` | float heightmap, hillshade, hypsometric tint, biome and data-layer Images and ImageTextures |
| `bake/worldkit_tile_painter.gd` | `WorldKitTilePainter` | paints biomes (or any picker) into a `TileMapLayer`, by region; builds a swatch TileSet |
| `util/grid_ops.gd` | `WorldKitGridOps` | chamfer distance transform, box blur, component labelling, quantiles |
| `util/names.gd` | `WorldKitNames` | seeded syllable place names |
| `editor/*.gd` | editor plugin | inspector preview for `WorldKitParams` (optional) |

## Data model

All layers are packed arrays of `width * height` cells, index `i = y * width + x`, row 0 at the top (north).

| Layer | Type | Unit |
|---|---|---|
| `elevation` | PackedFloat32Array | metres relative to sea level |
| `uplift` | PackedFloat32Array | 0..1 mountain-belt intensity from the heightmap stage |
| `ocean` | PackedByteArray | 1 = sea connected to the open ocean |
| `coast_distance` | PackedFloat32Array | cells to the coast, positive on land, negative at sea |
| `filled`, `receiver`, `drainage_order` | Float32 / Int32 / Int32 | depression-filled surface, downstream cell (-1 = outlet), upstream-to-downstream order |
| `discharge` | PackedFloat32Array | m³/s |
| `water` | PackedByteArray | 0 land, 1 ocean, 2 lake, 3 river |
| `lake_id`, `strahler` | Int32 / Byte | lake index + 1; stream order on river cells |
| `temperature`, `precipitation`, `pet`, `moisture` | PackedFloat32Array | °C, mm/yr, mm/yr, 0..1 (P / (P + PET)) |
| `biome` | PackedByteArray | index into the biome table |
| `fertility`, resource layers | PackedFloat32Array | 0..1 |
| `site_score` | PackedFloat32Array | 0..1 settlement suitability |
| `road_mask` | PackedByteArray | 1 = road |

Feature lists are typed inner classes of `WorldKitData`: `Lake`, `River`, `Settlement`, `Road`, `Deposit`.

## Key decisions

* **Raster grid, not Voronoi cells.** Godot's own primitives (Image, ImageTexture, TileMapLayer, AStarGrid2D,
  3D heightmap terrain addons) are grids; games index cells as `y * width + x`.
* **World extent in kilometres.** `map_width_km` fixes the physical size; the resolution only sets the cell
  size. Noise is sampled in normalised map space, river thresholds are in m³/s, talus angles and lapse rates
  in physical units, so a 256 preview and a 1024 bake describe the same world.
* **Priority-Flood with a bucket queue.** Heights are quantised into 65,536 buckets held as linked lists in
  two `PackedInt32Array`s (no allocation per push). Every filled cell is raised by at least epsilon above its
  parent, so every land cell has a strictly lower receiver and drains to the ocean, the map edge or a closed
  lake, whatever the pop order within a bucket. The pop order is the topological order used by accumulation
  and by the implicit erosion solver.
* **Implicit stream-power erosion** (Braun and Willett 2013, n = 1, m = 0.5): one O(N) pass per iteration,
  unconditionally stable, so a few iterations carve dendritic valleys in GDScript time.
* **Water balance for lakes.** Lake evaporation (area times potential evaporation) is subtracted at the lake
  outlet; a lake whose inflow cannot match its evaporation is closed, shrinks to the area where they balance,
  and leaves a salt flat.
* **Exact biome lookup table.** Rules are axis-aligned boxes in (temperature, precipitation, elevation). All
  rule bounds are collected into three sorted threshold arrays; each interval cell of the product is
  classified once, and a cell is classified with three native `bsearch` calls. This is exact, not binned.
* **Determinism.** No global RNG, no time-based input, no thread-order dependence. Each stage derives its
  seed with `WorldKitSeed.derive(seed, stage_salt)`. Feature lists are built in index order. After each stage
  the generator hashes that stage's layers and features with SHA-256 (`HashingContext`).
* **Native helpers for hot paths.** `FastNoiseLite` (with its native domain warp), packed-key `sort()`,
  `bsearch`, `Geometry2D.triangulate_delaunay`, `AStarGrid2D`, `HashingContext`.
* **Everything `@tool`.** The editor preview runs the real generator, which requires tool scripts.

## Threading

`WorldKitGenerator.generate()` is synchronous and touches no scene tree, so it can run in a `Thread`
(the demo does this to keep the UI responsive). Stages are single-threaded so that results never depend on
scheduling.
