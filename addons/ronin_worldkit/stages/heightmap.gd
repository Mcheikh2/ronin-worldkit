@tool
class_name WorldKitHeightmap
extends RefCounted
## Heightmap: domain-warped fBm, a shape mask (continents, island, archipelago), ridged mountain belts,
## sea level by land-fraction quantile, then metres above and below sea level, the ocean mask and the
## coast distance.
##
## All noise is sampled in normalised map space (the longer side spans 0..1), so the same params at
## another resolution sample the same continuous field: a 256 preview and a 1024 bake share their layout.

## Cycles of the continent noise across the map at feature_scale = 1.
const CONTINENT_CYCLES: float = 2.6
## Ocean components smaller than this share of the map that do not touch the border stay land
## (below-sea basins that the hydrology stage may fill as lakes).
const MIN_OCEAN_SHARE: float = 0.004


## Continental shelf depth and width, then the continental slope down to the abyssal plain (km).
const SHELF_DEPTH_M: float = 150.0
const SHELF_WIDTH_KM: float = 60.0
const SLOPE_WIDTH_KM: float = 150.0


## Runs the heightmap stage: writes elevation, uplift, ocean, coast_distance and slope.
static func run(world: WorldKitData) -> void:
	var raw: PackedFloat32Array = sample_raw(world)
	apply_sea_level(world, raw)
	finish_terrain(world)
	shape_bathymetry(world)


## Reshapes ocean depths into a shelf, a slope and an abyssal plain by distance to the coast, keeping a
## quarter of the noise depth for variety. Real sea floors are smooth next to the noise-built land, and
## depth contours then run parallel to the coasts as on survey charts. Ocean cells stay below sea level.
static func shape_bathymetry(world: WorldKitData) -> void:
	var p: WorldKitParams = world.params
	var n: int = world.cell_count()
	var elev: PackedFloat32Array = world.elevation
	var coast: PackedFloat32Array = world.coast_distance
	var ocean: PackedByteArray = world.ocean
	var deep: float = p.ocean_depth_m
	var abyss: float = deep * 0.78
	for i in n:
		if ocean[i] == 0:
			continue
		var d_km: float = -coast[i] * world.cell_km
		var z: float
		if d_km < SHELF_WIDTH_KM:
			z = SHELF_DEPTH_M * d_km / SHELF_WIDTH_KM
		elif d_km < SHELF_WIDTH_KM + SLOPE_WIDTH_KM:
			z = lerpf(SHELF_DEPTH_M, abyss, smoothstep(0.0, 1.0, (d_km - SHELF_WIDTH_KM) / SLOPE_WIDTH_KM))
		else:
			z = lerpf(abyss, deep, smoothstep(0.0, 900.0, d_km - SHELF_WIDTH_KM - SLOPE_WIDTH_KM))
		var depth: float = lerpf(z, -elev[i], 0.25)
		elev[i] = -maxf(depth, 2.0)


