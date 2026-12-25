extends "res://tests/framework/test_suite.gd"
## Roads: connected paths between settlements that never cross water, one network per land mass, a road
## mask that matches the paths, and the switches and detour factor behave.

const Fixtures := preload("res://tests/framework/fixtures.gd")


func _find(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		i = parent[i]
	return i


func test_roads_are_continuous_dry_paths() -> void:
	var w: WorldKitData = Fixtures.world_towns()
	check(w.roads.size() > 0, "the towns world has roads")
	var gaps: int = 0
	var wet: int = 0
	var wrong_ends: int = 0
	var bad_bridges: int = 0
	var bad_length: int = 0
	var on_mask := PackedByteArray()
	on_mask.resize(w.cell_count())
	for road in w.roads:
		var a: WorldKitData.Settlement = w.settlements[road.from_index]
		var b: WorldKitData.Settlement = w.settlements[road.to_index]
		if road.cells[0] != a.cell or road.cells[road.cells.size() - 1] != b.cell:
			wrong_ends += 1
		var steps: float = 0.0
		for k in road.cells.size():
			var c: int = road.cells[k]
			on_mask[c] = 1
			var wt: int = w.water[c]
			if wt == WorldKitData.Water.OCEAN or wt == WorldKitData.Water.LAKE:
				wet += 1
			if k > 0:
				var d: Vector2i = w.cell_xy(c) - w.cell_xy(road.cells[k - 1])
				if absi(d.x) > 1 or absi(d.y) > 1 or d == Vector2i.ZERO:
					gaps += 1
				steps += Vector2(d).length()
		for c in road.bridges:
			if w.water[c] != WorldKitData.Water.RIVER or not road.cells.has(c):
				bad_bridges += 1
		if absf(road.length_km - steps * w.cell_km) > 1.0e-3 * maxf(road.length_km, 1.0):
			bad_length += 1
	check_eq(wrong_ends, 0, "roads that do not start and end at their settlements")
	check_eq(gaps, 0, "road steps that are not to a neighbouring cell")
	check_eq(wet, 0, "road cells in the sea or a lake")
	check_eq(bad_bridges, 0, "bridges that are not river cells of their road")
	check_eq(bad_length, 0, "roads whose length does not match their path")
	check(w.road_mask == on_mask, "road_mask marks exactly the road cells")


func test_one_network_per_land_mass() -> void:
	var w: WorldKitData = Fixtures.world_towns()
	var count: int = w.settlements.size()
	var parent := PackedInt32Array()
	parent.resize(count)
	for i in count:
		parent[i] = i
	var trunks: int = 0
	for road in w.roads:
		var ra: int = _find(parent, road.from_index)
		var rb: int = _find(parent, road.to_index)
		if ra != rb:
			parent[ra] = rb
		if road.trunk:
			trunks += 1
	var masses: Dictionary = {}
	var split: int = 0
	var crossing: int = 0
	for i in count:
		var lm: int = w.settlements[i].landmass
		if not masses.has(lm):
			masses[lm] = _find(parent, i)
		elif masses[lm] != _find(parent, i):
			split += 1
	for road in w.roads:
		if w.settlements[road.from_index].landmass != w.settlements[road.to_index].landmass:
			crossing += 1
	check_eq(split, 0, "settlements cut off from the road network of their land mass")
	check_eq(crossing, 0, "roads between different land masses")
	check_eq(trunks, count - masses.size(), "trunk roads form a spanning tree of each land mass")


func test_roads_can_be_switched_off() -> void:
	var p: WorldKitParams = Fixtures.params_default()
	p.roads_enabled = false
	var w: WorldKitData = WorldKitGenerator.new().generate(p)
	check(w.settlements.size() > 1, "settlements still placed")
	check_eq(w.roads.size(), 0, "no roads when roads_enabled is false")
	var marked: int = 0
	for v in w.road_mask:
		marked += v
	check_eq(marked, 0, "empty road mask when roads are off")


func test_detour_factor_controls_shortcuts() -> void:
	var w: WorldKitData = Fixtures.world_towns()
	var counts: Array[int] = []
	for factor: float in [1.15, 1.7, 3.5]:
		w.params.road_detour_factor = factor
		var shortcuts: int = 0
		for link in WorldKitRoads.plan_links(w):
			if link.z == 0:
				shortcuts += 1
		counts.append(shortcuts)
	w.params.road_detour_factor = 1.7
	check(counts[0] >= counts[1] and counts[1] >= counts[2], "fewer shortcuts as the detour factor grows (%s)" % str(counts))
	check(counts[0] > counts[2], "a strict detour factor adds shortcuts (%s)" % str(counts))
