# Verification: Ronin WorldKit (T01)

**Date:** 2026-12-25 · **Reviewer:** verify agent, wave 1 (independent review; I did not write the
project) · **Commit reviewed:** `0847099` ("Open-source package, docs, benchmarks and final captures
(alpha)"); my fixes are in the commits that follow it.

**Verdict: verified with issues.** Every claim I could test held up. The builder's 64 tests pass, from a
fresh clone too once the project is imported. The benchmark came within 2 % of the published numbers
with the same hashes. The examples ran. All 14 screenshots are real captures: a re-run of the demo's
capture tour gave map plates that are pixel-identical to the committed ones. I also found and fixed real
defects: rivers drawn across salt flats, a biome table shared between worlds, invalid sizes that produced
broken worlds, null biome entries that crashed the bakers, a missing step in the README and a wrong
screenshot caption. The demo's keys, sliders and buttons, which were listed as untested, are now driven by
real input events and checked. The main open issue is cross-platform determinism, which nobody has run.

## Environment

| | |
|---|---|
| OS | Windows 11 Pro 10.0.26300 |
| CPU, memory | AMD Ryzen 9 7900X 12-Core (24 logical cores), 63.2 GB; `mem-guard.sh 3` reported 28,145 to 28,804 MB free before each heavy step |
| GPU, renderer | NVIDIA GeForce RTX 5070 Ti, OpenGL 3.3.0 NVIDIA 621.40, GL Compatibility |
| Godot | 4.5.1.stable.official.f62fdbde1, `Godot_v4.5.1-stable_win64_console.exe` (debug editor build) from the shared `tools/` folder |
| Other | node v24.21.0 (termshot, my seed check), git 2.46.2.windows.1 |
| Load | the machine was shared with other agents' builds during every timing |

Commands run from the repository root after `source tools/env.sh` of the RONIN Labs workspace (`$GODOT`,
`$RONIN_ROOT`, `$RONIN_ROOT_WIN`). Scratch work went to `output/review/` and `output/probe/` (ignored by git,
deleted at the end).

## 1. Reproduction as a newcomer

| Command | Result |
|---|---|
| `"$GODOT" --version` | `4.5.1.stable.official.f62fdbde1` |
| `"$GODOT" --headless --path . -s res://tests/run_tests.gd` (working copy, import cache present, before any change) | 64 passed, 0 failed, 0 skipped in 9.9 s, exit 0 |
| `git clone` of this repository into `output/review/clone`, then the README's test command with no import | **exit 11: 0 passed, 11 failed.** Every suite fails to parse (126 `Could not find type ...` errors, the first `Could not find type "WorldKitParams" in the current scope`) because `class_name`s are only registered by an import. README's "Tests" and "Launch" sections lacked the step (CONTRIBUTING.md and `ci.yml` have it). **Fixed in README.** |
| `"$GODOT" --headless --path . --import` in the clone | exit 0 |
| tests again in the clone | 64 passed, 0 failed, 0 skipped in 9.8 s, exit 0 |
| `"$GODOT" --headless --path . -s res://examples/minimal_generate.gd -- --preset=res://examples/presets/island_realm.tres` | exit 0, world hash `93a5c02542cef9aa`, the same as screenshot 12 |
| `"$GODOT" --headless --path . -s res://examples/bake_layers.gd -- --seed=7 --size=512 --out=output/layers` | exit 0, 8 files written, hash `e81672de322730a7`; I opened the relief PNG |
| `"$GODOT" --headless --path . -s res://examples/heightmap_import.gd` | exit 0, hash `afa98a822539...` |
| `examples/tilemap_world.tscn`, `examples/make_presets.gd`, the editor capture (08) | not re-run by me |
| `--check-only` on every tracked `.gd` file | no parse errors (but this does not print warnings: see section 5) |

## 2. Benchmark

`"$GODOT" --headless --path . -s res://tests/benchmark.gd -- --sizes=256,512,1024 --repeats=3 --seed=7` in
the fresh clone: exit 0, 67 s.

| Grid | Builder's claim, min wall (median) | My run, min wall (median) | Hash, both runs |
|---|---|---|---|
| 256 x 256 | 1,039 ms (1,045) | 1,058 ms (1,083) | `934d9c830cdca69b` |
| 512 x 512 | 4,237 ms (4,289) | 4,147 ms (4,165) | `e81672de322730a7` |
| 1024 x 1024 | 16,948 ms (17,496) | 16,731 ms (16,754) | `89bbed536f203508` |

Also the same as claimed: erosion is the largest stage (6,895 of 16,506 ms of stages at 1024 in my run; the
builder had 6,834 of 16,718), 1 distinct hash over 3 runs per size, 205 MB peak static memory, layers 5.4 /
21.7 / 86.7 MB, land and sea agreeing on 99.53 % (256 vs 512) and 99.76 % (256 vs 1024) of cells. These are
debug-build timings; release-export speed is still not measured.

After my fixes, single runs in one session (`output/probe/hash_check.gd`, original code in the clone against
the fixed code): seed 7 at 256 took 1,035 ms before and 1,042 ms after, at 512 4,043 ms before and 4,062 ms
after. That is no measurable change.

## 3. Determinism and seeds

* My own re-implementation of `WorldKitSeed.mix32` and `derive` in JavaScript BigInt, written from the GDScript
  source, gives the constants the tests expect: `derive(1, SALT_CONTINENT) = 619678877`,
  `derive(-1, SALT_ROADS) = 444172053`, `derive(2^40, SALT_NAMES) = 1664512297`, `mix32(0) = 0`.
* The golden-hash test (hashes written by a separate process) passes before and after the fixes.
* Documented worlds with the same hash before and after the fixes: seed 7 at 256, 512 and 1024
  (`934d9c830cdca69b`, `e81672de322730a7`, `89bbed536f203508`); the island realm (`93a5c02542cef9aa`),
  tropical archipelago (`763c8f343e3f4a5d`) and temperate continent (`e81672de322730a7`) presets; seed 2026
  at 512 (`8c0f9894f7f8`); the three golden worlds.
* The one documented world that changes is the dry-highlands preset, because it had rivers on salt flats
  (section 6, fix 1): `e1418917db62...` became `02cb52d66613...`.
* Not verified: hash identity on Linux, macOS or other CPUs. The CI workflow has never run.

## 4. The demo, driven by real input

The builder listed the demo's keys (G, N, 1 to 7), its five sliders and its Export PNG button as untested.
I wrote `tests/demo_input_tour.tscn`. It starts the demo and sends real events through
`Input.parse_input_event`: key presses, mouse drags on each slider's grabber, and clicks on the Sites view
button, the Roads check box, Export PNG and GENERATE. It then checks what changed.

| Command | Result |
|---|---|
| `"$GODOT" --path . --resolution 1600x900 res://tests/demo_input_tour.tscn -- --ronin-shots="$RONIN_ROOT_WIN\godot-addons\ronin-worldkit\docs\screenshots"` | 25 PASS, 0 FAIL, exit 0, 26 s (four runs in all, counting the one below, with the same result; the last on the final code) |
| the same without `--ronin-shots` (the README command) | 25 PASS, 0 FAIL, exit 0; the PNG was exported to `output/tour/` |

What the 25 checks cover:

* Keys 1 to 7 select views 0 to 6, and the view buttons follow.
* Dragging moves each slider to its target value: Land 0.42 to 0.55, Mountains 0.85 to 1.20, Erosion
  passes 5 to 8, Rainfall 1.0 to 0.7, Settlements 36 to 20.
* G generates a world with those values: 20 settlements, 55.1 % land for 0.55 asked.
* Clicking the Sites button shows the Sites view. Clicking the Roads check box hides the roads, and a second
  click shows them again.
* Export PNG writes a 910 x 900 PNG of the plate. I opened it.
* N picks seed 196650 from the global RNG (seeded by the tour), shows it in the seed box and generates.
* Clicking GENERATE again gives the same hash, `c8e5c2b11e1f`.

I also re-ran the builder's own capture tour, `"$GODOT" --path . --resolution 1600x900 -- --ronin-shots=<scratch>`.
It finished with exit 0 in 33 s and saved 9 shots. On 01 to 07, 13 and 14, the map plate (the left 910 x 900
pixels) is **pixel-identical** to the committed screenshots. Between 802 and 1,171 pixels of each full frame
differ: the stage-time text, which changes with machine load.

## 5. Code quality, architecture, performance and security

* **Architecture.** The layering is clean. Stages are static functions over a `WorldKitData`, the core never
  touches the scene tree, generation is thread-safe apart from the shared biome table (fixed), and every stage
  has a SHA-256 hash. `ARCHITECTURE.md` and `docs/DECISIONS.md` match the code I read.
* **Warnings.** The project turns on `untyped_declaration`, `unsafe_property_access` and
  `unsafe_method_access`, and CONTRIBUTING says a change must not add warnings. `--check-only` and headless
  runs do not print warnings, so I copied the project into a scratch folder, imported it, raised those three
  warnings to errors and ran `--check-only` on every script. The addon was clean. The demo and the tests
  had 10 distinct warnings: `shot()`/`finish()` on `Node` in `demo/survey_plate.gd`, `size()` on `Variant`
  in `tests/benchmark.gd` and `test_integration.gd`, and panel methods on `VBoxContainer` in
  `test_editor.gd`. I fixed them, and all **51 scripts pass with 0 errors**. Other warning kinds were not
  checked.
* **Performance.** The hot spots are as documented: erosion takes about 42 % of the time and settlements
  about 14 % at 1024 in my run, with a near-constant cost of about 16 µs per cell. My fixes add one
  comparison per cell in the water layer, a deep copy of the params per world, and a validation of a few
  fields.
* **Security.** The addon opens no network connections, starts no processes and loads no native code. It
  writes files only when asked; the demo writes to `user://exports` by default. Grid sizes are now bounded
  by `validate()`. SECURITY.md has always documented that a `.tres` file can carry scripts; I updated it for
  the new size checks.
* **Licences.** MIT, with an identical copy inside `addons/ronin_worldkit/`. The fonts are EB Garamond 5.3.1,
  IBM Plex Sans Condensed 5.3.1 and IBM Plex Mono 5.3.2, all under OFL-1.1. All 8 bundled `.woff2` files are
  byte-identical to the files in the @fontsource packages the builder downloaded
  (`builds/ronin-worldkit/fonts-src`), and the 3 OFL texts match the packages' licence files.
  playwright-core (Apache-2.0) is used only by the capture tools. THIRD_PARTY_NOTICES.md is accurate.
* **Open-source files.** All of the files in CONVENTIONS section 7 are present. CHANGELOG follows Keep a
  Changelog, the Code of Conduct is Contributor Covenant 2.1, and there are issue and pull request templates.
* **Design.** The demo is a distinctive topographic survey plate. It uses EB Garamond and IBM Plex, muted
  hypsometric tints, hillshade and contours, a graduated neatline with latitude and kilometre ticks, and a
  legend with real data charts (hypsographic curve, climate scatter, histograms). There are no generic
  defaults. It meets the design bar.

## 6. Defects found and fixed

Each fix has a test that **failed on the original code**: I copied the new test files into the clean clone
and ran them there, then restored the clone.

1. **Rivers on closed-lake dry beds (medium).** Cells of a salt flat (`lake_id < 0`) carry routed flow on
   the filled surface, and the water layer marked them `RIVER` once that flow passed the threshold. The
   dry-highlands preset at 512 x 512 had 65 such river cells, all with fish. 30 of them drained more than
   0.5 m uphill on the terrain. These cells also counted as fresh water for settlement scores.
   * Fix: dry-bed cells are never `RIVER`, and rivers end on the flat as `SINK`.
   * Result: 0 such cells in every world I checked, and 167 rivers instead of 175 in that preset.
   * Test: `test_no_rivers_on_dry_lake_beds`. On the original code it found 15 river cells among 102 dry-bed
     cells at 160 x 160.
   * This changes worlds with salt flats, so it is listed under "Changed" in the changelog.
2. **External biome table shared (medium).** In Godot 4.5, `duplicate(true)` does not copy a sub-resource
   saved in its own `.tres`. A probe confirmed it: the table was shared, and an edit to it leaked into an
   existing world. The biome stage also rebuilt the shared table's lookup from worker threads.
   * Fix: `duplicate_deep(Resource.DEEP_DUPLICATE_ALL)` in `WorldKitData.setup()` and
     `duplicate_for_size()`.
   * Test: `test_external_biome_table_is_copied`. All 4 of its checks failed on the original code.
3. **Invalid params produced broken worlds (medium).** On the original code:
   * width 0 gave 29 script errors and still returned a world with a hash;
   * width -5 gave 128 errors;
   * a map width of 0 km returned a world with 0 settlements.

   Fix: a new `WorldKitParams.validate()` checks for a side below 1, more than 2^24 cells (the 24-bit index
   fields), a product that overflows 64 bits, a map width that is not above 0 km, and more than 65,535
   settlements. `generate()` and `generate_from_elevation()` now push one error and return null; the
   inspector preview says why it cannot preview.

   Test: `test_invalid_params_are_refused`, using the new `expect_error()`.
4. **The heightmap size check was an `assert` (low).** Release exports strip asserts.
   `generate_from_elevation()` now checks the size explicitly, and `elevation_from_image()` refuses a null or
   empty image.
5. **Null biome entries crashed the bakers (low).** The inspector's "Add Element" creates a null entry. With
   one in the table, generation only warned, but `WorldKitBaker.biome_image()`, `make_swatch_tileset()` and
   `paint_biomes()` failed with script errors.
   * Fix: null entries are dropped from the world's own copy of the table; the caller's table is not touched.
   * Test: `test_null_entries_are_dropped_from_the_world_copy`, which failed with 3 checks and 3 script errors
     on the original code.
   * This changes worlds made with such tables.
6. **Docs.**
   * README: the import step for a fresh clone; the test count; real size limits instead of "not clamped".
   * Screenshot 05's caption said "one tile per cell", but the demo paints one tile per 4 x 4 cells at 512
     (`step = width / 128`).
   * Doc comments added to 11 public functions that lacked them (each stage's `run`, `WorldKitBiome.make`,
     `WorldKitData.index`, `cell_xy` and `in_bounds`).
   * API.md, SECURITY.md, CONTRIBUTING.md, ARCHITECTURE.md, DECISIONS.md (D24 to D26), ROADMAP.md and
     CHANGELOG.md were updated to match.
7. **Warnings** in the demo and tests (section 5).

Final test run, after every fix: `"$GODOT" --headless --path . -s res://tests/run_tests.gd`, **68 passed,
0 failed, 0 skipped in 10.0 s, exit 0** (`tests/last-run.txt`, screenshot `review-tests-termshot.png`).
A fresh `git clone` of the review's documentation commit `58fbba3`, imported with `--import` (exit 0), gave
68 passed, 0 failed, 0 skipped in 10.4 s, exit 0, and no untracked files: every `.uid` file is committed.

## 7. Other input I tried (before the fixes; no defect unless noted)

The following ran without errors:

* grids of 4 x 4, 1 x 1 (all land) and a 256 x 16 strip;
* `land_fraction` 0 (1 settlement) and 1;
* `city_count` 100 with `settlement_count` 5;
* 400 settlements 10 km apart (0 duplicate names among 462 named features);
* `elevation_from_image` on a 2 x 2 RGBA8 image;
* a table with only one land biome (a warning names the missing water kinds).

`stop_after = &"nonsense"` runs every stage without a word.

## 8. Screenshots checked

I opened every PNG.

| File | Real? | Note |
|---|---|---|
| 01-relief-seed7-512 | yes | hash in the record matches the benchmark; map plate pixel-identical on my re-run of the tour |
| 02-biomes, 03-rainfall, 04-resources | yes | captions match; map plates pixel-identical on re-run |
| 05-tilemap-layer | yes | **caption was wrong** ("one tile per cell"; it is one tile per 4 x 4 cells), corrected here and in the manifest; pixel-identical on re-run |
| 06-archipelago-seed2026, 07-relief-seed7-1024, 13-temperature-seed7-1024, 14-sites-hover-seed7-1024 | yes | captions match; map plates pixel-identical on re-run |
| 08-editor-inspector-preview | yes | a crop of an editor capture, as documented; not re-made by me |
| 09-tests-termshot | yes | 64 passed, as I reproduced |
| 10-benchmark-termshot | yes | matches `docs/benchmark-last-run.txt`; my own run is within 2 % |
| 11-tilemap-example-window | yes | window capture of the example scene; not re-made by me |
| 12-minimal-generate-termshot | yes | I reproduced its world hash `93a5c02542cef9aa` |
| review-input-sliders-relief (new) | yes | after the slider drags and G; shows the edge-settlement issue below |
| review-input-sites-no-roads (new) | yes | after the Sites and Roads clicks |
| review-input-new-seed-biomes (new) | yes | after N and key 2; salt lake Tragry with its dry bed |
| review-tests-termshot (new) | yes | the final 68-test run |

## 9. Open issues

| Severity | Issue |
|---|---|
| medium | Cross-platform determinism is unverified. The golden hashes were made and checked on Windows x86-64 only, and the Linux CI workflow has never run. |
| low | The editor preview's automatic refresh 0.6 s after an inspector edit is still untested (it needs the editor's frame loop). The `EditorInspectorPlugin` hook is covered by one capture only. |
| low | `tests/demo_input_tour.tscn` needs a window, so CI does not run it. Nothing asserts the hover readout's text. |
| low | Settlements can sit on the outermost cells of the map. At high land fractions the demo then draws a city symbol cut by the plate frame (left edge of `review-input-sliders-relief.png`). A fix changes worlds, so I left it to the maintainers. |
| low | Priority-Flood puts heights into 65,536 buckets (about 0.06 m each for 4,200 m of relief) and pops a bucket last-in first-out. A cell popped late in its bucket can fill a neighbour to its own level plus epsilon, so a depression can be over-filled by up to one bucket width. Found by reading the code; not measured. |
| low | No release export was made (no export templates on this machine), and its speed is not measured. All timings come from the debug editor binary. |
| low | `_name_features` packs a river index into 20 bits, so more than 1,048,575 rivers would collide. This is unreachable at the sizes that have been run, but not documented. |
| low | The world's own name is not part of the world hash, so a change to world naming would not be caught by the golden hashes. Feature lists are hashed. |
| low | Grids above 1024 x 1024 have never been run, though `validate()` accepts up to 4096 x 4096. |

