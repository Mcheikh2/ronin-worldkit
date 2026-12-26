extends "res://tests/framework/test_suite.gd"
## Hydrology: every land cell drains, the drainage order is topological, water is conserved, dry basins
## hold shrunken salt lakes and wet basins spill, flats hold no water, and rivers are connected polylines
## with consistent Strahler orders and names.

const Fixtures := preload("res://tests/framework/fixtures.gd")


## A plateau at 500 m with a 300 m deep round bowl in the middle and a ring of sea around the map.
## `hot_and_dry` puts it in the tropics with little rain; otherwise it lies in a cold, rainy high latitude.
func _bowl_world(hot_and_dry: bool) -> WorldKitData:
	var size: int = 64
	var p: WorldKitParams = Fixtures.params_synthetic(size, size)
	p.wind_mode = WorldKitParams.WindMode.FIXED
	if hot_and_dry:
		p.latitude_north_deg = 5.0
		p.latitude_south_deg = -5.0
		p.rainfall_scale = 0.1
	else:
		p.latitude_north_deg = 70.0
		p.latitude_south_deg = 65.0
		p.rainfall_scale = 3.0
	var elev := PackedFloat32Array()
	elev.resize(size * size)
	for y in size:
		for x in size:
			var e: float = 500.0
			if x < 3 or y < 3 or x >= size - 3 or y >= size - 3:
				e = -100.0
			else:
				var r: float = Vector2(float(x) + 0.5 - 32.0, float(y) + 0.5 - 32.0).length() / 14.0
				if r < 1.0:
					e = 500.0 - 300.0 * (1.0 - r * r)
			elev[y * size + x] = e
	var gen := WorldKitGenerator.new()
	gen.stop_after = &"biomes"
	return gen.generate_from_elevation(p, elev)


func test_every_land_cell_drains_to_the_sea_or_the_edge() -> void:
	var w: WorldKitData = Fixtures.world_default()
	var n: int = w.cell_count()
	var order: PackedInt32Array = w.drainage_order
	var pos := PackedInt32Array()
	pos.resize(n)
	pos.fill(-1)
	var dup: int = 0
	for k in order.size():
		if pos[order[k]] >= 0:
			dup += 1
		pos[order[k]] = k
	check_eq(dup, 0, "cells listed twice in drainage_order")
	var wrong_members: int = 0
	var land: int = 0
	for i in n:
		if w.ocean[i] == 0:
			land += 1
		if (w.ocean[i] == 0) != (pos[i] >= 0):
			wrong_members += 1
	check_eq(order.size(), land, "drainage_order holds every land cell")
	check_eq(wrong_members, 0, "land cells missing from drainage_order, or ocean cells in it")
	var reached := PackedByteArray()
	reached.resize(n)
	var bad_order: int = 0
	var bad_fill: int = 0
	var bad_edge: int = 0
	var below_terrain: int = 0
	for k in order.size():
		var c: int = order[k]
		var r: int = w.receiver[c]
		if w.filled[c] < w.elevation[c]:
			below_terrain += 1
		if r < 0:
			var x: int = c % w.width
			var y: int = c / w.width
			if x == 0 or y == 0 or x == w.width - 1 or y == w.height - 1:
				reached[c] = 1
			else:
				bad_edge += 1
		elif w.ocean[r] == 1:
			reached[c] = 1
		else:
			if pos[r] >= k:
				bad_order += 1
			if w.filled[r] >= w.filled[c]:
				bad_fill += 1
			reached[c] = reached[r]
	var stuck: int = 0
	for c in order:
		if reached[c] == 0:
			stuck += 1
	check_eq(below_terrain, 0, "cells where the filled surface lies below the terrain")
	check_eq(bad_edge, 0, "interior cells without a receiver")
	check_eq(bad_order, 0, "receivers listed after their donors")
	check_eq(bad_fill, 0, "receivers not strictly lower on the filled surface")
	check_eq(stuck, 0, "land cells whose flow path never reaches the sea or the map edge")


