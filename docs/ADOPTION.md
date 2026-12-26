# Adopting Ronin WorldKit 0.2.0 in the RONIN games

This page is for the agents and people who move a RONIN game onto Ronin WorldKit in wave 3. It was written on
2026-12-26 from reading each game's code read-only, at these commits: Empires `5e4c85b`, Genesis `ae25e95`,
Kingdoms `2e3c75e`, Startup Wars `7c190ed`, Factory `6236e73`, Beyond Earth `95869d6`, Agent Arena `fd164ac`
(paths are relative to the game's folder; nothing in the games was changed). Follow the steps in order.
Where a step says "do not", it protects saves or determinism that the game already promises.

In short: **Kingdoms** replaces its 0.1.0 copy and changes nothing else. **Empires** and **Genesis** can
take their terrain from WorldKit, each with the save rule of its section. **Factory, Beyond Earth, Startup
Wars and Agent Arena** have no map WorldKit can make: do not add it.

## 1. Put the addon in the game

1. Take `builds/ronin-worldkit/ronin-worldkit-0.2.0-addon.zip` from the RONIN workspace and check it against
   `builds/ronin-worldkit/SHA256SUMS.txt`.
2. Make sure the game's `project.godot` has, under `[editor]`, `import/use_multiple_threads=false` before the
   first import (Godot 4.5.1 crashed on some threaded first imports, D-013). All seven games set it today.
3. If the game already has `addons/ronin_worldkit/` (only Kingdoms, copied at `904b17c`), delete that folder
   first, so no file of the old copy stays behind.
4. Unzip the archive in the game's root folder. It creates `addons/ronin_worldkit/` (45 files: `core/`,
   `stages/`, `biome/`, `bake/`, `editor/`, `util/`, `plugin.cfg`, `plugin.gd`), with `LICENSE` (MIT) and
   `THIRD_PARTY_NOTICES.md`. Keep both: they are what lets a game copy only this folder. The addon has no
   fonts or images; do not copy the repository's `demo/` or `addons/ronin_capture/`.
5. Import once: `godot --headless --path . --import` (in the RONIN workspace:
   `bash "$RONIN_ROOT/tools/godot-iso.sh" --headless --path . --import`).
6. The classes (`WorldKitParams`, `WorldKitGenerator`, `WorldKitData`, the stages, `WorldKitBaker`, ...) work
   without enabling anything. Enabling the plugin (Project Settings, Plugins, "Ronin WorldKit") only adds the
   live preview to the inspector of a `WorldKitParams` resource, in the editor.
7. Add or update the row in the game's `THIRD_PARTY_NOTICES.md`:
   `| Ronin WorldKit 0.2.0 | addons/ronin_worldkit/ | RONIN Labs godot-addons/ronin-worldkit, release 0.2.0 (the commit named in builds/ronin-worldkit/BUILD.txt) | MIT, addons/ronin_worldkit/LICENSE; see addons/ronin_worldkit/THIRD_PARTY_NOTICES.md |`.
8. Run the game's own tests. They must pass unchanged before you replace any game code.

## 2. Rules for a deterministic game that saves

1. **A world is a function of its params, the WorldKit version and the Godot binary.** The same
   `WorldKitParams` (seed included) give a byte-identical world, and `WorldKitData.world_hash` (SHA-256 over
   the stage hashes) proves it. This was checked on Windows x86-64 with Godot 4.5.1 only; other operating
   systems and CPUs are not verified (the open medium issue). WorldKit draws only from its own seeded streams
   (`WorldKitSeed`), so nothing the game does with the global `randf()` changes a world, and generating a
   world does not move the game's own generators.
2. **Decide whether the save stores the world or regenerates it.**
   - *Store it* (Kingdoms and Genesis do): copy the layers the game needs into its own arrays and save those.
     A save then never depends on WorldKit; a later WorldKit that changes worlds changes only new games.
   - *Regenerate it from the seed* (Empires does): then the generator is part of the save format. Write which
     generator made the world into the save (a new field and a new save version), keep the old generator for
     saves that do not name WorldKit, and compare a checksum of the regenerated world with the saved one, as
     Empires already does. Never switch the generator under existing saves.
