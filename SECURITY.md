# Security policy

## Supported versions

| Version | Supported |
|---|---|
| 0.2.x | yes (the current release line) |
| 0.1.x | no: 0.2.0 replaces it (see `CHANGELOG.md`, "Migration from 0.1.0") |

## What the addon does that matters for security

Ronin WorldKit is pure GDScript. It opens no network connections, starts no processes and loads no native
code. It reads only what you pass it (a `WorldKitParams` resource, an optional `Image` or elevation array)
and writes files only when you call `Image.save_*` on its output yourself. The demo writes PNG exports to
`user://exports/`; the examples write to `res://output/`.

Two things are worth knowing:

* **A `.tres` file can contain or reference scripts, and loading it can run them.** This is true of every
  Godot resource, not something WorldKit adds. Only load `WorldKitParams` files you trust. A params file can
  also ask for a very large grid: `width` and `height` are limited to 2048 by the inspector range, not when
  a file is loaded. The generator refuses params that `WorldKitParams.validate()` rejects (a side below 1,
  more than 16,777,216 cells, a map width that is not above 0 km, more than 65,535 settlements): it pushes
  one error and returns null. Within that limit a grid can still be far larger than you need, and large
  grids cost memory and time (a 4096 x 4096 grid took 515 s and peaked at 2.46 GB of static memory, once).
* **Generation time grows with the grid.** A 1024 x 1024 world takes about 17 s and 87 MB of layers on a
  desktop CPU (see [docs/BENCHMARKS.md](docs/BENCHMARKS.md)). If players can choose sizes in your game,
  clamp them, and generate on a worker thread so the game stays responsive.

## Reporting a vulnerability

Please report security problems to the project maintainers through the issue tracker. If the report
includes details that should not be public before a fix, open an issue that says only that you have a
security report and ask a maintainer for a private channel. You will get an answer within 14 days, and
a fix or a decision within 90 days. Reporters are credited in `CHANGELOG.md` unless they ask not to be.
