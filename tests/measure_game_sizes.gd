extends SceneTree
## Generation time at the grid sizes of the RONIN games that adopt WorldKit (docs/ADOPTION.md):
## Genesis 256 x 160, Empires small 128 x 80, medium 176 x 110, large 240 x 150 and huge 320 x 200,
## and WorldKitHydrology.route() alone on Genesis' grid (the part Genesis would call after a terrain edit).
##
##   godot --headless --path . -s res://tests/measure_game_sizes.gd
##
## Each case runs three times in this process; the report gives the minimum and the median wall time,
## the world hash (equal on every run, or the line says so) and the counts a game would see.
## "full" is generate() with the default params at that size; "to resources" stops after the resources
## stage (no settlements, no roads), as a game that places its own towns would run it.
## Added in wave 3 (2026-12-26): the 0.1.0 adoption notes estimated these times from 256 x 256.

const RUNS: int = 3
const CASES: Array[Dictionary] = [
	{"game": "Genesis", "width": 256, "height": 160},
	{"game": "Empires small", "width": 128, "height": 80},
	{"game": "Empires medium", "width": 176, "height": 110},
	{"game": "Empires large", "width": 240, "height": 150},
	{"game": "Empires huge", "width": 320, "height": 200},
]


func _initialize() -> void:
	var info: Dictionary = Engine.get_version_info()
	print("WorldKit at the adopting games' grid sizes | Godot %s | debug build: %s | %d runs per case" % [
		info.get("string", "?"), str(OS.is_debug_build()), RUNS])
	print("case | cells | mode | min ms | median ms | world hash | lakes | rivers | settlements")
	for c in CASES:
		for mode: String in ["full", "to resources"]:
			_case(c, mode)
	_route_alone()
	quit(0)


func _case(c: Dictionary, mode: String) -> void:
	var times: Array[float] = []
	var hashes := {}
	var last: WorldKitData = null
	for k in RUNS:
		var p := WorldKitParams.new()
		p.world_seed = 7
		p.width = int(c["width"])
		p.height = int(c["height"])
		var g := WorldKitGenerator.new()
		if mode == "to resources":
			g.stop_after = &"resources"
		var t0 := Time.get_ticks_usec()
		var w: WorldKitData = g.generate(p)
		times.append(float(Time.get_ticks_usec() - t0) / 1000.0)
		hashes[w.world_hash] = true
		last = w
	times.sort()
	var hash_text: String = last.world_hash.substr(0, 16) if hashes.size() == 1 else "%d DIFFERENT hashes" % hashes.size()
	print("%s | %d | %s | %.0f | %.0f | %s | %d | %d | %d" % [c["game"], last.cell_count(), mode, times[0],
		times[times.size() / 2], hash_text, last.lakes.size(), last.rivers.size(), last.settlements.size()])


func _route_alone() -> void:
	var p := WorldKitParams.new()
	p.world_seed = 7
	p.width = 256
	p.height = 160
	var g := WorldKitGenerator.new()
	g.stop_after = &"erosion"
	var w: WorldKitData = g.generate(p)
	var cell_m: float = w.cell_km * 1000.0
	var times: Array[float] = []
	for k in RUNS:
		var t0 := Time.get_ticks_usec()
		var r: WorldKitHydrology.Route = WorldKitHydrology.route(w.elevation, w.ocean, w.width, w.height, cell_m)
		times.append(float(Time.get_ticks_usec() - t0) / 1000.0)
		if r == null:
			print("route() returned null")
			return
	times.sort()
	print("Genesis route() alone | %d | Priority-Flood only | %.1f | %.1f | - | - | - | -" % [w.cell_count(), times[0], times[times.size() / 2]])
