extends SceneTree
## Example: generate a world from a preset (or the defaults) and print what it holds.
##
##   godot --headless --path . -s res://examples/minimal_generate.gd
##   godot --headless --path . -s res://examples/minimal_generate.gd -- --preset=res://examples/presets/dry_highlands.tres --size=256
##
## In a game you would write the same three lines in any script:
##   var params: WorldKitParams = load("res://my_world.tres")
##   var world: WorldKitData = WorldKitGenerator.new().generate(params)
##   var city: WorldKitData.Settlement = world.settlements[0]


func _initialize() -> void:
	var params := WorldKitParams.new()
	params.world_seed = 7
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--preset="):
			params = load(arg.substr(9)) as WorldKitParams
		elif arg.begins_with("--seed="):
			params.world_seed = int(arg.substr(7))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--size="):
			params = params.duplicate_for_size(int(arg.substr(7)))
	var gen := WorldKitGenerator.new()
	gen.stage_completed.connect(func(stage: StringName, ms: float) -> void: print("  %-12s %7.0f ms" % [stage, ms]))
	print("Generating seed %d on %d x %d cells (%.2f km each)..." % [params.world_seed, params.width, params.height, params.cell_km()])
	var world: WorldKitData = gen.generate(params)

	print("\n%s  ·  hash %s" % [world.name, world.world_hash.left(16)])
	var s: Dictionary = world.summary()
	print("land %.1f %%, %d rivers, %d lakes (%d closed), %d settlements, %d roads, %d deposits" % [
		float(s["land_fraction"]) * 100.0, s["rivers"], s["lakes"], s["closed_lakes"], s["settlements"], s["roads"], s["deposits"]])

	print("\nLargest settlements:")
	var ranks: Array[String] = ["city", "town", "village"]
	var towns: Array[WorldKitData.Settlement] = world.settlements.duplicate()
	towns.sort_custom(func(a: WorldKitData.Settlement, b: WorldKitData.Settlement) -> bool: return a.population > b.population)
	for k in mini(5, towns.size()):
		var c: WorldKitData.Settlement = towns[k]
		var lat: float = world.latitude_of_row(int(c.position.y))
		print("  %-14s %-7s pop %6d  %4.1f°N  %s%s" % [c.name, ranks[c.rank], c.population, lat,
			"coast " if c.coastal else "", "river" if c.on_river else ""])

	var rivers: Array[WorldKitData.River] = world.rivers.duplicate()
	rivers.sort_custom(func(a: WorldKitData.River, b: WorldKitData.River) -> bool: return a.length_km > b.length_km)
	print("\nLongest rivers:")
	for k in mini(5, rivers.size()):
		var r: WorldKitData.River = rivers[k]
		print("  %-14s %6.0f km  order %d  %6.0f m³/s at the mouth" % [r.name if r.name != "" else "(unnamed)", r.length_km,
			r.strahler, r.discharge[r.discharge.size() - 1]])

	print("\nBiomes by share of land:")
	var shares: Dictionary = WorldKitBiomes.land_shares(world)
	var keys: Array = shares.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return float(shares[a]) > float(shares[b]))
	for key: Variant in keys.slice(0, 6):
		print("  %-26s %5.1f %%" % [world.biome_table.biomes[world.biome_table.find_key(key)].display_name, float(shares[key]) * 100.0])

	# Point queries: any cell by index, or a smooth sample of a float layer at a position in cells.
	var i: int = world.settlements[0].cell if not world.settlements.is_empty() else world.index(world.width / 2, world.height / 2)
	var where: String = ("%s (cell %d)" % [world.settlements[0].name, i]) if not world.settlements.is_empty() else "cell %d" % i
	print("\nAt %s: %s, %.1f m above sea level, %.1f °C, %.0f mm/yr" % [where, world.biome_at(i).display_name,
		world.elevation[i], world.temperature[i], world.precipitation[i]])
	var centre := Vector2(world.width, world.height) * 0.5
	print("Map centre, bilinear sample: %.0f m, %.1f °C" % [world.sample(world.elevation, centre), world.sample(world.temperature, centre)])
	quit(0)
