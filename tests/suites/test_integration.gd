extends "res://tests/framework/test_suite.gd"
## Godot integration: the full pipeline, partial runs, your own heightmap, image bakers, the TileMapLayer
## painter, worker threads and the data helpers.

const Fixtures := preload("res://tests/framework/fixtures.gd")


func test_full_pipeline_fills_every_layer() -> void:
	var w: WorldKitData = Fixtures.world_default()
	var n: int = w.cell_count()
	for stage in WorldKitGenerator.STAGES:
		check(w.stage_msec.has(stage), "stage %s was timed" % stage)
		check(w.stage_hashes.has(stage), "stage %s was hashed" % stage)
		for layer_name in WorldKitData.stage_layers(stage):
			if layer_name == "drainage_order":
				continue
			check_eq(_layer_size(w.get(layer_name)), n, "layer %s has one value per cell" % layer_name)
	var s: Dictionary = w.summary()
	check_eq(s["size"], Vector2i(160, 120), "summary size")
	check(s["rivers"] > 0 and s["settlements"] > 0 and s["roads"] > 0 and s["deposits"] > 0, "summary counts features: %s" % str(s))
	check(w.name.length() >= 3, "the world has a name")


## Length of a packed raster layer (-1 for any other value).
static func _layer_size(layer: Variant) -> int:
	match typeof(layer):
		TYPE_PACKED_FLOAT32_ARRAY:
			return (layer as PackedFloat32Array).size()
		TYPE_PACKED_INT32_ARRAY:
			return (layer as PackedInt32Array).size()
		TYPE_PACKED_BYTE_ARRAY:
			return (layer as PackedByteArray).size()
	return -1


func test_stop_after_runs_a_prefix() -> void:
	var gen := WorldKitGenerator.new()
	gen.stop_after = &"climate"
	var seen: Array[StringName] = []
	gen.stage_completed.connect(func(stage: StringName, _msec: float) -> void: seen.append(stage))
	var w: WorldKitData = gen.generate(Fixtures.params_default())
	check_eq(seen, [&"heightmap", &"erosion", &"climate"] as Array[StringName], "stages emitted in order up to climate")
	check_eq(w.stage_hashes.size(), 3, "three stage hashes")
	check(w.discharge.is_empty() and w.biome.is_empty(), "later layers stay empty")
	check_eq(w.stage_hashes[&"climate"], Fixtures.world_default().stage_hashes[&"climate"], "the prefix matches the full run")


func test_generate_from_your_own_heightmap() -> void:
	# A cone island: 1500 m at the centre, the coast at 70 % of the radius, sea beyond.
	var p: WorldKitParams = Fixtures.params_synthetic(96, 96)
	p.settlement_count = 6
	p.settlement_spacing_km = 40.0
	p.river_threshold_m3s = 5.0
	var elev := PackedFloat32Array()
	elev.resize(96 * 96)
	for y in 96:
		for x in 96:
			var r: float = Vector2(float(x) + 0.5 - 48.0, float(y) + 0.5 - 48.0).length() / 40.0
			elev[y * 96 + x] = 1500.0 * (0.7 - r) / 0.7
	var w: WorldKitData = WorldKitGenerator.new().generate_from_elevation(p, elev)
	var land: int = 0
	var wrong_side: int = 0
	for i in w.cell_count():
		if w.ocean[i] == 0:
			land += 1
		if (w.ocean[i] == 1) != (elev[i] < 0.0):
			wrong_side += 1
	check_eq(wrong_side, 0, "the coast follows the given heightmap")
	check(land > 2000 and land < 2600, "the island keeps its size (%d cells)" % land)
	check_eq(w.lakes.size(), 0, "a cone holds no lakes")
	check(w.rivers.size() > 0, "rivers run off the cone")
	var inland: int = 0
	for rv in w.rivers:
		if rv.mouth != WorldKitData.Mouth.OCEAN and rv.mouth != WorldKitData.Mouth.CONFLUENCE:
			inland += 1
	check_eq(inland, 0, "rivers on a cone end in the sea or another river")
	check(w.settlements.size() > 0, "settlements placed on the island")
	var img := Image.create_empty(64, 32, false, Image.FORMAT_L8)
	for y in 32:
		for x in 64:
			img.set_pixel(x, y, Color(float(x) / 63.0, float(x) / 63.0, float(x) / 63.0))
	var q: WorldKitParams = Fixtures.params_synthetic(32, 16)
	var from_img: PackedFloat32Array = WorldKitGenerator.elevation_from_image(img, q, -500.0, 1500.0)
	check_eq(from_img.size(), 32 * 16, "elevation_from_image resizes to the grid")
	check(from_img[0] < -400.0 and from_img[31] > 1400.0, "the image range maps to metres (%.0f .. %.0f)" % [from_img[0], from_img[31]])


