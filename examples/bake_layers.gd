extends SceneTree
## Example: generate a world headless and save its layers as PNG (and the heightmap as EXR).
##
##   godot --headless --path . -s res://examples/bake_layers.gd -- --seed=7 --size=512 --out=output/layers
##
## Output folder defaults to res://output/layers (ignored by git).


func _initialize() -> void:
	var seed_value: int = 7
	var size: int = 512
	var out_dir: String = "res://output/layers"
	var shape: int = WorldKitParams.Shape.CONTINENTS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seed_value = int(arg.substr(7))
		elif arg.begins_with("--size="):
			size = int(arg.substr(7))
		elif arg.begins_with("--out="):
			out_dir = arg.substr(6)
		elif arg.begins_with("--shape="):
			shape = int(arg.substr(8))
	var params := WorldKitParams.new()
	params.world_seed = seed_value
	params.width = size
	params.height = size
	params.shape = shape as WorldKitParams.Shape
	var world: WorldKitData = WorldKitGenerator.new().generate(params)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var base: String = ProjectSettings.globalize_path(out_dir).path_join("seed%d_%d_" % [seed_value, size])
	WorldKitBaker.relief_image(world).save_png(base + "relief.png")
	WorldKitBaker.relief_image(world, true).save_png(base + "biomes.png")
	WorldKitBaker.hillshade_image(world).save_png(base + "hillshade.png")
	var rain := Gradient.new()
	rain.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	rain.colors = PackedColorArray([Color("e9dcb8"), Color("c9cf9a"), Color("7fae8c"), Color("3f7f95"), Color("244e78")])
	WorldKitBaker.layer_image(world, world.precipitation, 0.0, 3000.0, rain, false, true).save_png(base + "precipitation.png")
	var heat := Gradient.new()
	heat.offsets = PackedFloat32Array([0.0, 0.35, 0.55, 0.75, 1.0])
	heat.colors = PackedColorArray([Color("6f86a8"), Color("b9c7cf"), Color("e8e0c4"), Color("d9a46a"), Color("b0553a")])
	WorldKitBaker.layer_image(world, world.temperature, -20.0, 30.0, heat, false, true).save_png(base + "temperature.png")
	var flow := Gradient.new()
	flow.offsets = PackedFloat32Array([0.0, 1.0])
	flow.colors = PackedColorArray([Color("f2eee4"), Color("1f4f86")])
	WorldKitBaker.layer_image(world, world.discharge, 0.5, 20000.0, flow, true, true).save_png(base + "discharge.png")
	var score := Gradient.new()
	score.offsets = PackedFloat32Array([0.0, 1.0])
	score.colors = PackedColorArray([Color("f2eee4"), Color("8a2f1d")])
	WorldKitBaker.layer_image(world, world.site_score, 0.0, 0.8, score, false, true).save_png(base + "site_score.png")
	WorldKitBaker.height_image(world).save_exr(base + "height_m.exr", true)
	print("saved ", base, "*.png  world=", world.name, " hash=", world.world_hash)
	print(world.summary())
	quit(0)