## 10. Processes

* Every Godot run was a foreground process with a timeout, at most one window at a time, and each exited by
  itself. No Godot process was left running.
* I started no servers and used no ports.
* One `python` call hung on the Windows Store alias (no Python is installed). I stopped that task, and no
  process of mine was left behind. My seed check uses node instead.
* The scratch folders `output/review/`, `output/probe/` and `output/tour/` are mine and are deleted at the
  end of the review.

## Wave 2 fixes (2026-12-25)

Fix agent, wave 2 (roles: Godot engineer, build engineer). Starting commit `904b17c`; the fix is
commit `b388ae3`, and this record is the commit after it.

### What changed

- `project.godot` (the demo project around the addon): `editor/import/use_multiple_threads=false`, in
  an `[editor]` section with a comment giving the counts below. A project that uses the addon keeps
  its own setting; the addon's files are unchanged.
- `.gitignore`: `.godot-home/` (the workspace's isolation helper keeps Godot's settings, caches and
  `user://` there) and `/.wave2/` (scratch of the import trials).
- `tests/import_trials.sh` (new): repeats the first headless import on fresh clones, each with a new
  Godot home of its own, and reports crashes and incomplete imports. CONTRIBUTING: a section on the
  isolation helper and the trials script.
- The manifest's install, launch and test commands used the workspace's `"$GODOT"`; they now read
  plain `godot`, with the import first, as the README already did.

