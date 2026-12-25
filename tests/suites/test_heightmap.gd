extends "res://tests/framework/test_suite.gd"
## Heightmap stage: land fraction, ranges, ocean mask, coast distance, shapes, resolution independence.

const Fixtures := preload("res://tests/framework/fixtures.gd")


func _terrain(p: WorldKitParams) -> WorldKitData:
	var gen := WorldKitGenerator.new()
	gen.stop_after = &"heightmap"
	return gen.generate(p)


func test_land_fraction_matches_target() -> void:
	for target: float in [0.25, 0.42, 0.6]:
		var p: WorldKitParams = Fixtures.params_default()
		p.land_fraction = target
		var w: WorldKitData = _terrain(p)
		var land: int = 0
		for i in w.cell_count():
			if w.ocean[i] == 0:
				land += 1
		var frac: float = float(land) / float(w.cell_count())
		# Small enclosed below-sea basins count as land (they become lakes), so the share may exceed the target a little.
		check(frac >= target - 0.005 and frac <= target + 0.03, "land fraction %.3f for target %.2f" % [frac, target])


func test_elevation_ranges_and_finite_values() -> void:
	var w: WorldKitData = Fixtures.world_default()
	var p: WorldKitParams = w.params
	var hi: float = -INF
	var lo: float = INF
	var finite: bool = true
	for i in w.cell_count():
		var e: float = w.elevation[i]
		if is_nan(e) or is_inf(e):
			finite = false
		hi = maxf(hi, e)
		lo = minf(lo, e)
	check(finite, "every elevation is finite")
	check(hi <= p.max_elevation_m + 1.0, "highest point %.1f m within max_elevation_m" % hi)
	check(hi >= p.max_elevation_m * 0.5, "mountains reach at least half the max elevation (got %.1f m)" % hi)
	check(lo >= -p.ocean_depth_m - 2.0, "deepest point %.1f m within ocean_depth_m" % lo)


func test_ocean_mask_is_consistent() -> void:
	var w: WorldKitData = Fixtures.world_default()
	var bad_ocean: int = 0
	for i in w.cell_count():
		if w.ocean[i] == 1 and w.elevation[i] >= 0.0:
			bad_ocean += 1
	check_eq(bad_ocean, 0, "ocean cells above sea level")
	var bad_border: int = 0
	for x in w.width:
		for i: int in [x, (w.height - 1) * w.width + x]:
			if w.elevation[i] < 0.0 and w.ocean[i] == 0:
				bad_border += 1
	check_eq(bad_border, 0, "below-sea border cells that are not ocean")


func test_coast_distance_signs() -> void:
	var w: WorldKitData = Fixtures.world_default()
	var bad: int = 0
	var bad_coast: int = 0
	for y in range(1, w.height - 1):
		for x in range(1, w.width - 1):
			var i: int = y * w.width + x
			var d: float = w.coast_distance[i]
			if (w.ocean[i] == 1 and d >= 0.0) or (w.ocean[i] == 0 and d <= 0.0):
				bad += 1
			if w.ocean[i] == 0:
				var touches: bool = w.ocean[i - 1] == 1 or w.ocean[i + 1] == 1 or w.ocean[i - w.width] == 1 or w.ocean[i + w.width] == 1
				if touches and d > 1.01:
					bad_coast += 1
	check_eq(bad, 0, "cells with the wrong coast-distance sign")
	check_eq(bad_coast, 0, "coastal land cells farther than one cell from the sea")


func test_same_layout_at_two_resolutions() -> void:
	var p: WorldKitParams = Fixtures.params_default()
	p.world_seed = 31
	p.width = 128
	p.height = 96
	var small: WorldKitData = _terrain(p)
	var big: WorldKitData = _terrain(p.duplicate_for_size(256))
	check_eq(big.height, 192, "duplicate_for_size keeps the aspect ratio")
	var agree: int = 0
	for y in small.height:
		for x in small.width:
			var a: int = small.ocean[y * small.width + x]
			var b: int = big.ocean[(2 * y) * big.width + 2 * x]
			if a == b:
				agree += 1
	var share: float = float(agree) / float(small.cell_count())
	check(share >= 0.93, "land/sea agreement between 128 and 256 is %.3f (want >= 0.93)" % share)


func test_island_shape_has_sea_border_and_one_main_island() -> void:
	var p: WorldKitParams = Fixtures.params_default()
	p.shape = WorldKitParams.Shape.ISLAND
	p.world_seed = 77
	var w: WorldKitData = _terrain(p)
	var border_land: int = 0
	for x in w.width:
		border_land += 1 - w.ocean[x]
		border_land += 1 - w.ocean[(w.height - 1) * w.width + x]
	check_eq(border_land, 0, "island maps have sea on the border")
	var land := PackedByteArray()
	land.resize(w.cell_count())
	var total: int = 0
	for i in w.cell_count():
		land[i] = 1 - w.ocean[i]
		total += land[i]
	var sizes := PackedInt32Array()
	WorldKitGridOps.label_components(land, w.width, w.height, true, sizes)
	var biggest: int = 0
	for k in range(1, sizes.size()):
		biggest = maxi(biggest, sizes[k])
	check(float(biggest) >= 0.8 * float(total), "the main island holds most of the land (%d of %d)" % [biggest, total])


func test_archipelago_has_more_land_masses() -> void:
	var counts: Array[int] = []
	for shape: int in [WorldKitParams.Shape.CONTINENTS, WorldKitParams.Shape.ARCHIPELAGO]:
		var p: WorldKitParams = Fixtures.params_default()
		p.shape = shape as WorldKitParams.Shape
		p.world_seed = 2026
		var w: WorldKitData = _terrain(p)
		var land := PackedByteArray()
		land.resize(w.cell_count())
		for i in w.cell_count():
			land[i] = 1 - w.ocean[i]
		var sizes := PackedInt32Array()
		WorldKitGridOps.label_components(land, w.width, w.height, true, sizes)
		var big_ones: int = 0
		for k in range(1, sizes.size()):
			if sizes[k] >= 8:
				big_ones += 1
		counts.append(big_ones)
	check(counts[1] > counts[0], "archipelago land masses (%d) outnumber continents (%d)" % [counts[1], counts[0]])