## Water entering the land (runoff, and rain on lakes) and leaving it (discharge into the sea or off the map,
## plus lake evaporation), in m3/s. Each lake is also checked: inflow = evaporation + outflow.
func _balance(w: WorldKitData) -> Vector2:
	var cell_area_m2: float = w.cell_km * w.cell_km * 1.0e6
	var to_m3s: float = 0.001 * cell_area_m2 / WorldKitData.SECONDS_PER_YEAR
	var water_in: float = 0.0
	var water_out: float = 0.0
	for i in w.cell_count():
		if w.ocean[i] == 1:
			continue
		if w.lake_id[i] != 0:
			water_in += w.precipitation[i] * to_m3s
		else:
			water_in += WorldKitHydrology.cell_runoff_m3s(w.precipitation[i], w.pet[i], cell_area_m2)
		var r: int = w.receiver[i]
		if r < 0 or w.ocean[r] == 1:
			water_out += w.discharge[i]
	var evaporation: float = 0.0
	for lake in w.lakes:
		evaporation += lake.evaporation_m3s
		check_near(lake.evaporation_m3s + lake.outflow_m3s, lake.inflow_m3s, lake.inflow_m3s * 1.0e-4 + 1.0e-6, "lake %d: inflow = evaporation + outflow" % lake.id)
	return Vector2(water_in, water_out + evaporation)


func test_water_balance_closes() -> void:
	var b: Vector2 = _balance(Fixtures.world_default())
	check(b.x > 0.0, "the world gets rain")
	check_near(b.y, b.x, b.x * 1.0e-3, "runoff in = discharge to the sea + lake evaporation")


func test_lake_layers_agree() -> void:
	var w: WorldKitData = Fixtures.world_default()
	check(w.lakes.size() > 0, "the default world has lakes")
	var bad: int = 0
	for i in w.cell_count():
		var is_lake_water: bool = w.water[i] == WorldKitData.Water.LAKE
		if is_lake_water != (w.lake_id[i] > 0):
			bad += 1
	check_eq(bad, 0, "cells where the water layer and lake_id disagree")
	for lake in w.lakes:
		var wrong: int = 0
		for i in lake.cells:
			if w.lake_id[i] != lake.id + 1 or w.elevation[i] > lake.level_m + 0.001:
				wrong += 1
		for i in lake.dry_cells:
			if w.lake_id[i] != -(lake.id + 1):
				wrong += 1
		check_eq(wrong, 0, "lake %d cells carry its id and lie below its level" % lake.id)
		check(lake.closed or lake.dry_cells.is_empty(), "only closed lakes have dry beds")
		check(lake.name != "", "lake %d is named" % lake.id)


func test_dry_basin_holds_a_shrunken_salt_lake() -> void:
	var w: WorldKitData = _bowl_world(true)
	check_eq(w.lakes.size(), 1, "one lake in the bowl")
	if w.lakes.size() != 1:
		return
	var lake: WorldKitData.Lake = w.lakes[0]
	check(lake.closed, "a hot, dry basin has no outflow")
	check_eq(lake.outflow_m3s, 0.0, "closed lake outflow")
	check_near(lake.evaporation_m3s, lake.inflow_m3s, lake.inflow_m3s * 1.0e-3 + 1.0e-6, "evaporation balances inflow")
	check(not lake.dry_cells.is_empty(), "the lake shrank and left a dry bed")
	check(lake.cells.size() < lake.dry_cells.size(), "most of the bowl is salt flat (%d wet, %d dry)" % [lake.cells.size(), lake.dry_cells.size()])
	var top_wet: float = -INF
	for i in lake.cells:
		top_wet = maxf(top_wet, w.elevation[i])
	var low_dry: float = INF
	var salt: int = w.biome_table.find_key(&"salt_flat")
	var bad_biome: int = 0
	for i in lake.dry_cells:
		low_dry = minf(low_dry, w.elevation[i])
		if w.biome[i] != salt or w.water[i] == WorldKitData.Water.LAKE:
			bad_biome += 1
	check(top_wet <= low_dry + 0.011, "the water keeps to the lowest part of the bed")
	check_eq(bad_biome, 0, "dry bed cells that are not salt flat")
	var b: Vector2 = _balance(w)
	check_near(b.y, b.x, b.x * 1.0e-3 + 1.0e-6, "the dry basin's water balance closes")


func test_wet_basin_spills() -> void:
	var w: WorldKitData = _bowl_world(false)
	check_eq(w.lakes.size(), 1, "one lake in the bowl")
	if w.lakes.size() != 1:
		return
	var lake: WorldKitData.Lake = w.lakes[0]
	check(not lake.closed, "a cold, rainy basin overflows")
	check(lake.outflow_m3s > 0.0, "positive outflow")
	check(lake.dry_cells.is_empty(), "an open lake keeps its whole bed")
	check_near(lake.level_m, 500.0, 0.05, "the water stands at the spill height of the rim")
	check(lake.outlet >= 0, "the lake has an outlet")
	if lake.outlet >= 0:
		var r: int = w.receiver[lake.outlet]
		check(r >= 0 and w.lake_id[r] != lake.id + 1, "the outlet drains out of the lake")
	var b: Vector2 = _balance(w)
	check_near(b.y, b.x, b.x * 1.0e-3, "the spilled water reaches the sea (balance closes)")
	check(b.y - lake.evaporation_m3s >= lake.outflow_m3s * 0.999, "discharge into the sea includes the lake's outflow")


