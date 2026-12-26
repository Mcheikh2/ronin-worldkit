extends SceneTree
## Writes tests/golden_hashes.json: the world hashes that test_golden_hashes_across_processes expects.
## Run it only when an output change is intended, and say so in the CHANGELOG (it changes every seed).
##
##   godot --headless --path . -s res://tests/update_golden.gd

const CASES: Array[Dictionary] = [
	{"seed": 1234, "width": 160, "height": 120, "shape": WorldKitParams.Shape.CONTINENTS},
	{"seed": 77, "width": 128, "height": 128, "shape": WorldKitParams.Shape.ISLAND},
	{"seed": 2026, "width": 144, "height": 96, "shape": WorldKitParams.Shape.ARCHIPELAGO},
]


func _initialize() -> void:
	var out: Array = []
	for c in CASES:
		var p := WorldKitParams.new()
		p.world_seed = c["seed"]
		p.width = c["width"]
		p.height = c["height"]
		p.shape = c["shape"]
		var w: WorldKitData = WorldKitGenerator.new().generate(p)
		var entry: Dictionary = c.duplicate()
		entry["world_hash"] = w.world_hash
		# The world name is not part of the hash (0.1.0 worlds keep their hashes); it is checked on its own.
		entry["world_name"] = w.name
		entry["stage_hashes"] = {}
		for k: Variant in w.stage_hashes.keys():
			entry["stage_hashes"][String(k)] = w.stage_hashes[k]
		out.append(entry)
		print("seed %d %dx%d -> %s" % [c["seed"], c["width"], c["height"], w.world_hash])
	var doc: Dictionary = {
		"note": "Written by tests/update_golden.gd. Same seed and params must give these hashes in any later process.",
		"godot": Engine.get_version_info().get("string", ""),
		"cases": out,
	}
	var f := FileAccess.open("res://tests/golden_hashes.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(doc, "  ") + "\n")
	f.close()
	quit(0)
