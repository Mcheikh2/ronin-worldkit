extends "res://tests/framework/test_suite.gd"
## Settlements: placed on dry land by score with Poisson-disc spacing, ranked, named uniquely, and the
## score weights change where they go.

const Fixtures := preload("res://tests/framework/fixtures.gd")


func test_sites_are_spaced_on_dry_land() -> void:
	var w: WorldKitData = Fixtures.world_towns()
	var p: WorldKitParams = w.params
	var s_list: Array[WorldKitData.Settlement] = w.settlements
	check(s_list.size() >= 20 and s_list.size() <= p.settlement_count, "20 to %d settlements placed (got %d)" % [p.settlement_count, s_list.size()])
	var spacing: float = p.settlement_spacing_km / w.cell_km
	var close: int = 0
	var wet: int = 0
	var bad_score: int = 0
	for a in s_list.size():
		var s: WorldKitData.Settlement = s_list[a]
		if w.ocean[s.cell] == 1 or w.lake_id[s.cell] != 0:
			wet += 1
		if s.score != w.site_score[s.cell] or s.score <= 0.02:
			bad_score += 1
		for b in range(a + 1, s_list.size()):
			if s.position.distance_to(s_list[b].position) < spacing - 1.0e-3:
				close += 1
	check_eq(wet, 0, "settlements in the sea or a lake")
	check_eq(close, 0, "pairs of settlements closer than settlement_spacing_km")
	check_eq(bad_score, 0, "settlements whose score is not their cell's site score")


func test_ranks_follow_scores() -> void:
	var w: WorldKitData = Fixtures.world_towns()
	var p: WorldKitParams = w.params
	var s_list: Array[WorldKitData.Settlement] = w.settlements
	var wrong_rank: int = 0
	var unsorted: int = 0
	var min_city: int = 1 << 40
	var max_village: int = 0
	for k in s_list.size():
		var s: WorldKitData.Settlement = s_list[k]
		var expected: WorldKitData.Rank = WorldKitData.Rank.VILLAGE
		if k < p.city_count:
			expected = WorldKitData.Rank.CITY
		elif k < p.city_count + p.town_count:
			expected = WorldKitData.Rank.TOWN
		if s.rank != expected:
			wrong_rank += 1
		if k > 0 and s.score > s_list[k - 1].score:
			unsorted += 1
		if s.rank == WorldKitData.Rank.CITY:
			min_city = mini(min_city, s.population)
		elif s.rank == WorldKitData.Rank.VILLAGE:
			max_village = maxi(max_village, s.population)
	check_eq(wrong_rank, 0, "settlements with the wrong rank for their place in the list")
	check_eq(unsorted, 0, "settlements listed out of score order")
	check(min_city > max_village, "every city is larger than every village (%d > %d)" % [min_city, max_village])


func test_flags_and_landmasses_match_the_terrain() -> void:
	var w: WorldKitData = Fixtures.world_towns()
	var dry := PackedByteArray()
	dry.resize(w.cell_count())
	for i in w.cell_count():
		if w.ocean[i] == 0 and w.lake_id[i] <= 0:
			dry[i] = 1
	var sizes := PackedInt32Array()
	var labels: PackedInt32Array = WorldKitGridOps.label_components(dry, w.width, w.height, false, sizes)
	var wrong: int = 0
	var coastal: int = 0
	for s in w.settlements:
		var cd: float = w.coast_distance[s.cell]
		if s.coastal != (cd > 0.0 and cd <= 1.5):
			wrong += 1
		if s.landmass != labels[s.cell]:
			wrong += 1
		if s.coastal:
			coastal += 1
	check_eq(wrong, 0, "coastal flags or land mass labels that do not match the terrain")
	check(coastal > 0, "some settlements are harbours")


func test_names_are_unique() -> void:
	var w: WorldKitData = Fixtures.world_towns()
	var used: Dictionary = {w.name: true}
	for rv in w.rivers:
		if rv.name != "":
			used[rv.name] = true
	for lake in w.lakes:
		used[lake.name] = true
	var clashes: int = 0
	var bad: int = 0
	for s in w.settlements:
		if s.name.length() < 3:
			bad += 1
		if used.has(s.name):
			clashes += 1
		used[s.name] = true
	check_eq(bad, 0, "settlements without a proper name")
	check_eq(clashes, 0, "settlement names that repeat a world, river, lake or settlement name")


func test_site_score_is_zero_where_nobody_can_live() -> void:
	var w: WorldKitData = Fixtures.world_towns()
	var bad: int = 0
	var out_of_range: int = 0
	for i in w.cell_count():
		var v: float = w.site_score[i]
		if v < 0.0 or v > 1.0:
			out_of_range += 1
		if w.ocean[i] == 1 or w.lake_id[i] != 0 or w.biome_at(i).habitability <= 0.0:
			if v != 0.0:
				bad += 1
	check_eq(out_of_range, 0, "site scores outside 0..1")
	check_eq(bad, 0, "positive site scores in the sea, in lakes, on salt flats or on uninhabitable land")


func test_coast_weight_draws_harbours() -> void:
	var counts: Array[int] = []
	for weight: float in [0.0, 3.0]:
		var p: WorldKitParams = Fixtures.params_default()
		p.settlement_count = 30
		p.settlement_spacing_km = 80.0
		p.weight_coast = weight
		p.roads_enabled = false
		var w: WorldKitData = WorldKitGenerator.new().generate(p)
		var coastal: int = 0
		for s in w.settlements:
			if s.coastal:
				coastal += 1
		counts.append(coastal)
	check(counts[1] > counts[0], "weight_coast 3 gives more harbours than 0 (%d vs %d)" % [counts[1], counts[0]])


# Wave 3: settlements could sit on the outermost cells, where a map drawn to its frame cuts the town's
# symbol (the demo's city at the edge). settlement_edge_cells keeps them off the border; its default (0)
# keeps every 0.1.0 world, which the golden hashes in test_determinism check.
func test_edge_margin_keeps_settlements_off_the_border() -> void:
	# Seed 7 on the default 160 x 120 grid puts two settlements within 4 cells of the edge (checked below).
	var bp: WorldKitParams = Fixtures.params_default()
	bp.world_seed = 7
	var base: WorldKitData = WorldKitGenerator.new().generate(bp)
	check(_near_edge(base, 4) > 0, "precondition: the fixture world has settlements within 4 cells of the edge (got %d)" % _near_edge(base, 4))
	var p: WorldKitParams = base.params.duplicate() as WorldKitParams
	p.settlement_edge_cells = 4
	var w: WorldKitData = WorldKitGenerator.new().generate(p)
	if not check(w != null, "generated with a margin of 4 cells"):
		return
	check_eq(_near_edge(w, 4), 0, "settlements within 4 cells of the edge")
	check_eq(w.settlements.size(), base.settlements.size(), "as many settlements as without the margin")
	check_eq(w.stage_hashes[&"resources"], base.stage_hashes[&"resources"], "the stages before settlements are unchanged")
	var bad := WorldKitParams.new()
	bad.settlement_edge_cells = -1
	check(not bad.validate().is_empty(), "a negative margin is refused by validate()")


func _near_edge(w: WorldKitData, cells: int) -> int:
	var n: int = 0
	for s in w.settlements:
		var x: int = s.cell % w.width
		var y: int = s.cell / w.width
		if x < cells or y < cells or x >= w.width - cells or y >= w.height - cells:
			n += 1
	return n