## The unscaled terrain field (no units) and the uplift layer.
static func sample_raw(world: WorldKitData) -> PackedFloat32Array:
	var p: WorldKitParams = world.params
	var w: int = world.width
	var h: int = world.height
	var n: int = w * h
	var s: int = p.world_seed
	var longest: float = float(maxi(w, h))
	var span_x: float = float(w) / longest
	var span_y: float = float(h) / longest
	var freq: float = CONTINENT_CYCLES * p.feature_scale
	if p.shape == WorldKitParams.Shape.ARCHIPELAGO:
		freq *= 2.3

	var cont := FastNoiseLite.new()
	cont.seed = WorldKitSeed.noise_seed(s, WorldKitSeed.SALT_CONTINENT)
	cont.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	cont.frequency = 1.0
	cont.fractal_type = FastNoiseLite.FRACTAL_FBM
	cont.fractal_octaves = p.noise_octaves
	cont.fractal_lacunarity = 2.0
	cont.fractal_gain = 0.5
	cont.domain_warp_enabled = p.warp_strength > 0.0
	cont.domain_warp_type = FastNoiseLite.DOMAIN_WARP_SIMPLEX
	cont.domain_warp_amplitude = p.warp_strength
	cont.domain_warp_frequency = 0.6
	cont.domain_warp_fractal_type = FastNoiseLite.DOMAIN_WARP_FRACTAL_INDEPENDENT
	cont.domain_warp_fractal_octaves = 2
	cont.domain_warp_fractal_gain = 0.4

	var macro := FastNoiseLite.new()
	macro.seed = WorldKitSeed.noise_seed(s, WorldKitSeed.SALT_MACRO)
	macro.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	macro.frequency = 1.0
	macro.fractal_type = FastNoiseLite.FRACTAL_FBM
	macro.fractal_octaves = 2

	var ridge := FastNoiseLite.new()
	ridge.seed = WorldKitSeed.noise_seed(s, WorldKitSeed.SALT_RIDGE)
	ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ridge.frequency = 1.0
	ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridge.fractal_octaves = maxi(p.noise_octaves - 2, 2)
	ridge.fractal_gain = 0.55

	var belt := FastNoiseLite.new()
	belt.seed = WorldKitSeed.noise_seed(s, WorldKitSeed.SALT_BELT)
	belt.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	belt.frequency = 1.0
	belt.fractal_type = FastNoiseLite.FRACTAL_FBM
	belt.fractal_octaves = 2
	belt.domain_warp_enabled = true
	belt.domain_warp_type = FastNoiseLite.DOMAIN_WARP_SIMPLEX
	belt.domain_warp_amplitude = 0.35
	belt.domain_warp_frequency = 1.2

	var island_rng: RandomNumberGenerator = WorldKitSeed.rng_for(s, WorldKitSeed.SALT_ISLAND)
	var island_center := Vector2(span_x * island_rng.randf_range(0.44, 0.56), span_y * island_rng.randf_range(0.44, 0.56))
	var island_radius: float = minf(span_x, span_y) * 0.42

	var raw := PackedFloat32Array()
	raw.resize(n)
	var uplift := PackedFloat32Array()
	uplift.resize(n)
	var mountain: float = p.mountain_strength
	var edge: float = p.edge_falloff
	var shape: int = p.shape
	for y in h:
		var v: float = (float(y) + 0.5) / longest
		var ey: float = minf(v, span_y - v) / span_y
		for x in w:
			var u: float = (float(x) + 0.5) / longest
			var c: float = cont.get_noise_2d(u * freq, v * freq)
			var m: float = macro.get_noise_2d(u * freq * 0.45 + 31.7, v * freq * 0.45 - 12.3)
			var e: float
			match shape:
				WorldKitParams.Shape.ISLAND:
					var d: float = Vector2(u, v).distance_to(island_center) / island_radius
					d += m * 0.35
					e = 0.55 * c + 0.95 * (0.55 - d * d * 0.9)
				WorldKitParams.Shape.ARCHIPELAGO:
					e = 0.85 * c + 0.3 * m
				_:
					e = 0.62 * c + 0.55 * m
			# Mountain belts follow the zero crossings of a warped low-frequency field: long, curving ranges.
			var b: float = absf(belt.get_noise_2d(u * freq * 0.55 + 7.1, v * freq * 0.55 + 3.3))
			var belt_mask: float = 1.0 - smoothstep(0.0, 0.2, b)
			var landness: float = smoothstep(-0.12, 0.18, e)
			var rr: float = ridge.get_noise_2d(u * freq * 2.2 + 101.0, v * freq * 2.2 - 57.0) * 0.5 + 0.5
			var up: float = belt_mask * landness
			e += mountain * up * (0.12 + 0.38 * rr * rr)
			# Gentle hills elsewhere on land.
			e += 0.06 * mountain * landness * rr
			if edge > 0.0:
				var ex: float = minf(u, span_x - u) / span_x
				var border: float = minf(ex, ey)
				e -= edge * 1.2 * (1.0 - smoothstep(0.0, 0.16, border))
			var i: int = y * w + x
			raw[i] = e
			uplift[i] = up
	world.uplift = uplift
	return raw


