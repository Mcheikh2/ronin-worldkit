# Benchmarks

All numbers on this page were measured once, on one machine, on 2026-12-25. They are not averages over
machines and they say nothing about other hardware. The raw output of the last run is
[benchmark-last-run.txt](benchmark-last-run.txt), and a terminal capture of that same run is
[screenshots/10-benchmark-termshot.png](screenshots/10-benchmark-termshot.png).

## Method

```sh
godot --headless --path . -s res://tests/benchmark.gd -- --sizes=256,512,1024 --repeats=3 --seed=7
```

* `tests/benchmark.gd` generates the default `WorldKitParams` (seed 7, a 2400 km wide map, continents) at each
  size, three times per size, on the main thread, one world at a time.
* Stage times come from `WorldKitData.stage_msec`, measured with `Time.get_ticks_usec()` around each stage,
  before that stage is hashed. "Stages total" is their sum. "Wall" is the whole `generate()` call: stages,
  SHA-256 hashing of every stage and world setup.
* The tables give the minimum and the median of the three runs. Three runs is a small sample: read the
  numbers as "about", not to the millisecond.
* "Layers" is the size of the packed layers of one world (every layer listed by
  `WorldKitData.stage_layers()` plus the resource layers), counted from the arrays. "Process peak static
  memory" is `OS.get_static_memory_peak_usage()` at the end of the run (all three sizes, three worlds each).
* Land/sea agreement compares each cell of the 256 world with the majority of the block of cells it covers
  in the larger world.

Machine and build:

| | |
|---|---|
| Engine | Godot 4.5.1-stable (official), the editor binary run headless; `OS.is_debug_build()` = true |
| OS | Windows 11 Pro |
| CPU | AMD Ryzen 9 7900X 12-Core Processor (24 logical cores); the generator uses one |
| Threads | one; stages are single-threaded by design |

Not measured: other CPUs, Linux, macOS, mobile, the Forward+ renderer. A release export was measured in
wave 3; see "Release export and larger grids" below.

## Results

Minimum of 3 runs, milliseconds:

| size | cells | heightmap | erosion | climate | hydrology | biomes | resources | settlements | roads | stages total | wall |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 256 | 65,536 | 168 | 414 | 104 | 87 | 10 | 78 | 146 | 15 | 1,024 | 1,039 |
| 512 | 262,144 | 681 | 1,632 | 413 | 336 | 39 | 310 | 580 | 48 | 4,179 | 4,237 |
| 1024 | 1,048,576 | 2,579 | 6,834 | 1,729 | 1,336 | 146 | 1,224 | 2,429 | 222 | 16,718 | 16,948 |

Median of 3 runs, milliseconds:

| size | heightmap | erosion | climate | hydrology | biomes | resources | settlements | roads | stages total | wall |
|---|---|---|---|---|---|---|---|---|---|---|
| 256 | 168 | 417 | 106 | 88 | 11 | 78 | 146 | 15 | 1,030 | 1,045 |
| 512 | 713 | 1,653 | 419 | 338 | 39 | 315 | 589 | 50 | 4,229 | 4,289 |
| 1024 | 2,624 | 7,016 | 1,792 | 1,361 | 146 | 1,248 | 2,479 | 227 | 17,239 | 17,496 |

Per size, from the same run:

| size | cell size | distinct world hashes over 3 runs | layers | land share | lakes (closed) | rivers | settlements | roads | deposits |
|---|---|---|---|---|---|---|---|---|---|
| 256 | 9.4 km | 1 (`934d9c83…`) | 5.4 MB | 0.423 | 56 (8) | 237 | 36 | 46 | 149 |
| 512 | 4.7 km | 1 (`e81672de…`) | 21.7 MB | 0.423 | 76 (11) | 257 | 36 | 43 | 180 |
| 1024 | 2.3 km | 1 (`89bbed53…`) | 86.7 MB | 0.423 | 89 (16) | 289 | 36 | 44 | 219 |

* Process peak static memory: 205 MB.
* Land/sea agreement: 256 vs 512: 99.53 %; 256 vs 1024: 99.76 %.

## Reading the numbers

* **Cost grows linearly with the number of cells.** 4 times the cells costs 4.1 times (256 to 512) and 4.0
  times (512 to 1024) the stage time; about 16 µs per cell at every size on this machine.
* **Erosion is the largest stage** (about 40 %): five stream-power iterations, each a full priority-flood
  routing plus one implicit pass, then the infill's routing. Fewer `erosion_iterations` is the first knob for
  faster previews.
* **The same seed gives the same world**: one distinct hash per size over three runs (and the test
  suite compares hashes against values stored by an earlier process). The demo, generating on a worker
  thread inside a windowed app, shows the same hashes for seed 7 at 512 (`e81672de3227`) and 1024
  (`89bbed536f20`) as this headless benchmark, and `examples/bake_layers.gd` gave `934d9c83…` at 256.
* **Resolution changes detail, not layout.** Land/sea agree on 99.5 % or more of cells and the land share is
  the same to three decimals, but counts of small features grow with resolution (more lakes and rivers pass
  the area and discharge thresholds on finer grids), and settlements are not placed in the same spots or
  given the same names across sizes (observed: the town Bogrova is in the north-west of the 1024 world and in
  the south of the 512 one). Pick one working resolution per game.
