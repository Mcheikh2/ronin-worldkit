extends "res://tests/framework/test_suite.gd"
## Erosion stage: material is removed, valleys deepen where water gathers, thermal relaxation reaches the
## talus slope and conserves mass, and no pit is left outside lake-sized depressions.

const Fixtures := preload("res://tests/framework/fixtures.gd")


func test_erosion_removes_material_and_deepens_valleys() -> void:
	var gen := WorldKitGenerator.new()
	gen.stop_after = &"heightmap"
	var w: WorldKitData = gen.generate(Fixtures.params_default())
	var before: PackedFloat32Array = w.elevation.duplicate()
	var r: WorldKitHydrology.Route = WorldKitHydrology.route(before, w.ocean, w.width, w.height, w.cell_km * 1000.0)
	var area := PackedFloat32Array()
	area.resize(w.cell_count())
	area.fill(1.0)
	for k in range(r.order.size() - 1, -1, -1):
		var c: int = r.order[k]
		if r.receiver[c] >= 0 and w.ocean[r.receiver[c]] == 0:
			area[r.receiver[c]] += area[c]
	WorldKitErosion.run(w)
	var vol_before: float = 0.0
	var vol_after: float = 0.0
	var drop_big: float = 0.0
	var n_big: int = 0
	var drop_small: float = 0.0
	var n_small: int = 0
	for i in w.cell_count():
		if w.ocean[i] == 1:
			continue
		vol_before += before[i]
		vol_after += w.elevation[i]
		var d: float = before[i] - w.elevation[i]
		if area[i] >= 50.0:
			drop_big += d
			n_big += 1
		elif area[i] <= 2.0:
			drop_small += d
			n_small += 1
	check(vol_after < vol_before, "erosion removes material (%.0f -> %.0f)" % [vol_before, vol_after])
	check(n_big > 0 and n_small > 0, "both large and small catchments exist")
	if n_big > 0 and n_small > 0:
		var big_mean: float = drop_big / float(n_big)
		var small_mean: float = drop_small / float(n_small)
		check(big_mean > 1.5 * small_mean, "valleys deepen more where water gathers (%.1f m vs %.1f m)" % [big_mean, small_mean])


func test_thermal_relaxation_reaches_talus_and_conserves_mass() -> void:
	var p: WorldKitParams = Fixtures.params_synthetic(41, 41)
	p.map_width_km = 41.0
	var w := WorldKitData.new()
	w.setup(p)
	var n: int = w.cell_count()
	w.elevation.resize(n)
	w.elevation.fill(100.0)
	w.elevation[20 * 41 + 20] = 6000.0
	w.ocean.resize(n)
	var mass0: float = 0.0
	for i in n:
		mass0 += w.elevation[i]
	var steps: int = 0
	while steps < 400 and WorldKitErosion.thermal_step(w, 30.0) > 0:
		steps += 1
	var mass1: float = 0.0
	for i in n:
		mass1 += w.elevation[i]
	check_near(mass1, mass0, mass0 * 1.0e-5, "thermal relaxation conserves mass")
	var talus: float = tan(deg_to_rad(30.0)) * 1000.0
	var worst: float = 0.0
	for y in range(1, 40):
		for x in range(1, 40):
			var i: int = y * 41 + x
			worst = maxf(worst, w.elevation[i] - w.elevation[i + 1] - talus)
			worst = maxf(worst, w.elevation[i] - w.elevation[i + 41] - talus)
	check(worst < 1.0, "no orthogonal drop exceeds the talus slope by more than 1 m (worst %.2f m)" % worst)
	check(w.elevation[20 * 41 + 20] < 6000.0 - 1000.0, "the spike came down")


func test_no_pits_outside_lakes() -> void:
	var w: WorldKitData = Fixtures.world_default()
	var p: WorldKitParams = w.params
	var r: WorldKitHydrology.Route = WorldKitHydrology.route(w.elevation, w.ocean, w.width, w.height, w.cell_km * 1000.0)
	var dep: WorldKitHydrology.Depressions = WorldKitHydrology.find_depressions(w.elevation, w.ocean, r.filled, w.width, w.height)
	var cell_area: float = w.cell_km * w.cell_km
	var pits: int = 0
	var deepest: float = 0.0
	for c in range(1, dep.count() + 1):
		if not WorldKitHydrology.is_lake(dep, c, p.lake_min_depth_m, p.lake_min_area_km2, cell_area) and dep.depth[c] > 0.5:
			pits += 1
			deepest = maxf(deepest, dep.depth[c])
	check_eq(pits, 0, "depressions deeper than 0.5 m that are not lakes (deepest %.1f m)" % deepest)


func test_more_strength_cuts_deeper() -> void:
	var volumes: Array[float] = []
	for strength: float in [0.02, 0.2]:
		var gen := WorldKitGenerator.new()
		gen.stop_after = &"heightmap"
		var w: WorldKitData = gen.generate(Fixtures.params_default())
		volumes.append(WorldKitErosion.fluvial_step(w, strength))
	check(volumes[1] > volumes[0] * 2.0, "strength 0.2 removes more than twice the volume of 0.02 (%.1f vs %.1f km3)" % [volumes[1], volumes[0]])
