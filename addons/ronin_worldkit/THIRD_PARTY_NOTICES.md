# Third-party notices: the `ronin_worldkit` addon folder

This file travels with the addon: a game that copies only `addons/ronin_worldkit/` keeps it and the
addon's licence (`LICENSE`, MIT). Keep both when you copy, vendor or ship the folder. The repository's
full notices (the demo's fonts, the tools used to build and document it) are in its top-level
`THIRD_PARTY_NOTICES.md`.

The addon contains no third-party code, fonts, images or data. Every file in this folder was written
for Ronin WorldKit and is under `LICENSE` (MIT). It calls only Godot's built-in classes
(`FastNoiseLite`, `Image`, `AStarGrid2D`, `Geometry2D`, `HashingContext`, `Thread`, `TileMapLayer`, ...).

Methods described in published papers were implemented from the descriptions, not copied from code:
Priority-Flood depression filling (Barnes, Lehman and Mulla, 2014), the Budyko runoff curve, Strahler
stream order and Poisson-disc spacing.

## The engine

The addon runs on [Godot Engine](https://godotengine.org) 4.5 (MIT), which it does not contain. Godot's
own third-party components (FastNoiseLite among them) are listed at `godotengine.org/license` and in the
engine's `COPYRIGHT.txt`; a game that ships an exported build carries them with the build.
