# Screenshots

Every image here is a capture of the running software, made on 2026-12-25 on Windows 11 with Godot
4.5.1-stable (GL Compatibility renderer, NVIDIA GeForce RTX 5070 Ti). None is a mock-up or edited, except
08, which is a crop of a full-window capture (the crop command is given). Each PNG was opened and checked
after capture.

Commands are run from the repository root after `source tools/env.sh` of the RONIN Labs workspace, which
sets `$GODOT` (the Godot console binary), `$RONIN_ROOT` and `$RONIN_ROOT_WIN`. `ronin_capture.gd`,
`termshot.mjs` and `winshot.ps1` are RONIN Labs capture tools (see THIRD_PARTY_NOTICES.md).

## Demo tour (RoninCapture, kind: godot)

Files 01 to 07, 13 and 14 come from one run of the demo's scripted tour (`_tour()` in
`demo/survey_plate.gd`), which drives the same handlers as the buttons and keys:

```sh
"$GODOT" --path . --resolution 1600x900 -- --ronin-shots="$RONIN_ROOT_WIN/godot-addons/ronin-worldkit/docs/screenshots"
```

| File | What it shows |
|---|---|
| `01-relief-seed7-512.png` | The survey plate: seed 7, continents, 512 x 512 cells. Hypsometric tints with hillshade and 200 m contours, rivers, lakes, trunk and branch roads, 36 named settlements; legend with elevation and depth scales and the hypsographic curve; stage times and the world record (hash `e81672de3227`, 4.2 s on a worker thread). |
| `02-biomes.png` | Biomes view of the same world: biome table with share of land (biomes under 0.5 % folded into one line) and the land cells plotted in climate space over the biome classes. |
| `03-rainfall.png` | Rainfall view: logarithmic scale 10 to 4000 mm, wet windward west and dry lee interior, the method note and the histogram of land cells. |
| `04-resources.png` | Resources view: soil fertility tint, deposit symbols with counts (ore 51, gold 36, stone 21, salt 12, fish 60), fertility histogram. |
| `05-tilemap-layer.png` | Tiles view: the world painted into a `TileMapLayer` with `WorldKitTilePainter` and the swatch TileSet (one tile per cell, cell grid visible), vector layers on top. |
| `06-archipelago-seed2026.png` | Seed 2026, archipelago shape, 512 x 512: island road networks that stop at the sea (4.3 s). |
| `07-relief-seed7-1024.png` | Seed 7 again at 1024 x 1024: the same coastlines as 01 at twice the resolution, more lakes (89) and rivers (289); settlements and names differ from 01 (a known limitation). Hash `89bbed536f20`, 16.6 s. |
| `13-temperature-seed7-1024.png` | Temperature view of the 1024 world: diverging ramp centred on 0 °C, lapse-rate note, histogram of land cells. |
| `14-sites-hover-seed7-1024.png` | Sites view (settlement site score) with the settled cells as ticks under the histogram. The tour moves the pointer over the top-ranked settlement through `Input.parse_input_event`, so the status line at the bottom shows the hovered cell's readout (latitude, biome, elevation, temperature, rainfall, river discharge). |

## Editor (winshot, kind: native-window)

`08-editor-inspector-preview.png`: the Godot editor's inspector with the plugin's preview panel for
`examples/presets/temperate_continent.tres` ("Buheiseth · 160 x 160 preview in 443 ms · land 42 % ·
220 rivers, 48 lakes, 36 settlements, 46 roads") above the grouped `WorldKitParams` settings.

```sh
# 1. start the editor (PowerShell), note the PID it prints
$p = Start-Process -FilePath "$env:RONIN_ROOT_WIN\tools\godot-4.5.1\Godot_v4.5.1-stable_win64.exe" `
     -ArgumentList '--path','"<repository>"','--editor','--resolution','1600x900','--','--worldkit-inspect=res://examples/presets/temperate_continent.tres' -PassThru; $p.Id
# 2. capture the editor window (it opened at 2560 x 1440)
powershell -NoProfile -ExecutionPolicy Bypass -File "$RONIN_ROOT_WIN\tools\winshot.ps1" -ProcessId <PID> -Out <scratch>\editor1.png -WaitSeconds 20
# 3. crop the inspector column, then stop the editor with Stop-Process -Id <PID>
"$GODOT" --headless --path . -s res://tools/crop_png.gd -- --in=<scratch>/editor1.png --out=docs/screenshots/08-editor-inspector-preview.png --rect=2282,76,278,820
```

## Example scene (winshot, kind: native-window)

`11-tilemap-example-window.png`: `examples/tilemap_world.tscn` in its own window: the island preset at
192 x 192 cells painted into two `TileMapLayer`s (biome swatches, then rivers and roads through
`paint_custom`) with settlement pins.

```sh
# PowerShell: start the example, capture it, stop it
$p = Start-Process -FilePath "$env:RONIN_ROOT_WIN\tools\godot-4.5.1\Godot_v4.5.1-stable_win64.exe" `
     -ArgumentList '--path','"<repository>"','--resolution','1600x900','res://examples/tilemap_world.tscn' -PassThru; $p.Id
powershell -NoProfile -ExecutionPolicy Bypass -File "$RONIN_ROOT_WIN\tools\winshot.ps1" -ProcessId <PID> -Out <scratch>\tilemap2.png -WaitSeconds 20
Stop-Process -Id <PID>
# the capture was then copied unchanged to docs/screenshots/11-tilemap-example-window.png
```

## Terminal captures (termshot, kind: terminal)

Each shows the real output of the command printed in its header, with the exit code and capture time.

| File | Command |
|---|---|
| `09-tests-termshot.png` (64 passed, 0 failed, 0 skipped in 9.7 s) | `node "$RONIN_ROOT/tools/termshot.mjs" --out docs/screenshots/09-tests-termshot.png --cwd . --title "ronin-worldkit tests" --max-lines 80 -- '"$GODOT" --headless --path . -s res://tests/run_tests.gd'` |
| `10-benchmark-termshot.png` (the run in `docs/benchmark-last-run.txt`) | `node "$RONIN_ROOT/tools/termshot.mjs" --out docs/screenshots/10-benchmark-termshot.png --cwd . --title "ronin-worldkit benchmark" --width 1300 --max-lines 80 -- '"$GODOT" --headless --path . -s res://tests/benchmark.gd -- --sizes=256,512,1024 --repeats=3 --seed=7'` |
| `12-minimal-generate-termshot.png` (the island preset generated and queried) | `node "$RONIN_ROOT/tools/termshot.mjs" --out docs/screenshots/12-minimal-generate-termshot.png --cwd . --title "ronin-worldkit example: minimal_generate" --max-lines 70 -- '"$GODOT" --headless --path . -s res://examples/minimal_generate.gd -- --preset=res://examples/presets/island_realm.tres'` |
