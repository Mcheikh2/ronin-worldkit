# Decisions

Decisions taken while building Ronin WorldKit, newest topics last. Each says what was chosen, what else was
considered and what it costs. All were taken on 2026-12-25 unless a date says otherwise.

## Library shape

**D1. A raster grid, not Voronoi or Delaunay cells.**
Godot's own primitives are grids: `Image`, `ImageTexture`, `TileMapLayer`, `AStarGrid2D`, heightmap terrain
addons. Games index cells as `y * width + x` (both RONIN games that could adopt the library already do, see
[ADOPTION.md](ADOPTION.md)). Considered: a Voronoi mesh like Azgaar's generator, which gives organic
regions with few cells but needs a conversion step for every Godot consumer. Cost: a grid needs more cells for
the same visual quality, and cost grows linearly with cells (16 µs per cell here, see
[BENCHMARKS.md](BENCHMARKS.md)).

**D2. The result class is `WorldKitData`, not `World` or `WorldKitWorld`.**
Godot already has `World2D` and `World3D`, and a game usually has its own `World` class. Every class carries
the `WorldKit` prefix so the addon can be dropped into any project without `class_name` clashes.

**D3. The physical extent is in kilometres; the resolution only sets the cell size.**
`map_width_km` fixes the size. Noise is sampled in normalised map space; river thresholds are in m³/s, lake
sizes in km², the lapse rate in °C/km and the talus angle in degrees. A 160-cell preview and a 1024 bake
therefore show the same continents (measured 99.5 % land/sea agreement between 256 and 512). Considered:
parameters in cells, which are simpler but make every setting change meaning with the resolution.
Cost: the settlement and road layout still differs between resolutions (sites are picked cell by cell), so a
game should pick one working resolution.

**D4. Static stage functions over one data object.**
Each stage is `static func run(world)`, reading earlier layers and writing its own. A game can run a prefix
(`stop_after`), start from its own terrain (`generate_from_elevation`) or call one stage. Considered: a node
graph or resource-per-stage pipeline; more flexible in the editor, much more code and harder to keep
deterministic.

## Algorithms

**D5. Priority-Flood with epsilon over a 65,536-bucket queue** (Barnes, Lehman and Mulla 2014).
Every land cell gets a strictly lower receiver, so all water reaches the sea, the map edge or a lake. The
bucket queue (heights quantised, linked lists in two packed arrays) costs O(1) per push and allocates
nothing; the pop order doubles as the topological order for accumulation and erosion. Considered: a binary
heap in GDScript (slower, allocates) and local pit filling (leaves pits; this is what `ronin-genesis` does).

**D6. Implicit stream-power erosion** (Braun and Willett 2013, m = 0.5, n = 1).
One O(N) pass per iteration and unconditionally stable, so five iterations carve dendritic valleys in a
GDScript time budget. Considered: particle (droplet) hydraulic erosion, which looks good on close-up
terrain but needs hundreds of thousands of droplets for a continent and is order-dependent.

**D7. Lakes sit at their spill level.**
A depression's water level is the lowest filled height around it. The epsilon-tilted filled surface is not
used as the water surface, otherwise flat ground that the epsilon gradient tilted would hold a film of
"lake". Checked by `test_flat_ground_holds_no_water`.

**D8. Sediment infill runs once, after the last erosion iteration.**
Pits too shallow or too small to be lakes are raised to their spill level. Incision lowers lake outlets,
so a depression judged to be a lake before the last iteration can end up too shallow to stay one; judging
on the final surface leaves only real lakes as pits. Checked by `test_no_pits_outside_lakes`.

**D9. Closed lakes from a water balance.**
Lake evaporation (area times PET, scaled by `evaporation_scale`) is subtracted at the outlet; a lake whose
inflow cannot match its evaporation becomes closed and shrinks to the balancing area, leaving a salt flat.
Considered: a fixed aridity threshold, which cannot tell a large river-fed desert lake from a dry pan.

**D10. Biomes through an exact lookup table.**
Rules are boxes in (temperature, precipitation, elevation). All box bounds become three sorted threshold
arrays; every interval cell of the product is classified once, and a world cell costs three `bsearch`
calls. Exact, not binned, and checked against a brute-force scan of the rules (`test_lookup_matches_rule_scan`).