func test_flat_ground_holds_no_water() -> void:
	# The bowl's rim is an exactly flat plateau that the epsilon gradient tilts: none of it may count as lake.
	var w: WorldKitData = _bowl_world(false)
	var wet_flat: int = 0
	for i in w.cell_count():
		if w.lake_id[i] != 0 and w.elevation[i] >= 500.0:
			wet_flat += 1
	check_eq(wet_flat, 0, "plateau cells marked as lake")


func test_rivers_are_connected_polylines() -> void:
	var w: WorldKitData = Fixtures.world_default()
	check(w.rivers.size() > 0, "the default world has rivers")
	var seen := PackedByteArray()
	seen.resize(w.cell_count())
	var twice: int = 0
	var broken: int = 0
	var uphill_q: int = 0
	var bad_mouth: int = 0
	for rv in w.rivers:
		for k in rv.cells.size():
			var c: int = rv.cells[k]
			if seen[c] == 1:
				twice += 1
			seen[c] = 1
			if k > 0:
				var prev: int = rv.cells[k - 1]
				if w.receiver[prev] != c:
					broken += 1
				if w.discharge[c] < w.discharge[prev] - 1.0e-3:
					uphill_q += 1
		var last: int = rv.cells[rv.cells.size() - 1]
		var end: int = w.receiver[last]
		match rv.mouth:
			WorldKitData.Mouth.OCEAN:
				if end < 0 or w.ocean[end] != 1:
					bad_mouth += 1
			WorldKitData.Mouth.LAKE:
				if end < 0 or w.lake_id[end] <= 0:
					bad_mouth += 1
			WorldKitData.Mouth.CONFLUENCE:
				if end < 0 or w.water[end] != WorldKitData.Water.RIVER:
					bad_mouth += 1
			WorldKitData.Mouth.EDGE:
				if end >= 0:
					bad_mouth += 1
		if rv.points.size() >= 2 and rv.length_km <= 0.0:
			broken += 1
	var river_cells: int = 0
	var missing: int = 0
	for i in w.cell_count():
		if w.water[i] == WorldKitData.Water.RIVER:
			river_cells += 1
			if seen[i] == 0:
				missing += 1
	check_eq(twice, 0, "river cells in two polylines")
	check_eq(missing, 0, "river cells in no polyline (of %d)" % river_cells)
	check_eq(broken, 0, "polyline steps that do not follow the receivers")
	check_eq(uphill_q, 0, "polyline steps where discharge drops")
	check_eq(bad_mouth, 0, "rivers whose mouth class does not match their last cell")


func test_strahler_orders() -> void:
	var w: WorldKitData = Fixtures.world_default()
	var n: int = w.cell_count()
	var top := PackedInt32Array()
	top.resize(n)
	var top_count := PackedInt32Array()
	top_count.resize(n)
	var river: int = WorldKitData.Water.RIVER
	for c in n:
		if w.water[c] != river:
			continue
		var r: int = w.receiver[c]
		if r < 0 or w.water[r] != river:
			continue
		var o: int = w.strahler[c]
		if o > top[r]:
			top[r] = o
			top_count[r] = 1
		elif o == top[r]:
			top_count[r] += 1
	var wrong: int = 0
	var highest: int = 0
	for c in n:
		if w.water[c] != river:
			if w.strahler[c] != 0:
				wrong += 1
			continue
		var expected: int = 1 if top[c] == 0 else top[c] + (1 if top_count[c] >= 2 else 0)
		if w.strahler[c] != expected:
			wrong += 1
		highest = maxi(highest, w.strahler[c])
	check_eq(wrong, 0, "cells with a Strahler order that does not follow from their donors")
	check(highest >= 3, "the largest river reaches order 3 or more (got %d)" % highest)