* A 512 world is about 4 s in this debug build, so generate on a worker thread (the demo and the editor
  preview do) or at load time behind a progress screen, not during a frame.

## Release export and larger grids (wave 3, 2026-12-26)

The same `tests/benchmark.gd`, run on 2026-12-26 while other agents were building on the machine, so every
number here is slower than the table above and noisier (the debug run's three 512 worlds took 5.1, 8.1 and
8.0 s). Read the release and debug columns against each other, not against the 2026-12-25 run.

From the repository root, with the studio's tools (`$RONIN_ROOT/tools`; plain `godot` works the same way
outside the studio):

```sh
# release export of this project (export_presets.cfg, preset "Windows Desktop")
bash "$RONIN_ROOT/tools/godot-export.sh" . "Windows Desktop" <scratch>/ronin-worldkit.exe release
GODOT=<scratch>/ronin-worldkit.exe RONIN_GODOT_HOME=<scratch>/home bash "$RONIN_ROOT/tools/godot-iso.sh" \
  --headless -s res://tests/benchmark.gd -- --sizes=512,1024 --repeats=3 --seed=7
# the debug editor binary, right after
bash "$RONIN_ROOT/tools/godot-iso.sh" --headless --path . -s res://tests/benchmark.gd -- --sizes=512,1024 --repeats=3 --seed=7
# larger grids, debug editor binary, one run each
bash "$RONIN_ROOT/tools/godot-iso.sh" --headless --path . -s res://tests/benchmark.gd -- --sizes=2048 --repeats=1 --seed=7
bash "$RONIN_ROOT/tools/godot-iso.sh" --headless --path . -s res://tests/benchmark.gd -- --sizes=4096 --repeats=1 --seed=7
```

| Grid | Build | Wall, minimum of 3 | Wall, median of 3 | World hash |
|---|---|---|---|---|
| 512 x 512 | release export | 4,002 ms | 4,511 ms | `e81672de322730a7` |
| 512 x 512 | debug editor binary | 5,099 ms | 7,978 ms | `e81672de322730a7` |
| 1024 x 1024 | release export | 19,270 ms | 19,880 ms | `89bbed536f203508` |
| 1024 x 1024 | debug editor binary | 21,254 ms | 27,278 ms | `89bbed536f203508` |

* The release export took 22 % less time at 512 and 9 % less at 1024 (minimums); with three runs on a busy
  machine, read this as "somewhat faster", not as a ratio. The world hashes are the same in both builds and
  the same as the 2026-12-25 run, so the release build computes the same worlds.
* A release build does not track static memory: `OS.get_static_memory_peak_usage()` returns 0 there.

| Grid | Cells | Stages total | Wall | Largest stage | Layers | Peak static memory | World hash |
|---|---|---|---|---|---|---|---|
| 2048 x 2048 | 4,194,304 | 153,718 ms | 155,753 ms | erosion 75,312 ms | 346.8 MB | 633 MB | `28fb2f9745867b7c` |
| 4096 x 4096 | 16,777,216 | 510,354 ms | 515,327 ms | erosion 244,099 ms | 1,387.1 MB | 2,459 MB | `09e0482ed5875ac8` |

* About 37 µs per cell at 2048 and 30 µs at 4096, against 16 µs at the smaller sizes on 2026-12-25. These
  runs shared the machine with other builds, so they do not tell how much of the difference comes from the
  grid size itself (larger arrays fit the CPU caches less well) and how much from the load.
* The 4096 world has 101 lakes (32 closed), 368 rivers, 36 settlements and 47 roads; the 2048 world 91
  lakes (19 closed), 319 rivers, 36 settlements and 46 roads. Land share 0.423 at both, as at 256 to 1024.

## Other timings observed (not benchmarks)

These were read once from the programs' own output while making the screenshots and examples; they were not
repeated and include whatever else the machine was doing.

| Where | What | Time |
|---|---|---|
| Demo, windowed, worker thread (screenshot 01) | 512 world, seed 7 (wall time shown in the record) | 4.2 s |
| Demo, windowed, worker thread (screenshot 06) | 512 archipelago, seed 2026 | 4.3 s |
| Demo, windowed, worker thread (screenshot 07) | 1024 world, seed 7 | 16.6 s |
| Editor inspector preview (screenshot 08) | 160 x 160 copy of the temperate continent preset | 443 ms |
| `examples/minimal_generate.gd --preset=island_realm` (screenshot 12) | 384 x 384 island; stage times heightmap 374, erosion 857, climate 231, hydrology 178, biomes 18, resources 164, settlements 305, roads 27 ms | about 2.2 s of stages |
| Test suite (screenshot 09) | 64 tests in 11 suites | 9.7 s |
| Test suite after the review fixes (`tests/last-run.txt`, screenshot review-tests-termshot, 2026-12-25) | 68 tests in 11 suites | 10.0 s |
| Test suite, wave 3 (screenshot 15-tests-wave3-termshot, 2026-12-26, busy machine) | 72 tests: 71 in 11 suites and 1 live check | 19.0 s (16.4 s in a release export) |
