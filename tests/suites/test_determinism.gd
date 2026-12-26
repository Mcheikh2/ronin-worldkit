extends "res://tests/framework/test_suite.gd"
## Same seed and params -> byte-identical output; stage seeds are isolated; hashes are stable across
## processes (golden file written by an earlier run of tests/update_golden.gd).

const Fixtures := preload("res://tests/framework/fixtures.gd")
const GOLDEN_PATH: String = "res://tests/golden_hashes.json"


func test_same_params_same_hash() -> void:
	var p: WorldKitParams = Fixtures.params_default()
	var a: WorldKitData = WorldKitGenerator.new().generate(p)
	var b: WorldKitData = WorldKitGenerator.new().generate(p)
	check_eq(a.world_hash.length(), 64, "world hash is a SHA-256 hex string")
	check_eq(b.world_hash, a.world_hash, "world hash of a second run")
	for stage in WorldKitGenerator.STAGES:
		check_eq(b.stage_hashes.get(stage, ""), a.stage_hashes.get(stage, "x"), "stage hash %s" % stage)


func test_layers_byte_identical_and_hash_is_sensitive() -> void:
	var a: WorldKitData = Fixtures.world_default()
	var b: WorldKitData = WorldKitGenerator.new().generate(Fixtures.params_default())
	check(a.elevation == b.elevation, "elevation bytes equal")
	check(a.precipitation == b.precipitation, "precipitation bytes equal")
	check(a.discharge == b.discharge, "discharge bytes equal")
	check(a.biome == b.biome, "biome bytes equal")
	check_eq(b.settlements.size(), a.settlements.size(), "settlement count")
	var before: String = b.hash_stage(&"hydrology")
	b.discharge[b.cell_count() / 2] += 0.001
	check(b.hash_stage(&"hydrology") != before, "changing one discharge value changes the hydrology hash")


func test_different_seeds_differ() -> void:
	var p: WorldKitParams = Fixtures.params_default()
	var a: WorldKitData = Fixtures.world_default()
	p.world_seed = 1235
	var b: WorldKitData = WorldKitGenerator.new().generate(p)
	check(a.world_hash != b.world_hash, "seed 1234 and 1235 give different worlds")
	check(a.stage_hashes[&"heightmap"] != b.stage_hashes[&"heightmap"], "different terrain")


func test_negative_and_64_bit_seeds_repeat() -> void:
	var hashes: Array[String] = []
	for s: int in [-7, 1 << 40]:
		var p := WorldKitParams.new()
		p.world_seed = s
		p.width = 96
		p.height = 64
		var h1: String = WorldKitGenerator.new().generate(p).world_hash
		var h2: String = WorldKitGenerator.new().generate(p).world_hash
		check_eq(h2, h1, "seed %d repeats" % s)
		hashes.append(h1)
	check(hashes[0] != hashes[1], "seed -7 and 2^40 differ")


func test_changing_a_late_param_keeps_earlier_stages() -> void:
	var base: WorldKitData = Fixtures.world_default()
	var p: WorldKitParams = Fixtures.params_default()
	p.settlement_count = 12
	var w: WorldKitData = WorldKitGenerator.new().generate(p)
	for stage: StringName in [&"heightmap", &"erosion", &"climate", &"hydrology", &"biomes", &"resources"]:
		check_eq(w.stage_hashes[stage], base.stage_hashes[stage], "stage %s unchanged by settlement_count" % stage)
	check(w.stage_hashes[&"settlements"] != base.stage_hashes[&"settlements"], "settlements change")
	var p2: WorldKitParams = Fixtures.params_default()
	p2.river_threshold_m3s = 200.0
	var w2: WorldKitData = WorldKitGenerator.new().generate(p2)
	for stage: StringName in [&"heightmap", &"erosion", &"climate"]:
		check_eq(w2.stage_hashes[stage], base.stage_hashes[stage], "stage %s unchanged by river_threshold" % stage)
	check(w2.stage_hashes[&"hydrology"] != base.stage_hashes[&"hydrology"], "hydrology changes with the river threshold")


## Expected values come from an independent Python implementation of the same mixing (see
## docs/DECISIONS.md), so a change in Godot's integer semantics or in the code would show here first.
func test_seed_derivation_is_stable() -> void:
	check_eq(WorldKitSeed.mix32(0), 0, "mix32(0)")
	check_eq(WorldKitSeed.derive(1, WorldKitSeed.SALT_CONTINENT), 619678877, "derive(1, SALT_CONTINENT)")
	check_eq(WorldKitSeed.derive(-1, WorldKitSeed.SALT_ROADS), 444172053, "derive(-1, SALT_ROADS)")
	check_eq(WorldKitSeed.derive(1 << 40, WorldKitSeed.SALT_NAMES), 1664512297, "derive(2^40, SALT_NAMES)")
	for s: int in [0, 1, -1, 123456789, 1 << 62]:
		var d: int = WorldKitSeed.derive(s, WorldKitSeed.SALT_MACRO)
		check(d >= 0 and d <= 0xFFFFFFFF, "derive stays in 32 bits for seed %d" % s)


func test_params_survive_a_tres_round_trip() -> void:
	var p: WorldKitParams = Fixtures.params_default()
	# Inside the project (tests/out/ is git-ignored), so the test itself writes nothing outside the repository.
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/out"))
	var path: String = "res://tests/out/worldkit_test_params.tres"
	check_eq(ResourceSaver.save(p, path), OK, "save params")
	var loaded: WorldKitParams = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as WorldKitParams
	check(loaded != null, "load params")
	if loaded == null:
		return
	check_eq(WorldKitGenerator.new().generate(loaded).world_hash, Fixtures.world_default().world_hash, "same world from the reloaded .tres")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_golden_hashes_across_processes() -> void:
	if not FileAccess.file_exists(GOLDEN_PATH):
		check(false, "missing %s: run tests/update_golden.gd once and commit it" % GOLDEN_PATH)
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(GOLDEN_PATH))
	check(data is Dictionary, "golden file parses")
	if not (data is Dictionary):
		return
	var cases: Array = (data as Dictionary).get("cases", [])
	check(cases.size() >= 3, "at least three golden cases")
	for c: Dictionary in cases:
		var p := WorldKitParams.new()
		p.world_seed = int(c["seed"])
		p.width = int(c["width"])
		p.height = int(c["height"])
		p.shape = int(c["shape"]) as WorldKitParams.Shape
		var w: WorldKitData = WorldKitGenerator.new().generate(p)
		check_eq(w.world_hash, String(c["world_hash"]), "golden world hash for seed %d" % p.world_seed)
		# Wave 3: the world's name is not in its hash, so it was not covered across processes.
		if check(c.has("world_name"), "golden case for seed %d records the world name" % p.world_seed):
			check_eq(w.name, String(c["world_name"]), "golden world name for seed %d" % p.world_seed)
