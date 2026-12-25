# Roadmap

Plans, not promises. Each item names the problem it answers; the order is the intended order.

## 0.2: trust and speed

* **Run the CI workflow on Linux** and compare its golden hashes with the Windows ones. Cross-platform
  identity is designed for but not verified ([DECISIONS.md](docs/DECISIONS.md), D15).
* **Measure a release export.** All timings so far come from the debug editor binary; export templates were
  not available.
* **Settlements that do not move with resolution.** Today land and sea agree across resolutions (99.5 % of
  cells) but sites and names do not. Picking sites on a fixed grid in kilometres, then refining, would make a
  256 preview show the towns of the 1024 bake.
* **Faster erosion and routing.** Erosion is about 40 % of the time. Candidates: fewer routing passes per
  iteration, and per-row work on `WorkerThreadPool` where the result cannot depend on scheduling.
* **Run the demo's input check in CI** (`tests/demo_input_tour.tscn` covers the keys, sliders, buttons and
  Export PNG but needs a window), and add a check of the hover readout, which screenshot 14 shows but no
  test asserts.

## 0.3: more of a world

* **Regions or provinces**: a partition of each land mass into regions around settlements, with an
  adjacency graph (what `ronin-empires` builds by hand today).
* **Sea routes and ferries** between land masses, so islands get connected networks.
* **Monthly climate** (temperature and rainfall per month) for seasons, growing seasons and snow.
* **Coast types** (cliffs, beaches, marshes, deltas) from slope, wave exposure and discharge.
* **Save and load `WorldKitData`** in a compact binary file, so a game can ship a pre-generated world.

## Later

* A 3D example that feeds the float heightmap to a terrain addon.
* Wrap-around (cylindrical) maps for strategy games that loop east to west.
* Plate tectonics as an optional heightmap stage.
* An inspector button that bakes the layers of the edited params to image files.
* Adoption in `ronin-genesis` (see [docs/ADOPTION.md](docs/ADOPTION.md)).

## Not planned

* Infinite or chunk-by-chunk generation: the hydrology needs the whole map.
* Voronoi or hex-cell worlds: the library is raster by design (D1).
