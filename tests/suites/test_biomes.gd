extends "res://tests/framework/test_suite.gd"
## Biomes: the exact lookup table agrees with the rule scan, every cell of a world follows the rules,
## custom tables are honoured and broken tables are reported.

const Fixtures := preload("res://tests/framework/fixtures.gd")


func _custom_table() -> WorldKitBiomeTable:
	var t := WorldKitBiomeTable.new()
	t.shelf_depth_m = 100.0
	var list: Array[WorldKitBiome] = [
		WorldKitBiome.make(&"sea", "Sea", WorldKitBiome.Kind.DEEP_OCEAN, Color("33506b")),
		WorldKitBiome.make(&"shelf", "Shelf", WorldKitBiome.Kind.SHALLOW_SEA, Color("5d7f99")),
		WorldKitBiome.make(&"mere", "Mere", WorldKitBiome.Kind.LAKE, Color("6f95ad")),
		WorldKitBiome.make(&"pan", "Pan", WorldKitBiome.Kind.SALT_FLAT, Color("e8dfcc")),
		WorldKitBiome.make(&"frost", "Frost", WorldKitBiome.Kind.LAND, Color("f0f0ea")).box(-1000.0, 5.0, -1.0, 1.0e9),
		WorldKitBiome.make(&"dry", "Dry", WorldKitBiome.Kind.LAND, Color("d8c48f")).box(5.0, 1000.0, -1.0, 800.0),
		WorldKitBiome.make(&"green", "Green", WorldKitBiome.Kind.LAND, Color("6f8f57")).box(5.0, 1000.0, 800.0, 1.0e9),
	]
	t.biomes = list
	return t


func test_lookup_matches_rule_scan() -> void:
	var table := WorldKitBiomeTable.create_default()
	var errors: PackedStringArray = table.validate()
	check(errors.is_empty(), "the default table is valid: " + "; ".join(errors))
	table.build_lookup()
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	var mismatches: int = 0
	var samples: int = 0
	for k in 20000:
		var t: float = rng.randf_range(-40.0, 40.0)
		var pr: float = rng.randf_range(0.0, 5000.0)
		var e: float = rng.randf_range(-50.0, 6000.0)
		if table.classify_land(t, pr, e) != table.classify_land_bruteforce(t, pr, e):
			mismatches += 1
		samples += 1
	# Every bound exactly and just below it (lower bounds are inclusive, upper bounds exclusive).
	var ts: Array[float] = []
	var ps: Array[float] = []
	for b in table.biomes:
		if b.kind != WorldKitBiome.Kind.LAND:
			continue
		for v: float in [b.min_temp_c, b.max_temp_c]:
			ts.append(v)
			ts.append(v - 0.001)
		for v: float in [b.min_precip_mm, b.max_precip_mm]:
			ps.append(v)
			ps.append(v - 0.01)
	for t in ts:
		for pr in ps:
			for e: float in [-1.0, 0.0, 3399.99, 3400.0, 5000.0]:
				if table.classify_land(t, pr, e) != table.classify_land_bruteforce(t, pr, e):
					mismatches += 1
				samples += 1
	check_eq(mismatches, 0, "lookup and rule scan disagree (of %d samples)" % samples)
	check(table.lookup_size() > 0, "the lookup table was built")


func test_world_cells_follow_the_rules() -> void:
	var w: WorldKitData = Fixtures.world_default()
	var table: WorldKitBiomeTable = w.biome_table
	var deep: int = table.find_key(&"deep_ocean")
	var shallow: int = table.find_key(&"shallow_sea")
	var lake: int = table.find_key(&"lake")
	var salt: int = table.find_key(&"salt_flat")
	var wrong: int = 0
	var kinds: Dictionary = {}
	for i in w.cell_count():
		var expected: int
		if w.ocean[i] == 1:
			expected = shallow if w.elevation[i] > -table.shelf_depth_m else deep
		elif w.lake_id[i] > 0:
			expected = lake
		elif w.lake_id[i] < 0:
			expected = salt
		else:
			expected = table.classify_land_bruteforce(w.temperature[i], w.precipitation[i], w.elevation[i])
			kinds[expected] = true
		if w.biome[i] != expected:
			wrong += 1
	check_eq(wrong, 0, "cells whose biome does not follow the table")
	check(kinds.size() >= 5, "at least five land biomes on the default world (got %d)" % kinds.size())
	var shares: Dictionary = WorldKitBiomes.land_shares(w)
	var total: float = 0.0
	for k: Variant in shares.keys():
		total += float(shares[k])
	check_near(total, 1.0, 1.0e-6, "land shares add up to 1")