## Finds the sea level for params.land_fraction and converts the raw field to metres.
static func apply_sea_level(world: WorldKitData, raw: PackedFloat32Array) -> void:
	var p: WorldKitParams = world.params
	var n: int = raw.size()
	var sorted: PackedFloat32Array = raw.duplicate()
	sorted.sort()
	var cut_index: int = clampi(int(floor((1.0 - p.land_fraction) * float(n))), 0, n - 1)
	var sea: float = sorted[cut_index]
	var lo: float = sorted[0]
	var hi: float = sorted[n - 1]
	var land_span: float = maxf(hi - sea, 1.0e-6)
	var sea_span: float = maxf(sea - lo, 1.0e-6)
	var elev := PackedFloat32Array()
	elev.resize(n)
	var curve: float = p.elevation_curve
	var top: float = p.max_elevation_m
	var deep: float = p.ocean_depth_m
	for i in n:
		var r: float = raw[i]
		if r >= sea:
			var t: float = (r - sea) / land_span
			# 2 m minimum so the coast never sits exactly at sea level.
			elev[i] = 2.0 + (top - 2.0) * pow(t, curve)
		else:
			var t: float = (sea - r) / sea_span
			# A continental shelf near the coast, then the slope down to the abyss.
			elev[i] = -deep * (0.35 * pow(t, 1.2) + 0.65 * smoothstep(0.05, 0.45, t)) - 1.0
	world.elevation = elev


## Ocean mask, slope and coast distance from the current elevation. Call again after editing elevation.
static func finish_terrain(world: WorldKitData) -> void:
	var w: int = world.width
	var h: int = world.height
	var n: int = w * h
	var elev: PackedFloat32Array = world.elevation
	var below := PackedByteArray()
	below.resize(n)
	for i in n:
		if elev[i] < 0.0:
			below[i] = 1
	var sizes := PackedInt32Array()
	var comp: PackedInt32Array = WorldKitGridOps.label_components(below, w, h, false, sizes)
	var ncomp: int = sizes.size() - 1
	var is_ocean := PackedByteArray()
	is_ocean.resize(ncomp + 1)
	var min_cells: int = maxi(int(float(n) * MIN_OCEAN_SHARE), 16)
	for c in range(1, ncomp + 1):
		if sizes[c] >= min_cells:
			is_ocean[c] = 1
	# Below-sea water touching the map border is open ocean whatever its size.
	for x in w:
		for j: int in [x, (h - 1) * w + x]:
			if comp[j] > 0:
				is_ocean[comp[j]] = 1
	for y in h:
		for j: int in [y * w, y * w + w - 1]:
			if comp[j] > 0:
				is_ocean[comp[j]] = 1
	var ocean := PackedByteArray()
	ocean.resize(n)
	var land := PackedByteArray()
	land.resize(n)
	for i in n:
		var c: int = comp[i]
		if c > 0 and is_ocean[c] == 1:
			ocean[i] = 1
		else:
			land[i] = 1
	world.ocean = ocean
	var far: float = float(maxi(w, h))
	var to_sea: PackedFloat32Array = WorldKitGridOps.distance_to(ocean, w, h, far)
	var to_land: PackedFloat32Array = WorldKitGridOps.distance_to(land, w, h, far)
	var coast := PackedFloat32Array()
	coast.resize(n)
	for i in n:
		coast[i] = to_sea[i] if ocean[i] == 0 else -to_land[i]
	world.coast_distance = coast
	world.slope = WorldKitGridOps.slope(elev, w, h, world.cell_km * 1000.0)
