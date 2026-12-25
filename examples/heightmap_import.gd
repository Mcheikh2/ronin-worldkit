extends SceneTree
## Example: run the pipeline on your own terrain instead of the built-in noise. Erosion, climate, rivers,
## lakes, biomes, resources, settlements and roads are computed on top of the heightmap you give.
##
##   godot --headless --path . -s res://examples/heightmap_import.gd -- --image=path/to/height.png
##
## A grayscale image maps black to --min (metres) and white to --max; without --image the example builds
## a ridge-and-basin test terrain in code. The relief is saved to res://output/heightmap_import.png.


func _initialize() -> void:
	var image_path: String = ""
	var min_m: float = -2500.0
	var max_m: float = 2600.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--image="):
			image_path = arg.substr(8)
		elif arg.begins_with("--min="):
			min_m = float(arg.substr(6))
		elif arg.begins_with("--max="):
			max_m = float(arg.substr(6))
	var params := WorldKitParams.new()
	params.world_seed = 11
	params.width = 256
	params.height = 192
	params.map_width_km = 800.0
	params.settlement_count = 14
	params.settlement_spacing_km = 50.0
	var elevation: PackedFloat32Array
	if image_path != "":
		var img := Image.load_from_file(image_path)
		if img == null or img.is_empty():
			push_error("could not read " + image_path)
			quit(1)
			return
		elevation = WorldKitGenerator.elevation_from_image(img, params, min_m, max_m)
	else:
		elevation = _test_terrain(params.width, params.height)
	var world: WorldKitData = WorldKitGenerator.new().generate_from_elevation(params, elevation)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://output"))
	var out: String = ProjectSettings.globalize_path("res://output/heightmap_import.png")
	WorldKitBaker.relief_image(world).save_png(out)
	print("saved ", out)
	print(world.summary())
	quit(0)


## A north-south ridge with a lee basin and a coastal plain, sea to the west (metres), roughened with a
## little fixed-seed noise: on a perfectly smooth surface water runs in straight lines.
func _test_terrain(w: int, h: int) -> PackedFloat32Array:
	var noise := FastNoiseLite.new()
	noise.seed = 4
	noise.frequency = 0.035
	noise.fractal_octaves = 5
	var out := PackedFloat32Array()
	out.resize(w * h)
	for y in h:
		for x in w:
			var u: float = float(x) / float(w - 1)
			var v: float = float(y) / float(h - 1)
			var coast: float = 0.18 + 0.05 * sin(v * 9.0)
			var e: float = (u - coast) * 900.0
			e += 2200.0 * exp(-pow((u - 0.45 - 0.04 * sin(v * 6.0)) / 0.06, 2.0))
			e -= 500.0 * exp(-pow((u - 0.72) / 0.12, 2.0) - pow((v - 0.5) / 0.25, 2.0))
			e += 160.0 * noise.get_noise_2d(x, y)
			if u < coast:
				e = -(coast - u) * 9000.0 - 40.0
			out[y * w + x] = e
	return out