### The first-import crash, measured

Each run: `git clone` of the repository at `904b17c` into `.wave2/import-trials/<condition>/<NN>/clone`; a
new Godot home (APPDATA, LOCALAPPDATA and the XDG folders pointed into the run's own folder, so no
editor settings or caches carry over); the clone's `project.godot` patched for the condition (threaded as committed, or
`editor/import/use_multiple_threads=false`); then `"$GODOT" --headless --path . --import` with a 300 s limit. "Used home": the new home
is first filled with a copy of a home after one import (Godot's `editor_settings-4.5.tres`,
`debug.keystore` and the 3,033,680-byte `editor_doc_cache-4.5.res`), which stands for a machine where
Godot has run before; the wave-1 reviews tied the crash to that cache. Six runs per condition, run
by `tests/import_trials.sh` from one batch that took the six projects of this kind in turn, one run of
each condition at a time (2026-12-25, 12:06 to 12:24 UTC).

| Condition | Runs | Crashed | Import incomplete | Seconds, mean (range) |
|---|---|---|---|---|
| threaded (Godot's default, as committed before), empty home | 6 | 0 | 0 | 4.6 (4.4 to 5.2) |
| one thread, empty home | 6 | 0 | 0 | 4.8 (4.5 to 5.4) |
| threaded (Godot's default, as committed before), used home | 6 | **2** (exit 139) | 2 | 3.5 (2.9 to 4.1) |
| one thread, used home | 6 | **0** | 0 | 4.0 (3.8 to 4.5) |

Both crashes came as the import of the assets began (the log's last line: `reimport |
eb-garamond-latin-400-italic.woff2`, the first of 9 files): no product written, eight `.tmp` files
left, no `uid_cache.bin`. Across the eight wave-1 projects: Startup Wars and Agent Arena ran 12 imports per condition, the
other six 6; in the five projects that imported on Godot's default threads, 14 of 42 threaded imports
with a used home crashed (5, 5, 1, 1 and 2) and none of the 42 with an empty home; none of the 120
one-thread imports in all eight projects crashed. The one-thread setting cost no measurable time. **The setting is kept.**

### Commands and results

| Command | Result |
|---|---|
| `bash tests/import_trials.sh 1 <condition>/<NN> --rev=904b17c [--threads=off] [--seed-home=<used home>]`, 24 runs | the table above; one line per run in `docs/import-trials-2026-12-25.txt` |
| fresh clone of `b388ae3`, empty Godot home: `bash "$GODOT_ISO" --headless --path . --import` | exit 0, 6.8 s, no error lines |
| the same clone: `bash "$GODOT_ISO" --headless --path . -s res://tests/run_tests.gd` | **68 passed, 0 failed, 0 skipped**, exit 0 |
| the same clone: `bash "$GODOT_ISO" --headless --path . --quit-after 600` (the demo, headless) | exit 0, no error lines |
| working copy: `bash "$GODOT_ISO" --headless --path . -s res://tests/run_tests.gd` (writes `tests/last-run.txt`) | **68 passed, 0 failed, 0 skipped in 11.2 s**, exit 0 |

`$GODOT_ISO` is the workspace's isolation helper (see CONTRIBUTING); with plain `godot` these are the
README's commands. The trials script printed Godot's version with `"$GODOT" --version` before it pointed `APPDATA` and
`LOCALAPPDATA` at a run's own home; a check with both pointed at empty folders showed that
`--version` writes nothing there, and the script now runs that call with a home of its own too.

### Release folder

`builds/ronin-worldkit/` held `fonts-src`, the npm packages `@fontsource/eb-garamond` 5.3.1,
`@fontsource/ibm-plex-mono` 5.3.2 and `@fontsource/ibm-plex-sans-condensed` 5.3.1 that the builder
downloaded and that section 5 compared the bundled fonts with. They were not built from this source,
so they were removed; the same versions can be fetched again from npm to repeat that comparison. The
folder now holds two archives of the final commit: `ronin-worldkit-addon.zip` (the
`addons/ronin_worldkit/` folder, to unzip into a project's root) and `ronin-worldkit-source.zip` (the
whole repository), with LICENSE and THIRD_PARTY_NOTICES.md beside them, `SHA256SUMS.txt` and
`BUILD.txt`. No export: templates are not installed.

### Still open

- The crash is inside Godot 4.5.1 and its cause was not found; one-thread import avoided it in every
  trial here, which does not prove that it cannot happen. Running the import again remains the
  fallback, and a game that uses the addon may want the same setting.
- The open issues of section 9 are unchanged.

### Processes

The import trials ran Godot itself, headless and one at a time, with `APPDATA`, `LOCALAPPDATA` and
the XDG folders pointed into each run's own folder under `.wave2/import-trials/` (what the isolation
helper does, with a new home for every run); each batch also printed the version with
`"$GODOT" --version`, which writes nothing (see above). The trials script now makes every call through
the helper when `$GODOT_ISO` is set. Every other Godot process of these fixes ran through the
isolation helper, headless or in a window, one at a time. The batches were background shell jobs that ended by
themselves; none was left running. One stray call of `python` (the Windows Store stub, which waits for
input) hung in a background task and was stopped by its task id. No process this agent did not start
was touched.

## Wave 2 fix verification (independent verifier, 2026-12-25)

An agent that did not write the fixes (roles: software QA engineer, defensive security reviewer,
release engineer) checked the wave-2 changes on 2026-12-25, 13:35 to 15:30 UTC, at commit `61dfa0b`
(`git log 904b17c..61dfa0b`: `b388ae3` the fix (the demo project imports on one thread), `290926f` and `61dfa0b` the records). Scratch went to the git-ignored `.wave2/verify/` and was deleted
afterwards. Every Godot run went through the isolation helper (`$GODOT_ISO`), one at a time, headless except where a window is named; no Godot process of this run was left.

**Verdict: fixed and verified.** The import on one thread held in every trial, and the release archive is the final commit. Nothing found that the wave-2 record overstates.

### Tests

| Command | Result |
| --- | --- |
| working copy: `bash "$GODOT_ISO" --headless --path . --import`, then `bash "$GODOT_ISO" --headless --path . -s res://tests/run_tests.gd` (output in `tests/last-run.txt`) | import exit 0 in 6540 ms, no error lines; tests exit 0: **68 passed, 0 failed, 0 skipped, 17.0 s** |
| `builds/ronin-worldkit/ronin-worldkit-source.zip` unzipped into an empty scratch folder (183 files), then the same two commands there with a new, empty Godot home | import exit 0 in 8,323 ms, no error lines; tests exit 0: **68 passed, 0 failed, 0 skipped, 12.2 s** |
| `builds/ronin-worldkit/ronin-worldkit-addon.zip` unzipped into an empty Godot project (a two-line `project.godot`; 44 files), then `--headless --import` with a new home | exit 0, no error lines, 18 global script classes registered; `addons/ronin_worldkit/LICENSE` is inside it |

The counts are the ones the fix agent recorded.

### The one-thread import

`TRIALS_DIR=.wave2/verify/import-trials bash tests/import_trials.sh 3 verify-used-home --seed-home=<used home>`
with `$GODOT_ISO` set (each run a fresh clone and a fresh `RONIN_GODOT_HOME`; the used home made by the
verifier from one import, as in Startup Wars' record): **0 of 3** crashed, all complete.

### Release files (`../../builds/ronin-worldkit/`)

| Check | Result |
| --- | --- |
| `sha256sum -c SHA256SUMS.txt` | every file OK |
| built from the latest commit | `BUILD.txt` names `61dfa0b`, the final commit (committed at 13:18 UTC; the archives' entries carry that commit time). `git archive --format=zip --prefix=ronin-worldkit/ HEAD` and `git archive --format=zip HEAD addons/<addon folder>`, made again, give archives byte-identical to the ones in `builds/` |
| licence files | `LICENSE` and `THIRD_PARTY_NOTICES.md` inside the source archive, and beside both archives (equal to the repository's) |

### This record

The verifier's own changes (this section, `tests/last-run.txt`, the manifest and the files named
above) are committed in one commit on top of `61dfa0b`. It changes records only, no product code,
test or asset (a script it adds is one of the verifier's probes, kept beside its output), so the
release files stay those of `61dfa0b`, which this section checked; the source archive in `builds/`
is `git archive` of `61dfa0b` and so does not contain this section, and the addon archive holds only
the addon folder, which this commit does not touch. No release file was made again: a verifier does
not change release files.
