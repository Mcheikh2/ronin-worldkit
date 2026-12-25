# Examples

Run these from the repository root (the demo project). `godot` is your Godot 4.5 binary; on Windows use the
`_console.exe` build so output shows in the terminal. Output files go to `output/`, which git ignores.

| Example | Run | What it shows |
|---|---|---|
| `minimal_generate.gd` | `godot --headless --path . -s res://examples/minimal_generate.gd -- --preset=res://examples/presets/island_realm.tres` | generate from a preset and read the result: summary, stage times, largest settlements, longest rivers, biome shares, a point query |
| `bake_layers.gd` | `godot --headless --path . -s res://examples/bake_layers.gd -- --seed=7 --size=512 --out=output/layers` | save the layers as PNG images and the float heightmap as EXR, for other tools or a 3D terrain addon |
| `heightmap_import.gd` | `godot --headless --path . -s res://examples/heightmap_import.gd` (add `-- --image=path.png --min=-2500 --max=2600` for your own) | run erosion, climate, rivers, lakes, biomes, settlements and roads on your own terrain; saves `output/heightmap_import.png` |
| `tilemap_world.tscn` | `godot --path . res://examples/tilemap_world.tscn` | a generated world as `TileMapLayer`s: a biome swatch tileset, rivers and roads through `paint_custom`, settlement labels; arrow keys pan, the wheel zooms |
| `presets/make_presets.gd` | `godot --headless --path . -s res://examples/presets/make_presets.gd` | writes the four presets below |

`minimal_generate.gd` also takes `--seed=N` and `--size=N` (width; the height keeps the preset's aspect).

## Presets (`presets/*.tres`)

| Preset | Seed | Size | Settings that differ from the defaults |
|---|---|---|---|
| `temperate_continent` | 7 | 512 x 512 | none (the defaults) |
| `island_realm` | 77 | 384 x 384 | one island, 900 km wide, land 0.34, latitudes 52° to 44°, 24 settlements (2 cities, 7 towns), spacing 55 km, deposits every 45 km |
| `tropical_archipelago` | 2026 | 512 x 512 | archipelago, 1800 km wide, latitudes 22° to 2°, rain x 1.15, spacing 70 km |
| `dry_highlands` | 314 | 512 x 512 | land 0.62, mountains x 1.25, rain x 0.55, latitudes 40° to 22°, 30 settlements |

Open any preset in the inspector with the plugin enabled to see the live preview, change a value and watch
the preview follow.