**D11. Land masses are 4-connected.**
`AStarGrid2D` with diagonal moves cannot pass between two diagonal water cells that touch at a corner, so
two settlements joined only diagonally could never be routed. Land masses (for "which settlements may be
linked by road") use 4-connectivity to match the router.

**D12. Roads: Delaunay, Kruskal, a completion pass, then a greedy spanner.**
Candidate links are Delaunay edges within one land mass. When a settlement on another land mass splits
the Delaunay edges of a land mass, Kruskal alone leaves it in pieces; a completion pass continues Kruskal
over all remaining same-land-mass pairs. Shortcuts are added where the network distance exceeds
`road_detour_factor` times the straight line. Checked by `test_one_network_per_land_mass`.

## Determinism

**D13. No global RNG; one derived seed per stage.**
`WorldKitSeed.derive(seed, salt)` mixes in 32-bit lanes with multipliers below 2^27, so no product overflows a
64-bit integer and the result does not depend on platform integer behaviour. The expected values in
`test_seed_derivation_is_stable` were computed by an independent Python implementation of the same
function (run again on 2026-12-25: `0 619678877 444172053 1664512297`, all equal to the test's values).

**D14. Hash keys are sorted as Strings, not StringNames.**
`StringName` keys sort by interned address, which differs between processes, so a hash over keys in that
order could repeat within one process and still differ in the next. Resource-layer keys are sorted as
`String` before hashing. Checked by `test_golden_hashes_across_processes`, which compares against hashes
written by an earlier, separate run of `tests/update_golden.gd`.

**D15. Golden hashes were made on Windows x86-64 only.**
Identity across operating systems and CPUs is the goal (no floats from time, no thread order, overflow-free
integer mixing) but has not been verified: no Linux or macOS machine was available. The CI workflow would be
the first such check; it has not been run.

## Demo and documentation

**D16. No exported builds.** Godot export templates are not installed on the build machine and were not
downloaded. The demo is run from the project folder with the Godot editor binary. Nothing claims an export.

**D17. Fonts come from Fontsource npm packages.** EB Garamond, IBM Plex Sans Condensed and IBM Plex Mono
(OFL-1.1) were installed with `npm install --ignore-scripts` outside the repository and the `latin` WOFF2
files copied unmodified, so the version and licence of each file are read from package metadata
([THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md)).

**D18. A survey-plate look instead of a game-menu look.** The demo is styled as a printed topographic plate:
paper and ink, one oxide-red accent, hairline rules, square corners. Default Godot theme pieces are
replaced (check boxes and slider grabbers are drawn in `plate_theme.gd`).

**D19. Muted map colours.** The first captures used saturated greens and a bright sea with a glow at the
coast; they read as a game minimap and hid the rivers and roads. The land ramp is now sage, buff and warm
grey; the sea ramp is a low-contrast grey-blue so the coast, water lining and labels carry the map.
Biome colours were muted the same way (biome colours are not part of the world hash, so this changed no
seed).

**D20. Thematic scales follow the data.** Rainfall uses a logarithmic scale from 10 to 4000 mm: the first
linear scale put 8 % of land (everything under 60 mm, down to 4.9 mm) into one histogram bin. The
temperature ramp diverges at 0 °C (a neutral midpoint at freezing) instead of the middle of the range.
Each view has one colour scale, and its labels and numbers stay in ink colours.

**D21. The editor preview runs on a thread and is polled.** The preview panel generates a 160-cell copy of
the params (`duplicate_for_size(160)`) on a `Thread` and polls `is_alive()` from `_process`. A first version
called back with `call_deferred` from the worker, which could reach a panel the inspector had already freed.
The panel joins its thread in `_exit_tree`. Its UI is built in `_init` so it also works where `_ready` is
not called (the headless test runner has no frame loop).

**D22. `--worldkit-inspect=res://...` opens a resource in the inspector.** The plugin reads this user
argument on start and calls `EditorInterface.edit_resource()`. It exists so the documentation screenshot of
the preview panel shows the real editor; it has no effect without the argument.

**D23. `EditorInspectorPlugin` is not unit-tested.** Godot refuses to instantiate editor-only classes
outside the editor, so the tests cover the preview panel (a plain `Control`) and not the inspector plugin
that inserts it. The inspector integration was checked once by hand, in the editor capture
(`docs/screenshots/08-editor-inspector-preview.png`).

## Review fixes (2026-12-25)

**D24. Worlds own a deep copy of their params, external sub-resources included.** In Godot 4.5,
`Resource.duplicate(true)` copies sub-resources embedded in the file but shares external ones, such as a
biome table saved in its own `.tres`. A shared table let an edit to one world change every other world and
the preview, and the biome stage rebuilt the shared table's lookup arrays from worker threads.
`WorldKitData.setup()` and `WorldKitParams.duplicate_for_size()` use
`duplicate_deep(Resource.DEEP_DUPLICATE_ALL)` instead. The copy costs little next to a generation.

**D25. Invalid params are refused, not clamped.** `WorldKitParams.validate()` lists what makes params
impossible to generate (a side below 1, more cells than the 24-bit index fields of the sort keys can hold,
a map width that is not above 0 km, more settlements than the roads stage's 16-bit index fields can hold),
and the generator returns null after one `push_error`. Clamping silently would hand back a world the
caller did not ask for; an error names the value to fix.

**D26. A closed lake's dry bed is never river.** Flow is still routed across the salt flat on the filled
surface, so its discharge can pass the river threshold, but drawing that as a channel put rivers on salt
flats, some of them running uphill on the terrain. River classification now skips dry-bed cells, and a river
that reaches the flat ends there as `SINK`.

## Wave 2 fixes (2026-12-25)

**D27. The demo project imports on one thread.** Six fresh-clone imports per condition, each with a
new Godot home: Godot's default threaded import crashed twice (exit 139, at the first font) when the
home held a copy of a used one, and never on one thread (12 runs). Across the eight wave-1 projects,
14 of 42 threaded imports with a used home crashed and none of 120 one-thread imports, at no
measurable cost in time. The setting lives in the repository's `project.godot`, which only the demo
and the tests use; a game that adds the addon keeps its own settings. The engine's fault was not
found, so running the import again stays the fallback.

**D28. Users read plain `godot`; contributors on the build machine use the isolation helper.** The
README and the manifest show plain `godot` commands, the import first; CONTRIBUTING describes the
workspace's `tools/godot-iso.sh`, which keeps Godot's settings, caches and `user://` in `.godot-home/`
(ignored by git), and `tests/import_trials.sh`.

**D29. The release folder holds the addon and the source as archives.** No export templates, so no
export; an addon is used from source anyway. `builds/ronin-worldkit/` has `ronin-worldkit-addon.zip`
(the `addons/ronin_worldkit/` folder) and `ronin-worldkit-source.zip` (`git archive` of the final
commit), with LICENSE, THIRD_PARTY_NOTICES.md, `SHA256SUMS.txt` and `BUILD.txt`. The font packages
that were there (`fonts-src`) were downloads, not builds, and were removed.