func test_bakers_produce_images() -> void:
	var w: WorldKitData = Fixtures.world_default()
	var h: Image = WorldKitBaker.height_image(w)
	check(h.get_width() == w.width and h.get_height() == w.height and h.get_format() == Image.FORMAT_RF, "height image is RF at grid size")
	check_near(h.get_pixel(17, 23).r, w.elevation[23 * w.width + 17], 0.01, "height image holds metres")
	var shade: Image = WorldKitBaker.hillshade_image(w)
	check_eq(shade.get_format(), Image.FORMAT_L8, "hillshade is 8-bit grey")
	var relief: Image = WorldKitBaker.relief_image(w)
	check(relief.get_format() == Image.FORMAT_RGB8 and relief.get_size() == Vector2i(w.width, w.height), "relief image is RGB8 at grid size")
	var biomes: Image = WorldKitBaker.biome_image(w)
	var mismatched: int = 0
	for k in 200:
		var i: int = (k * 7919) % w.cell_count()
		var c: Color = biomes.get_pixel(i % w.width, i / w.width)
		var expected: Color = w.biome_at(i).color
		if c.r8 != expected.r8 or c.g8 != expected.g8 or c.b8 != expected.b8:
			mismatched += 1
	check_eq(mismatched, 0, "biome image pixels that differ from the table colours")
	var water: Image = WorldKitBaker.water_image(w)
	check(water.get_format() == Image.FORMAT_R8 and water.get_data() == w.water, "water image holds the water classes")
	var tex: ImageTexture = WorldKitBaker.texture(relief)
	check(tex != null and tex.get_size() == Vector2(w.width, w.height), "ImageTexture at grid size")
	var rain: Image = WorldKitBaker.layer_image(w, w.precipitation, 50.0, 4000.0, WorldKitBaker.default_land_ramp(), true, true)
	check_eq(rain.get_size(), Vector2i(w.width, w.height), "layer image at grid size")


func test_float_bakers_keep_values() -> void:
	var w: WorldKitData = Fixtures.world_default()
	var t: Image = WorldKitBaker.float_layer_image(w, w.temperature)
	check(t.get_format() == Image.FORMAT_RF and t.get_size() == Vector2i(w.width, w.height), "float layer image is RF at grid size")
	check_near(t.get_pixel(31, 40).r, w.temperature[40 * w.width + 31], 1.0e-4, "float layer image holds the layer values")
	var lo: float = -1000.0
	var hi: float = 3000.0
	var nrm: Image = WorldKitBaker.height_image_normalized(w, lo, hi)
	check_eq(nrm.get_format(), Image.FORMAT_RF, "normalised height image is RF")
	var worst: float = 0.0
	var outside: int = 0
	for k in 300:
		var i: int = (k * 6007) % w.cell_count()
		var v: float = nrm.get_pixel(i % w.width, i / w.width).r
		if v < 0.0 or v > 1.0:
			outside += 1
		worst = maxf(worst, absf(v - clampf((w.elevation[i] - lo) / (hi - lo), 0.0, 1.0)))
	check_eq(outside, 0, "normalised heights outside 0..1")
	check(worst < 1.0e-5, "normalised height maps min_m to 0 and max_m to 1 (worst error %s)" % str(worst))