3. **Upgrades can change worlds.** A WorldKit change that changes worlds is listed under "Changed" in its
   CHANGELOG with the words "changes worlds". 0.2.0 changes none: every golden hash of the 0.1.0 review commit
   (`904b17c`, the commit Kingdoms copied) and the benchmark hashes are the same, and the seven seeds
   probed in Kingdoms give the same terrain, the same WorldKit world hash and the same names before and
   after (VERIFICATION.md, "Wave 3 improvements").
4. **Pick one grid size per game.** Land and sea agree across resolutions (99.5 % of cells at 512 against
   1024), but settlement sites, roads and names do not. A preview at another size is a preview, not the same
   world.
5. **The world name is not in `world_hash`.** It comes from the seed; a test that pins the world should also
   pin `world.name` (WorldKit's own golden tests do since 0.2.0).
6. **New parameters keep old worlds by default.** `settlement_edge_cells` (0.2.0) is 0 by default, which
   places settlements exactly as 0.1.0 did. Setting it changes the settlements, the roads and the hash: only
   for new games, never under existing saves that regenerate.

## 3. Game by game

### Ronin: Kingdoms (carries 0.1.0, commit `904b17c`; `scripts/sim/valley_gen.gd`)

Kingdoms already uses WorldKit the recommended way for a game with its own map shape: it builds a valley
heightmap from the seed (`valley_shape`), runs `WorldKitGenerator.generate_from_elevation(p, elev)` with
`stop_after = &"resources"` and `hash_stages = false`, and converts the layers into its own `KTerrain`
(`from_world`). Its saves store every terrain layer (`TERRAIN_SECTIONS` in `scripts/sim/save_io.gd`).

- Replace the folder as in section 1. **No code change is needed.** Checked on 2026-12-26 in a clone of
  `2e3c75e` with both 0.2.0 addons in place: its seven probe seeds (1, 7, 11, 12, 77, 2026, 123456789)
  give the same terrain hash, WorldKit world hash and names as with 0.1.0, and its test suite passes
  (59 tests).
- `stop_after = &"resources"` is a stage name, so the new refusal of unknown names does not apply. Keep its
  `rainfall_scale = 0.22` and its relative river share: WorldKit still calibrates rain for kilometre cells
  (ROADMAP, "Small cells").
- Keep `settlement_count`, `city_count` and `town_count` at 0 and `roads_enabled` false: 0.2.0 still needs
  all four for a map without settlements.
- Update the row in `THIRD_PARTY_NOTICES.md` (section 1, step 7); it names the commit it copied.

### Ronin: Empires (`src/sim/world_gen.gd`, `src/sim/save_io.gd`)

What WorldKit replaces: the terrain half of `WorldGen.generate`, that is `_elevation`, `_climate`,
`_terrain`, `_coast_distance` and `_rivers`. What it does not replace: provinces, adjacency, peoples, realms
and rulers, which are built on the terrain and stay as they are.

**The save rule comes first.** `SaveIO` does not store the world: it calls
`WorldGen.generate(seed, size, initial_realms)` again on load and refuses the save when
`sim.world.checksum()` differs from the saved `world_checksum` (`save_io.gd`, around line 181). A WorldKit
terrain changes that checksum for every seed, so:

1. Add a field such as `"world_gen": 2` to what `SaveIO` writes and raise `Defs.SAVE_VERSION`.
2. Keep today's terrain functions. `WorldGen.generate` takes the generator as an argument; a save without the
   field (every save made so far) loads with the old terrain, a new game and a save that names WorldKit with
   the new one.
3. A test loads a save written before the change and expects it to load and continue to the same checksum.

Steps for the terrain:

1. Build the params from `Defs.SIZES`: `width = cfg["w"]`, `height = cfg["h"]`, `world_seed` derived from the game seed
   (for example `hash([seed_value, "worldkit"])`, as `WorldGen` already derives its own streams),
   `land_fraction` 0.40 (Empires' maps have 37 to 44 % land), `shape = CONTINENTS`, `settlement_count = 0` and
   `roads_enabled = false` (the game places its own seats), and `generator.stop_after = &"resources"`.
2. Map the layers into `World`:

   | Empires (`World`) | Meaning there | From WorldKit |
   |---|---|---|
   | `elev` | -1..1, sea level 0 | `elevation / max_elevation_m` on land, `elevation / ocean_depth_m` at sea |
   | `temp` | 0..1 | `temperature` (°C) mapped between `pole_temp_c` and `equator_temp_c` |
   | `moist` | 0..1 | `moisture` (P / (P + PET), already 0..1) |
   | `terrain` | `Defs.T`: OCEAN, PLAINS, GRASSLAND, FOREST, HILLS, MOUNTAINS, DESERT, TUNDRA, MARSH, JUNGLE, SAVANNA, TAIGA | a `WorldKitBiomeTable` whose land boxes are these classes in this order (HILLS and MOUNTAINS as elevation boxes listed first, MARSH from wet lowland boxes), so `biome` maps one to one |
   | `coast_dist` | signed cells to the coast, negative at sea | `coast_distance` (same sign convention) |
   | `flow`, `downstream`, `river_paths` | river discharge, next cell downhill (-1 at sea), river polylines | `discharge` (0 where `water` is not `RIVER`), `receiver`, `rivers[i].cells` |

3. Lakes: Empires has no lake terrain and silts small waters away (`_silt_small_waters`). The simplest
   mapping is lake cells to `OCEAN` as inland seas, with `lake_min_area_km2` raised until only the few
   large lakes you want remain; adding a lake terrain type is a game-design change and touches every system
   that reads `terrain`.
4. Keep `_provinces` and everything after it unchanged, then compare a spectated headless game
   (`examples/headless_chronicle.gd`) with a fixed seed before and after: the chronicle will differ, because
   the map does; what must hold is that the same seed gives the same chronicle twice.

Performance (measured 2026-12-26 with `tests/measure_game_sizes.gd`, debug editor binary, minimum of three
runs, seed 7): small 128 x 80 in 254 ms, medium 176 x 110 in 449 ms, large 240 x 150 in 855 ms, huge 320 x 200
in 1,638 ms. Stopping after the resources stage saved nothing measurable at these sizes. Because a load
regenerates the world, a load costs the same time again: generate on a worker `Thread` behind the loading
screen (`generate` touches no scene tree).

### Ronin: Genesis (`src/sim/world_gen.gd`, `src/sim/world_grid.gd`, `src/sim/god_tools.gd`)

Genesis makes a 256 x 160 `WorldGrid`: height by noise, `_fill_pits(g, 3)`, rain from a west-to-east rain
shadow, D8 flow (`_compute_flow`), fertility, ore and vegetation. It re-runs `WorldGen.compute_hydrology()`
after a god tool reshapes the land (`god_tools.gd`). Its saves store the whole grid (`"grid"` in
`save_check.gd`), so existing saves keep their world whatever generator new worlds use.

Two ways in, smallest first:

1. **Routing only.** `_fill_pits` makes three local passes, so deeper pits survive, and `_compute_flow`
   gives a cell with no lower neighbour no receiver, so river flow stops there.
   `WorldKitHydrology.route(elev, ocean, w, h, cell_m)` (Priority-Flood) gives every land cell a strictly
   lower receiver (`Route.receiver`, `Route.order`, `Route.filled`). Convert `height` to metres first
   (WorldKit's epsilon is 0.01 m), pass `ocean` as 1 where `height < 0`, accumulate the flow in
   `Route.order` (a receiver comes before its donors) and keep Genesis' `RIVER_FLOW` threshold. Measured on
   Genesis' grid: about 60 ms per call (minimum 60.4 ms of three, debug build), so it fits after a terrain
   stroke but not every frame.
2. **The whole terrain.** Generate at `width = 256`, `height = 160` and map into `WorldGrid`:

   | Genesis (`WorldGrid`) | Meaning there | From WorldKit |
   |---|---|---|
   | `height` | -1..1, sea level 0 | `elevation / max_elevation_m` on land, `elevation / ocean_depth_m` at sea |
   | `rain` | 0..1 mean precipitation | `precipitation` (mm/yr) mapped to 0..1, for example `log(P / 10) / log(400)` clamped |
   | `flow` | accumulated flow, rivers above `RIVER_FLOW` = 9 | `discharge` rescaled so the river threshold matches, or recomputed by Genesis from the new height |
   | `fertility` | 0..1 | `fertility` |
   | `ore` | 0..1 | `resource_layers[&"ore"]` |
   | presets `continents`, `archipelago` | land 0.40, 0.27 | `Shape.CONTINENTS`, `Shape.ARCHIPELAGO` with the same `land_fraction` |
   | preset `pangaea` | land 0.50 | `Shape.CONTINENTS`, `land_fraction` 0.5 and a lower `feature_scale` (not tried) |
   | preset `empty_sea` | no land | **keep Genesis' own generator**: `land_fraction` is at least 0.05 |

   Measured: 791 ms per world at 256 x 160 (minimum of three, debug build); run it on a worker `Thread`.
   Every existing seed gives another world, so Genesis tests that pin generated values need new expected
   values; saves are not affected.

### Ronin: Factory (`scripts/sim/terrain_gen.gd`)

**Do not adopt.** `TerrainGen` makes an endless "soot plain" 32 x 32 chunks at a time and guarantees the
starting ores in the first claim. WorldKit makes one bounded map in one call, and its hydrology needs the
whole map, so it has no chunked mode.

### Ronin: Beyond Earth, Ronin: Startup Wars, Ronin: Agent Arena

**Do not adopt.** Beyond Earth's map is a galaxy of star systems (`src/sim/galaxy.gd`), not a terrain grid,
and it names things with its own `name_gen.gd`. Startup Wars and Agent Arena generate no world (no terrain,
heightmap or noise generation in their GDScript).

## 4. Pitfalls

**Determinism.**
- Feed every world from `WorldKitParams` only, and save those params (or the derived layers). A world made
  from a `.tres` that someone later edited is another world.
- A biome table saved in its own `.tres` is copied into each world (`duplicate_deep`), so editing the table
  after generating does not reach existing worlds; it does change the next world made with it.
- Cross-platform identity is unverified: a game that regenerates from the seed should keep its checksum
  comparison on load, so another platform's world is refused with a clear message rather than silently
  replacing the saved one.

**Save data.**
- Never save a `WorldKitData`; save the game's own arrays (and the params or seed if you regenerate).
- `generate()` and `generate_from_elevation()` return **null** after one `push_error` for invalid params
  (`WorldKitParams.validate()` lists why) or, since 0.2.0, an unknown `stop_after` name. Check for null before
  touching the world, especially for params read from a file.

**Performance and memory.**
- Times above are from the debug editor binary; a release export took 9 to 22 % less at 512 and 1024
  (README, "Benchmark"). One thread per world; stages are single-threaded by design.
- Layers take about 83 bytes per cell (21.7 MB at 512 x 512). Drop the `WorldKitData` once its layers are
  copied into the game's arrays (Kingdoms keeps the last one in a static for its tests; a shipping game need
  not).
- `stage_completed` is emitted on the thread that runs `generate`: update the UI with `call_deferred`.
- Small cells (Kingdoms' 0.1 km): rain comes out far too high and the absolute river threshold gives no
  river or a braid; use `rainfall_scale` and a threshold relative to the largest discharge, as Kingdoms does.

## 5. Check before you commit the game

1. The game's own test suite passes with the addon in place, before any replacement.
2. The same seed gives the same `world_hash` (and the same game checksum) twice, in two processes.
3. A save made before the change loads after it and continues to the same checksum (Empires: through the
   old generator path).
4. `addons/ronin_worldkit/LICENSE` and `addons/ronin_worldkit/THIRD_PARTY_NOTICES.md` are in the game's
   repository and in its release zip.
