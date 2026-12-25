# Contributing to Ronin WorldKit

Thank you for helping. Bug reports with a seed, pull requests and new example presets are all welcome.
By taking part you agree to the [Code of Conduct](CODE_OF_CONDUCT.md).

## Set up

1. Install [Godot 4.5](https://godotengine.org/download) (development uses 4.5.1-stable).
2. Clone the repository. The repository root is a Godot project (the demo); the addon is
   `addons/ronin_worldkit/`.
3. Import once so Godot registers the `class_name`s:

   ```sh
   godot --headless --path . --import
   ```

On Windows use the `_console.exe` build of Godot from a terminal so that output is shown.

## Run the tests

```sh
godot --headless --path . -s res://tests/run_tests.gd                    # all suites
godot --headless --path . -s res://tests/run_tests.gd -- --only=hydrology   # one suite
```

The exit code is the number of failed tests. A full run writes `tests/last-run.txt`; commit it with your
change so reviewers see the run you saw. Any engine or script error raised while a test runs fails that test,
unless the test declared it first with `expect_error("part of the message")` (for tests of error paths);
a declared error that is never raised fails the test too.

Tests live in `tests/suites/test_<area>.gd`. A test is a method named `test_...` that calls `check()`,
`check_eq()` or `check_near()` from `tests/framework/test_suite.gd`. Shared worlds are built once in
`tests/framework/fixtures.gd`; reuse them, a full generation costs time.

If you change the demo, also run its input check. It needs a window, so CI does not run it:

```sh
godot --path . --resolution 1600x900 res://tests/demo_input_tour.tscn   # exit code = number of failures
```

## Determinism rules (please read before changing a stage)

The same params must give a byte-identical world on every run. The test suite checks it with SHA-256
hashes per stage.

* Never use the global RNG (`randi()`, `randf()`, `randomize()`), the clock or anything that depends on
  thread scheduling. Get a seeded generator with `WorldKitSeed.rng_for(params.world_seed, SALT_...)` or a
  noise seed with `WorldKitSeed.noise_seed(...)`.
* Never change an existing `SALT_*` value. Add a new salt for a new random stream.
* Build feature lists in cell-index order. Sort dictionary keys as `String` before iterating them for
  output or hashing (`StringName` order changes between processes).
* Keep stages single-threaded.
* If your change alters the output on purpose, regenerate the golden hashes and say so in `CHANGELOG.md`
  under "Changed", because every seed of every user changes with it:

  ```sh
  godot --headless --path . -s res://tests/update_golden.gd
  ```

## Code style

* Typed GDScript everywhere (`var x: int`, typed arrays, return types). The project turns on the
  `untyped_declaration`, `unsafe_property_access` and `unsafe_method_access` warnings; a change should not add
  warnings.
* Addon scripts are `@tool` (the editor preview runs the real generator) and every class is prefixed
  `WorldKit`.
* Physical units in names: `_m`, `_km`, `_km2`, `_m3s`, `_deg`, `_c`, `_mm`.
* A doc comment (`##`) on every public class, function and exported property.
* No scene-tree access inside `addons/ronin_worldkit/core`, `stages`, `biome`, `bake` or `util`: generation
  must keep working on a worker thread.

## Performance

Run the benchmark before and after a change to a stage and put both tables in the pull request:

```sh
godot --headless --path . -s res://tests/benchmark.gd -- --sizes=256,512,1024 --repeats=3 --seed=7
```

Report what you measured, on which machine, and never numbers you did not measure. The method is in
[docs/BENCHMARKS.md](docs/BENCHMARKS.md).

## Screenshots

Screenshots in `docs/screenshots/` are captures of the running software only (RoninCapture for the demo,
a window capture for the editor, a terminal capture for command output). Each one is listed in
`docs/screenshots/README.md` with the command that produced it. No mock-ups.

## Pull requests

* One topic per pull request, with a short description of what changed and why.
* Tests pass locally (attach or commit `tests/last-run.txt`).
* New behaviour has a test; a bug fix has a test that failed before the fix.
* Public API changes are reflected in `docs/API.md`; user-visible changes are in `CHANGELOG.md`.
* Third-party code, fonts or assets come with their licence and an entry in `THIRD_PARTY_NOTICES.md`.

## Reporting bugs

Open an issue with the bug template. Include the Godot version, the operating system, the params (attach
the `.tres` or list the values you changed) and the seed: with those, anyone can regenerate your world
exactly.

## Inside the RONIN Labs workspace

On the RONIN Labs build machine, Godot runs through the workspace's isolation helper,
`tools/godot-iso.sh` in `ronin-apps`, instead of plain `godot`:

```sh
source "<ronin-apps>/tools/env.sh"     # sets $GODOT_ISO, $GODOT and $RONIN_ROOT
bash "$GODOT_ISO" --headless --path . --import
bash "$GODOT_ISO" --headless --path . -s res://tests/run_tests.gd
```

The helper takes the same arguments as `godot`. It keeps Godot's editor settings, editor caches and
`user://` data in `.godot-home/` inside the project (ignored by git), so runs never touch the
machine's own Godot settings and projects do not share caches. Everyone else uses the plain `godot`
commands above.

`tests/import_trials.sh` measures the first-import crash described in `VERIFICATION.md` ("Wave 2
fixes"). For each run it clones this repository afresh, gives Godot an empty home of its own (or a
copy of a used one, with `--seed-home=DIR`), imports, and reports crashes and incomplete imports:

```sh
GODOT=godot bash tests/import_trials.sh 6 my-check            # as committed
GODOT=godot bash tests/import_trials.sh 6 threaded --threads=on
```

Its clones go to `.wave2/import-trials/` (ignored by git and by Godot).
