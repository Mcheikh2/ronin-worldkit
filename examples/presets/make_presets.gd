extends SceneTree
## Writes the example WorldKitParams presets in this folder. Re-run after changing a value here:
##
##   godot --headless --path . -s res://examples/presets/make_presets.gd


func _initialize() -> void:
	var presets: Dictionary = {
		"temperate_continent": {"world_seed": 7},
		"island_realm": {"world_seed": 77, "width": 384, "height": 384, "shape": WorldKitParams.Shape.ISLAND,
			"map_width_km": 900.0, "land_fraction": 0.34, "latitude_north_deg": 52.0, "latitude_south_deg": 44.0,
			"settlement_count": 24, "city_count": 2, "town_count": 7, "settlement_spacing_km": 55.0, "deposit_spacing_km": 45.0},
		"tropical_archipelago": {"world_seed": 2026, "shape": WorldKitParams.Shape.ARCHIPELAGO, "map_width_km": 1800.0,
			"latitude_north_deg": 22.0, "latitude_south_deg": 2.0, "rainfall_scale": 1.15, "settlement_spacing_km": 70.0},
		"dry_highlands": {"world_seed": 314, "land_fraction": 0.62, "mountain_strength": 1.25, "rainfall_scale": 0.55,
			"latitude_north_deg": 40.0, "latitude_south_deg": 22.0, "settlement_count": 30},
	}
	var failed: int = 0
	for preset_name: String in presets:
		var p := WorldKitParams.new()
		var values: Dictionary = presets[preset_name]
		for key: String in values:
			p.set(key, values[key])
		p.resource_name = preset_name.capitalize()
		var path: String = "res://examples/presets/%s.tres" % preset_name
		var err: Error = ResourceSaver.save(p, path)
		print("%s -> %s" % [path, error_string(err)])
		if err != OK:
			failed += 1
	quit(failed)
