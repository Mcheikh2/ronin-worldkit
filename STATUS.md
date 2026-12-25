# Ronin WorldKit: status

Updated 2026-12-25. Status: **alpha** (0.1.0).

All nine required features (heightmaps, biomes, rivers, climate, terrain, settlements, resource
distribution, deterministic seeds, Godot integration) are implemented and exercised by tests, the
benchmark, the examples or the captures. Everything ran on Windows 11 with Godot 4.5.1. The addon has not
been used in a game yet, has not run on Linux or macOS, and no exported build exists.

## Evidence

| What | Result | Where |
|---|---|---|
| Tests | 64 passed, 0 failed, 0 skipped in 9.7 s | `tests/last-run.txt`, `docs/screenshots/09-tests-termshot.png` |
| Benchmark (min of 3, wall) | 256: 1.04 s · 512: 4.24 s · 1024: 16.95 s; 1 hash per size over 3 runs | `docs/BENCHMARKS.md`, `docs/benchmark-last-run.txt` |
| Demo captures | 7 views, 3 worlds, hover readout | `docs/screenshots/01-07, 13, 14` |
| Editor | inspector preview in the real editor | `docs/screenshots/08-editor-inspector-preview.png` |
| Examples | all five run (minimal_generate, bake_layers, heightmap_import, tilemap_world, make_presets); TileMapLayer scene captured in its window | `docs/screenshots/11`, `12` |

## Not verified

* Linux, macOS, mobile and Web (the CI workflow is written but has never run).
* Release-export speed (no export templates on this machine).
* The demo's Export PNG button, keyboard shortcuts and sliders; the preview's automatic refresh after an edit.

## Next steps

1. Run the CI workflow on Linux and compare the golden hashes.
2. Settlement sites that stay put across resolutions.
3. Faster erosion and routing.
4. Regions or provinces with adjacency, for strategy games (see `docs/ADOPTION.md`).

See `ROADMAP.md` for the longer list and `docs/DECISIONS.md` for the choices made so far.