func test_tilemap_painter() -> void:
	var w: WorldKitData = Fixtures.world_default()
	var table: WorldKitBiomeTable = w.biome_table
	var layer := TileMapLayer.new()
	layer.tile_set = WorldKitTilePainter.make_swatch_tileset(table, 4)
	var count: int = WorldKitTilePainter.paint_biomes(w, layer)
	check_eq(count, w.cell_count(), "one tile per cell")
	var wrong: int = 0
	for k in 300:
		var i: int = (k * 104729) % w.cell_count()
		var at: Vector2i = layer.get_cell_atlas_coords(w.cell_xy(i))
		if at != w.biome_at(i).tile_atlas_coords or layer.get_cell_source_id(w.cell_xy(i)) != 0:
			wrong += 1
	check_eq(wrong, 0, "tiles that do not show their cell's biome")
	var coarse := TileMapLayer.new()
	coarse.tile_set = layer.tile_set
	var painted: int = WorldKitTilePainter.paint_biomes(w, coarse, 0, Rect2i(40, 30, 64, 40), 4)
	check_eq(painted, 16 * 10, "a region painted every 4th cell")
	check_eq(coarse.get_used_rect(), Rect2i(0, 0, 16, 10), "the coarse layer starts at the region origin")
	var lakes_only := TileMapLayer.new()
	lakes_only.tile_set = layer.tile_set
	var lake_tile: int = table.find_key(&"lake")
	var lake_cells: int = WorldKitTilePainter.paint_custom(w, lakes_only, func(world: WorldKitData, i: int) -> Vector3i:
		return Vector3i(0, lake_tile, 0) if world.water[i] == WorldKitData.Water.LAKE else Vector3i(-1, 0, 0))
	var expected_lake_cells: int = 0
	for v in w.water:
		if v == WorldKitData.Water.LAKE:
			expected_lake_cells += 1
	check_eq(lake_cells, expected_lake_cells, "a custom picker paints only the cells it accepts")
	layer.free()
	coarse.free()
	lakes_only.free()


func test_generation_on_a_worker_thread() -> void:
	var p: WorldKitParams = Fixtures.params_default()
	var thread := Thread.new()
	thread.start(func() -> String: return WorldKitGenerator.new().generate(p).world_hash)
	var threaded_hash: String = thread.wait_to_finish()
	check_eq(threaded_hash, Fixtures.world_default().world_hash, "a worker thread builds the same world")


func test_data_helpers() -> void:
	var w: WorldKitData = Fixtures.world_default()
	var i: int = w.index(37, 51)
	check_eq(w.cell_xy(i), Vector2i(37, 51), "index and cell_xy round-trip")
	check_near(w.sample(w.elevation, w.cell_center(i)), w.elevation[i], 1.0e-3, "sampling at a cell centre returns the cell")
	var mid: float = w.sample(w.elevation, w.cell_center(i) + Vector2(0.5, 0.0))
	check_near(mid, (w.elevation[i] + w.elevation[i + 1]) * 0.5, 1.0e-2, "sampling between two cells interpolates")
	check(absf(w.latitude_of_row(0) - 60.0) < 0.5 and absf(w.latitude_of_row(w.height - 1) - 24.0) < 0.5, "rows span the latitude range")
	var p: WorldKitParams = Fixtures.params_default()
	var small: WorldKitParams = p.duplicate_for_size(64)
	check_eq(small.height, 48, "duplicate_for_size keeps the aspect ratio")
	check_near(small.cell_km() * 64.0, p.cell_km() * 160.0, 1.0e-6, "duplicate_for_size keeps the map extent")


