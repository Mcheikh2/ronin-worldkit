extends SceneTree
## Benchmark: the full pipeline at several grid sizes, repeated, with per-stage wall-clock times.
##
##   godot --headless --path . -s res://tests/benchmark.gd -- --sizes=256,512,1024 --repeats=3 --seed=7
##
## Every size uses the default params (same 2400 km map, so only the resolution changes). Stage times come
## from WorldKitData.stage_msec (measured before hashing); "wall" also includes hashing and world setup.
## The report is printed and written to res://docs/benchmark-last-run.txt.

var _lines: PackedStringArray = []


func _initialize() -> void:
	var sizes := PackedInt32Array([256, 512, 1024])
	var repeats: int = 3
	var world_seed: int = 7
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sizes="):
			sizes = PackedInt32Array()
			for s in arg.substr(8).split(","):
				sizes.append(int(s))
		elif arg.begins_with("--repeats="):
			repeats = maxi(1, int(arg.substr(10)))
		elif arg.begins_with("--seed="):
			world_seed = int(arg.substr(7))
	var info: Dictionary = Engine.get_version_info()
	_out("Ronin WorldKit benchmark | %s" % Time.get_datetime_string_from_system())
	_out("Godot %s | %s | CPU: %s (%d logical cores) | debug build: %s" % [info.get("string", "?"), OS.get_name(),
		OS.get_processor_name(), OS.get_processor_count(), str(OS.is_debug_build())])
	_out("seed %d, default params (map 2400 km wide), %d runs per size, single thread" % [world_seed, repeats])
	_out("")
	var worlds: Dictionary = {}
	var header: String = "| size | cells | " + " | ".join(WorldKitGenerator.STAGES) + " | stages total | wall |"
	var rule: String = "|" + "---|".repeat(WorldKitGenerator.STAGES.size() + 4)
	var rows_min: PackedStringArray = []
	var rows_med: PackedStringArray = []
	for size in sizes:
		var p := WorldKitParams.new()
		p.world_seed = world_seed
		p.width = size
		p.height = size
		# Arrays (reference types) so appends through the Dictionary land in place.
		var per_stage: Dictionary = {}
		for stage in WorldKitGenerator.STAGES:
			per_stage[stage] = []
		var totals := PackedFloat64Array()
		var walls := PackedFloat64Array()
		var hashes: Dictionary = {}
		var world: WorldKitData = null
		for r in repeats:
			world = null
			var t0: int = Time.get_ticks_usec()
			world = WorldKitGenerator.new().generate(p)
			walls.append(float(Time.get_ticks_usec() - t0) / 1000.0)
			var total: float = 0.0
			for stage in WorldKitGenerator.STAGES:
				var ms: float = world.stage_msec[stage]
				(per_stage[stage] as Array).append(ms)
				total += ms
			totals.append(total)
			hashes[world.world_hash] = true
			_out("  %d x %d run %d: %.0f ms stages, %.0f ms wall, hash %s" % [size, size, r + 1, total, walls[r], world.world_hash.left(16)])
		var mins: PackedStringArray = []
		var meds: PackedStringArray = []
		for stage in WorldKitGenerator.STAGES:
			var a := PackedFloat64Array(per_stage[stage] as Array)
			mins.append("%.0f" % _min(a))
			meds.append("%.0f" % _median(a))
		rows_min.append("| %d | %d | %s | %.0f | %.0f |" % [size, size * size, " | ".join(mins), _min(totals), _min(walls)])
		rows_med.append("| %d | %d | %s | %.0f | %.0f |" % [size, size * size, " | ".join(meds), _median(totals), _median(walls)])
		_out("  %d x %d: %d distinct world hash(es) over %d runs; layers %.1f MB; %s" % [size, size, hashes.size(), repeats,
			float(_layer_bytes(world)) / 1048576.0, str(world.summary())])
		worlds[size] = world
	_out("")
	_out("Minimum of %d runs (ms):" % repeats)
	_out(header)
	_out(rule)
	for row in rows_min:
		_out(row)
	_out("")
	_out("Median of %d runs (ms):" % repeats)
	_out(header)
	_out(rule)
	for row in rows_med:
		_out(row)
	_out("")
	_out("Process peak static memory: %.0f MB" % (float(OS.get_static_memory_peak_usage()) / 1048576.0))
	# Layout agreement between resolutions: each cell of the smaller grid against the majority of the block
	# of cells it covers in the larger grid.
	var keys: Array = worlds.keys()
	keys.sort()
	for k in range(1, keys.size()):
		var a: WorldKitData = worlds[keys[0]]
		var b: WorldKitData = worlds[keys[k]]
		_out("Land/sea agreement %d vs %d: %.2f %%; land share %.3f vs %.3f; lakes %d vs %d; rivers %d vs %d" % [
			keys[0], keys[k], 100.0 * _agreement(a, b), a.summary()["land_fraction"], b.summary()["land_fraction"],
			a.lakes.size(), b.lakes.size(), a.rivers.size(), b.rivers.size()])
	# Not in an exported build: there a write to res:// lands in the working folder (the repository, when run
	# from it) and would replace the committed run.
	if not OS.has_feature("template"):
		var f := FileAccess.open("res://docs/benchmark-last-run.txt", FileAccess.WRITE)
		if f != null:
			f.store_string("\n".join(_lines) + "\n")
			f.close()
	quit(0)


func _agreement(small: WorldKitData, big: WorldKitData) -> float:
	var f: int = big.width / small.width
	var same: int = 0
	for y in small.height:
		for x in small.width:
			var land: int = 0
			for dy in f:
				for dx in f:
					land += 1 - big.ocean[(y * f + dy) * big.width + x * f + dx]
			var big_land: bool = land * 2 > f * f
			if big_land == (small.ocean[y * small.width + x] == 0):
				same += 1
	return float(same) / float(small.cell_count())


func _layer_bytes(w: WorldKitData) -> int:
	var total: int = 0
	var seen: Dictionary = {}
	for stage in WorldKitGenerator.STAGES:
		for layer_name in WorldKitData.stage_layers(stage):
			if seen.has(layer_name):
				continue
			seen[layer_name] = true
			var v: Variant = w.get(layer_name)
			match typeof(v):
				TYPE_PACKED_FLOAT32_ARRAY:
					total += (v as PackedFloat32Array).size() * 4
				TYPE_PACKED_INT32_ARRAY:
					total += (v as PackedInt32Array).size() * 4
				TYPE_PACKED_BYTE_ARRAY:
					total += (v as PackedByteArray).size()
	for kind: Variant in w.resource_layers.keys():
		total += (w.resource_layers[kind] as PackedFloat32Array).size() * 4
	return total


func _min(a: PackedFloat64Array) -> float:
	var m: float = INF
	for v in a:
		m = minf(m, v)
	return m


func _median(a: PackedFloat64Array) -> float:
	var s: PackedFloat64Array = a.duplicate()
	s.sort()
	var n: int = s.size()
	return s[n / 2] if n % 2 == 1 else (s[n / 2 - 1] + s[n / 2]) * 0.5


func _out(line: String) -> void:
	print(line)
	_lines.append(line)