func test_river_threshold_controls_river_cells() -> void:
	var base: WorldKitData = Fixtures.world_default()
	var p: WorldKitParams = Fixtures.params_default()
	p.river_threshold_m3s = 200.0
	var gen := WorldKitGenerator.new()
	gen.stop_after = &"hydrology"
	var w: WorldKitData = gen.generate(p)
	var count_base: int = 0
	var count_high: int = 0
	var new_cells: int = 0
	for i in w.cell_count():
		if base.water[i] == WorldKitData.Water.RIVER:
			count_base += 1
		if w.water[i] == WorldKitData.Water.RIVER:
			count_high += 1
			if base.water[i] != WorldKitData.Water.RIVER:
				new_cells += 1
	check(count_high < count_base, "a higher threshold keeps fewer river cells (%d < %d)" % [count_high, count_base])
	check_eq(new_cells, 0, "river cells at 200 m3/s that are not river cells at 40 m3/s")


func test_feature_names_are_unique() -> void:
	var w: WorldKitData = Fixtures.world_default()
	var names: Dictionary = {w.name: true}
	var named_rivers: int = 0
	var clashes: int = 0
	for rv in w.rivers:
		if rv.name == "":
			continue
		named_rivers += 1
		if names.has(rv.name):
			clashes += 1
		names[rv.name] = true
	for lake in w.lakes:
		if names.has(lake.name):
			clashes += 1
		names[lake.name] = true
	check(named_rivers > 0 and named_rivers <= 10, "between 1 and 10 rivers are named (got %d)" % named_rivers)
	check_eq(clashes, 0, "names shared by two features or by a feature and the world")


## The dry bed of a closed lake still routes, on the filled surface, toward the spill point that the shrunken
## lake no longer reaches. That flow must not be drawn as rivers across the salt flat (before the fix of the
## 2026-12-25 review, this world had 15 such river cells, 4 of them draining more than 0.5 m uphill on the
## terrain); rivers that reach the flat end there with mouth SINK. The params are those of
## examples/presets/dry_highlands.tres at 160 x 160 cells.
func test_no_rivers_on_dry_lake_beds() -> void:
	var p := WorldKitParams.new()
	p.world_seed = 314
	p.width = 160
	p.height = 160
	p.land_fraction = 0.62
	p.mountain_strength = 1.25
	p.rainfall_scale = 0.55
	p.latitude_north_deg = 40.0
	p.latitude_south_deg = 22.0
	var gen := WorldKitGenerator.new()
	gen.stop_after = &"hydrology"
	var w: WorldKitData = gen.generate(p)
	var dry: int = 0
	var river_on_dry: int = 0
	for i in w.cell_count():
		if w.lake_id[i] < 0:
			dry += 1
			if w.water[i] == WorldKitData.Water.RIVER:
				river_on_dry += 1
	check(dry > 0, "the dry highlands world has salt flats")
	check_eq(river_on_dry, 0, "river cells on the dry bed of a closed lake (of %d dry-bed cells)" % dry)
	var onto_flat: int = 0
	var bad_mouth: int = 0
	for rv in w.rivers:
		var end: int = w.receiver[rv.cells[rv.cells.size() - 1]]
		if end >= 0 and w.lake_id[end] < 0:
			onto_flat += 1
			if rv.mouth != WorldKitData.Mouth.SINK:
				bad_mouth += 1
	check_eq(bad_mouth, 0, "rivers that run onto a salt flat and do not end there as SINK (of %d)" % onto_flat)


# Wave 3: the naming sort key kept the river index in 20 bits, so past 1,048,575 rivers an index ran
# into the discharge bits and the wrong river was named. A world that size cannot be generated in a test
# (it needs over a million river mouths), so the key itself is checked at indices past 20 bits.
func test_river_name_key_keeps_large_indices() -> void:
	for river: int in [0, 5, (1 << 20) - 1, 1 << 20, (1 << 20) + 5, (1 << 24) - 1]:
		check_eq(WorldKitHydrology._river_of(WorldKitHydrology._name_key(123.45, river)), river, "index %d round-trips" % river)
	check(WorldKitHydrology._name_key(1.0, (1 << 24) - 1) < WorldKitHydrology._name_key(1.01, 0), "a larger discharge sorts after any index")
	check(WorldKitHydrology._name_key(1.0e7, 0) > 0 and WorldKitHydrology._name_key(1.0e9, (1 << 24) - 1) > 0, "the largest key stays positive in 64 bits")
	check(WorldKitHydrology._name_key(5.0, 3) < WorldKitHydrology._name_key(5.0, 4), "equal discharges sort by index")