func test_custom_table_is_used() -> void:
	var p: WorldKitParams = Fixtures.params_default()
	p.biome_table = _custom_table()
	var gen := WorldKitGenerator.new()
	gen.stop_after = &"biomes"
	var w: WorldKitData = gen.generate(p)
	check_eq(w.biome_table.biomes.size(), 7, "the world keeps the custom table")
	var frost: int = w.biome_table.find_key(&"frost")
	var dry: int = w.biome_table.find_key(&"dry")
	var green: int = w.biome_table.find_key(&"green")
	var counts := PackedInt32Array([0, 0, 0])
	var wrong: int = 0
	for i in w.cell_count():
		if w.ocean[i] == 1 or w.lake_id[i] != 0:
			continue
		var t: float = w.temperature[i]
		var expected: int = frost if t < 5.0 else (dry if w.precipitation[i] < 800.0 else green)
		if w.biome[i] != expected:
			wrong += 1
		counts[[frost, dry, green].find(expected)] += 1
	check_eq(wrong, 0, "land cells not classified by the custom rules")
	check(counts[0] > 0 and counts[1] > 0 and counts[2] > 0, "all three custom land biomes occur (%s)" % str(counts))
	var shelf: int = w.biome_table.find_key(&"shelf")
	var sea: int = w.biome_table.find_key(&"sea")
	var bad_sea: int = 0
	for i in w.cell_count():
		if w.ocean[i] == 1 and w.biome[i] != (shelf if w.elevation[i] > -100.0 else sea):
			bad_sea += 1
	check_eq(bad_sea, 0, "sea cells split at the custom shelf depth")


func test_validate_reports_broken_tables() -> void:
	check(not WorldKitBiomeTable.new().validate().is_empty(), "an empty table is reported")
	var no_salt := _custom_table()
	var kept: Array[WorldKitBiome] = []
	for b in no_salt.biomes:
		if b.kind != WorldKitBiome.Kind.SALT_FLAT:
			kept.append(b)
	no_salt.biomes = kept
	check(not no_salt.validate().is_empty(), "a table without a salt-flat biome is reported")
	var empty_box := _custom_table()
	empty_box.biomes[5].box(10.0, 10.0, 0.0, 100.0)
	check(not empty_box.validate().is_empty(), "an empty climate box is reported")
	var twice := _custom_table()
	twice.biomes.append(WorldKitBiome.make(&"sea2", "Sea 2", WorldKitBiome.Kind.DEEP_OCEAN, Color.BLACK))
	check(not twice.validate().is_empty(), "two biomes of one water kind are reported")
	check(_custom_table().validate().is_empty(), "the custom table itself is valid")


## A null entry in a table (the inspector's "Add Element" makes one) used to pass the biome stage with a
## warning and then break WorldKitBaker.biome_image with a script error (review of 2026-12-25). The world's
## own copy of the table drops it; the caller's table keeps it.
func test_null_entries_are_dropped_from_the_world_copy() -> void:
	var table: WorldKitBiomeTable = WorldKitBiomeTable.create_default()
	var real: int = table.biomes.size()
	table.biomes.insert(0, null)
	table.biomes.append(null)
	var p := WorldKitParams.new()
	p.world_seed = 5
	p.width = 64
	p.height = 48
	p.biome_table = table
	var gen := WorldKitGenerator.new()
	gen.stop_after = &"biomes"
	var w: WorldKitData = gen.generate(p)
	check_eq(w.biome_table.biomes.size(), real, "the world's table has every real biome and no null entry")
	check_eq(table.biomes.size(), real + 2, "the caller's table is not changed")
	var img: Image = WorldKitBaker.biome_image(w)
	check(img != null and img.get_size() == Vector2i(64, 48), "biome_image works on the world")
	var layer := TileMapLayer.new()
	layer.tile_set = WorldKitTilePainter.make_swatch_tileset(w.biome_table, 4)
	check_eq(WorldKitTilePainter.paint_biomes(w, layer), w.cell_count(), "the TileMapLayer painter paints every cell")
	layer.free()