## A biome table saved in its own file is an external sub-resource, which Godot 4.5's duplicate(true) shares
## with the caller. The world must own a copy: later edits must not leak in, and two worlds generated at once
## on different threads must not rebuild the same table's lookup arrays (review of 2026-12-25).
func test_external_biome_table_is_copied() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/out"))
	var path: String = "res://tests/out/worldkit_test_table.tres"
	check_eq(ResourceSaver.save(WorldKitBiomeTable.create_default(), path), OK, "save the table as its own file")
	var table: WorldKitBiomeTable = load(path) as WorldKitBiomeTable
	if not check(table != null, "load the table"):
		return
	var p := WorldKitParams.new()
	p.world_seed = 3
	p.width = 64
	p.height = 48
	p.biome_table = table
	var gen := WorldKitGenerator.new()
	gen.stop_after = &"biomes"
	var w: WorldKitData = gen.generate(p)
	check(w.params.biome_table != table, "the world's params hold their own copy of the table")
	check(w.biome_table != table and w.biome_table.biomes[4] != table.biomes[4], "the biome stage classified with a copy of the table and of its biomes")
	var before: Color = w.biome_table.biomes[4].color
	table.biomes[4].color = Color(1.0, 0.0, 0.0)
	check_eq(w.biome_table.biomes[4].color, before, "editing the caller's table afterwards leaves the world unchanged")
	check(p.duplicate_for_size(32).biome_table != table, "duplicate_for_size copies an external table too")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Params that code or a .tres file can set but the inspector cannot: validate() names them, and the generator
## refuses them with an error instead of returning a broken world (review of 2026-12-25: a 0-wide grid used to
## give a "world" with a hash after dozens of script errors).
func test_invalid_params_are_refused() -> void:
	var p := WorldKitParams.new()
	check(p.validate().is_empty(), "the defaults are valid")
	p.width = 0
	check(not p.validate().is_empty(), "a zero-width grid is reported")
	p.width = 4097
	p.height = 4096
	check(not p.validate().is_empty(), "a grid of more than 2^24 cells is reported")
	p.width = 4096
	check(p.validate().is_empty(), "4096 x 4096 is the largest valid grid")
	p.width = 1 << 40
	p.height = 1 << 40
	check(not p.validate().is_empty(), "a grid whose cell count overflows 64 bits is reported")
	p.width = 64
	p.height = 64
	p.map_width_km = 0.0
	check(not p.validate().is_empty(), "a zero map width is reported")
	p.map_width_km = NAN
	check(not p.validate().is_empty(), "a NaN map width is reported")
	p.map_width_km = 2400.0
	p.settlement_count = 70000
	check(not p.validate().is_empty(), "more settlements than the roads stage can index is reported")
	var bad := WorldKitParams.new()
	bad.width = 0
	expect_error("WorldKit: invalid params")
	check(WorldKitGenerator.new().generate(bad) == null, "generate() returns null for a zero-width grid")
	var small := WorldKitParams.new()
	small.width = 16
	small.height = 16
	var heights := PackedFloat32Array()
	heights.resize(10)
	expect_error("generate_from_elevation needs width * height")
	check(WorldKitGenerator.new().generate_from_elevation(small, heights) == null, "generate_from_elevation() returns null for a heightmap of the wrong size")
	expect_error("elevation_from_image needs a non-empty Image")
	check(WorldKitGenerator.elevation_from_image(Image.new(), small, 0.0, 100.0).is_empty(), "elevation_from_image() returns nothing for an empty image")


# Wave 3: a stop_after that names no stage (a typo) ran every stage without a word.
func test_unknown_stop_after_is_refused() -> void:
	var gen := WorldKitGenerator.new()
	gen.stop_after = &"climat"
	expect_error("stop_after 'climat' is not a stage")
	check(gen.generate(Fixtures.params_default()) == null, "generate refuses an unknown stop_after")
	gen.stop_after = &"roadz"
	expect_error("stop_after 'roadz' is not a stage")
	var p: WorldKitParams = Fixtures.params_synthetic(32, 32)
	var flat := PackedFloat32Array()
	flat.resize(32 * 32)
	flat.fill(100.0)
	check(gen.generate_from_elevation(p, flat) == null, "generate_from_elevation refuses it too")
	gen.stop_after = &""
	check(gen.generate(Fixtures.params_synthetic(32, 32)) != null, "empty stop_after runs everything")
