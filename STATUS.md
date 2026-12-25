# Ronin WorldKit: status

Updated 2026-12-25. Status: **incomplete** (work just started).

## Plan

1. Research competitors and open-source implementations (research/ronin-worldkit.md).
2. ARCHITECTURE.md: modules, data flow, determinism rules.
3. Pipeline in `addons/ronin_worldkit/`, stage by stage:
   heightmap (fBm + domain warp + continent/island masks) -> hydraulic and thermal erosion ->
   priority-flood depression filling, flow direction, accumulation, rivers and lakes ->
   climate (latitude, lapse rate, wind moisture with rain shadows) -> Whittaker biomes ->
   settlements (site scoring + Poisson-disc spacing) and roads -> resources.
4. Godot integration: `WorldKitParams` Resource, `WorldData`, Image/ImageTexture baking, TileMapLayer painter,
   editor preview plugin.
5. Headless tests (determinism hash across runs, invariants per stage), benchmarks at 256/512/1024.
6. Demo: topographic survey plate (hypsometric tints, hillshade, contours, rivers, labelled settlements,
   seed and parameter panel), RoninCapture screenshots.
7. Open-source package and docs.

## Next steps

- Research and architecture.
