# Third-party notices

Ronin WorldKit itself is MIT-licensed (see [LICENSE](LICENSE)). This file lists everything in or around the
repository that was made by someone else. Versions and licences below were read from each package's own
`package.json` and `LICENSE` file on 2026-12-25, not typed from memory.

The addon folder carries its own licence (`addons/ronin_worldkit/LICENSE`) and, since 0.2.0, its own notices
file (`addons/ronin_worldkit/THIRD_PARTY_NOTICES.md`), so a game that copies only that folder keeps both.

## The addon (`addons/ronin_worldkit/`)

The addon contains no third-party code, fonts or images. It calls only Godot's built-in classes
(`FastNoiseLite`, `Image`, `AStarGrid2D`, `Geometry2D`, `HashingContext`, `Thread`, `TileMapLayer`, ...).

| Component | Licence | Bundled? | Notes |
|---|---|---|---|
| [Godot Engine](https://godotengine.org) 4.5 | MIT | no, required to run | Godot's own third-party components (FastNoiseLite among them) are listed at <https://godotengine.org/license> and in the engine's `COPYRIGHT.txt` |

## The demo project (`demo/`)

Three font families, bundled unmodified as the `latin` WOFF2 subsets distributed by
[Fontsource](https://fontsource.org). Each file in `demo/fonts/` is byte-identical to the file of the same
name in the npm package (checked with `cmp`). The full licence text of each family is next to the fonts.

| Font | Files in `demo/fonts/` | npm package | Licence | Copyright | Licence file |
|---|---|---|---|---|---|
| EB Garamond | `eb-garamond-latin-400-normal`, `-400-italic`, `-500-normal`, `-600-normal` (.woff2) | `@fontsource/eb-garamond` 5.3.1 | SIL Open Font License 1.1 (`OFL-1.1`) | Copyright 2017 The EB Garamond Project Authors (https://github.com/octaviopardo/EBGaramond12) | `demo/fonts/OFL-EB-Garamond.txt` |
| IBM Plex Sans Condensed | `ibm-plex-sans-condensed-latin-400-normal`, `-500-normal`, `-600-normal` (.woff2) | `@fontsource/ibm-plex-sans-condensed` 5.3.1 | SIL Open Font License 1.1 (`OFL-1.1`) | Copyright 2019 IBM Corp. All rights reserved. | `demo/fonts/OFL-IBM-Plex-Sans-Condensed.txt` |
| IBM Plex Mono | `ibm-plex-mono-latin-400-normal` (.woff2) | `@fontsource/ibm-plex-mono` 5.3.2 | SIL Open Font License 1.1 (`OFL-1.1`) | Copyright 2017 IBM Corp. All rights reserved. | `demo/fonts/OFL-IBM-Plex-Mono.txt` |

The npm packages give `"Google Inc."` as author and `github.com/fontsource/font-files` as repository; the
copyright holders above are taken from the licence files inside the packages. The fonts are not modified,
so the OFL's conditions on modified versions do not apply; the fonts may be redistributed with the demo but
not sold on their own (OFL condition 1).

`icon.svg` was drawn for this project and is covered by the MIT licence.

## Development and documentation tools (not distributed)

| Component | Licence | Where | Use |
|---|---|---|---|
| `addons/ronin_capture/ronin_capture.gd` (RoninCapture) | RONIN Labs internal tool; its header states no licence | copied into this repository, autoloaded by the demo | saves in-engine screenshots only when the demo is started with `-- --ronin-shots=DIR`; it does nothing otherwise and is not part of the addon. Delete the file and the `[autoload]` entry in `project.godot` if you fork the demo and do not want it |
| `termshot.mjs` (RONIN Labs shared tool) | RONIN Labs internal tool | outside this repository | rendered the terminal screenshots `09-tests-termshot.png`, `10-benchmark-termshot.png` and `12-minimal-generate-termshot.png` |
| [playwright-core](https://github.com/microsoft/playwright) 1.66.1 | Apache-2.0 | outside this repository | used by `termshot.mjs` to render terminal output to PNG |
| `winshot.ps1` (RONIN Labs shared tool) | RONIN Labs internal tool | outside this repository | captured the editor window for `08-editor-inspector-preview.png` and the example window for `11-tilemap-example-window.png` |
| npm `@fontsource/*` packages | `OFL-1.1` in each `package.json` | installed outside this repository with `npm install --ignore-scripts` | source of the bundled font files |

None of these tools is needed to use the addon, run the demo or run the tests.

## Project documents

`CODE_OF_CONDUCT.md` is the Contributor Covenant, version 2.1, taken from the Contributor Covenant
repository (`github.com/EthicalSource/contributor_covenant`, file `content/version/2/1/code_of_conduct.md`
on the `release` branch). Only the page's front matter was removed and the contact placeholder filled in;
its own Attribution section is kept. The repository's `LICENSE.md` is the Hippocratic License 3.0, and
neither it nor the files downloaded say plainly which licence covers the Code of Conduct text itself, so no
licence is claimed for it here; see https://www.contributor-covenant.org for the project's own terms.
