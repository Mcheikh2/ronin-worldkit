@tool
class_name WorldKitGenerator
extends RefCounted
## Runs the WorldKit pipeline and returns a WorldKitData.
##
## [codeblock]
## var params := WorldKitParams.new()
## params.world_seed = 42
## var world: WorldKitData = WorldKitGenerator.new().generate(params)
## print(world.summary())
## [/codeblock]
##
## `generate()` touches no scene tree and uses no global random state, so it may run on a worker Thread.
## Each stage is timed (world.stage_msec) and hashed (world.stage_hashes); world.world_hash combines them.

## Emitted after each stage (on the thread that runs `generate`).
signal stage_completed(stage: StringName, msec: float)

## Stage names in run order.
const STAGES: Array[StringName] = [&"heightmap", &"erosion", &"climate", &"hydrology", &"biomes",
	&"resources", &"settlements", &"roads"]

## Compute SHA-256 hashes after each stage (cheap; turn off only when profiling the stages themselves).
var hash_stages: bool = true
## Stop after this stage (empty = run everything). Useful for previews and tests. A name that is not in
## [constant STAGES] makes `generate` refuse, after a `push_error` (until 0.2.0 it ran every stage silently).
var stop_after: StringName = &""


## Generates a complete world from params. Returns null, after a `push_error` that names the problem, when
## `params` is null or `params.validate()` reports a problem (for example a zero-sized grid read from a file),
## or when [member stop_after] names no stage.
func generate(params: WorldKitParams) -> WorldKitData:
	if not _check_params(params) or not _check_stop_after():
		return null
	var world := _new_world(params)
	_stage(world, &"heightmap")
	return _run_from(world, 1)


## Generates a world on top of your own terrain: `elevation` holds width * height values in metres relative
## to sea level (row-major, row 0 = north). The heightmap noise is skipped; erosion and every later stage run.
## `uplift` (optional, 0..1 per cell) marks mountain belts for the resource stage.
## Returns null, after a `push_error`, for invalid params, an unknown [member stop_after] or when `elevation`
## has the wrong size.
func generate_from_elevation(params: WorldKitParams, elevation: PackedFloat32Array, uplift := PackedFloat32Array()) -> WorldKitData:
	if not _check_params(params) or not _check_stop_after():
		return null
	if elevation.size() != params.width * params.height:
		push_error("WorldKit: generate_from_elevation needs width * height = %d elevation values, got %d" % [
			params.width * params.height, elevation.size()])
		return null
	var world := _new_world(params)
	var t0: int = Time.get_ticks_usec()
	world.elevation = elevation.duplicate()
	if uplift.size() == world.cell_count():
		world.uplift = uplift.duplicate()
	else:
		world.uplift = PackedFloat32Array()
		world.uplift.resize(world.cell_count())
	WorldKitHeightmap.finish_terrain(world)
	_finish(world, &"heightmap", t0)
	return _run_from(world, 1)


## Elevation in metres from a grayscale Image (0 = min_m, 1 = max_m), resized to the params' grid.
## Returns an empty array, after a `push_error`, for a null or empty image or invalid params.
static func elevation_from_image(image: Image, params: WorldKitParams, min_m: float, max_m: float) -> PackedFloat32Array:
	if image == null or image.is_empty():
		push_error("WorldKit: elevation_from_image needs a non-empty Image")
		return PackedFloat32Array()
	if not _check_params(params):
		return PackedFloat32Array()
	var img: Image = image.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RF)
	img.resize(params.width, params.height, Image.INTERPOLATE_BILINEAR)
	var out := PackedFloat32Array()
	out.resize(params.width * params.height)
	for y in params.height:
		for x in params.width:
			out[y * params.width + x] = lerpf(min_m, max_m, img.get_pixel(x, y).r)
	return out


static func _check_params(params: WorldKitParams) -> bool:
	if params == null:
		push_error("WorldKit: no WorldKitParams given")
		return false
	var errors: PackedStringArray = params.validate()
	if errors.is_empty():
		return true
	push_error("WorldKit: invalid params: " + "; ".join(errors))
	return false


func _check_stop_after() -> bool:
	if stop_after == &"" or STAGES.has(stop_after):
		return true
	var names := PackedStringArray()
	for s in STAGES:
		names.append(String(s))
	push_error("WorldKit: stop_after '%s' is not a stage (use one of %s, or leave it empty)" % [stop_after, ", ".join(names)])
	return false


func _new_world(params: WorldKitParams) -> WorldKitData:
	var world := WorldKitData.new()
	world.setup(params)
	var rng: RandomNumberGenerator = WorldKitSeed.rng_for(world.params.world_seed, WorldKitSeed.SALT_NAMES + 7)
	world.name = WorldKitNames.make(WorldKitNames.tongue_for(world.params.world_seed), rng)
	return world


func _run_from(world: WorldKitData, first: int) -> WorldKitData:
	if stop_after == &"heightmap":
		return _done(world)
	for k in range(first, STAGES.size()):
		_stage(world, STAGES[k])
		if STAGES[k] == stop_after:
			break
	return _done(world)


func _stage(world: WorldKitData, stage: StringName) -> void:
	var t0: int = Time.get_ticks_usec()
	match stage:
		&"heightmap":
			WorldKitHeightmap.run(world)
		&"erosion":
			WorldKitErosion.run(world)
		&"climate":
			WorldKitClimate.run(world)
		&"hydrology":
			WorldKitHydrology.run(world)
		&"biomes":
			WorldKitBiomes.run(world)
		&"resources":
			WorldKitResources.run(world)
		&"settlements":
			WorldKitSettlements.run(world)
		&"roads":
			WorldKitRoads.run(world)
	_finish(world, stage, t0)


func _finish(world: WorldKitData, stage: StringName, t0: int) -> void:
	var msec: float = float(Time.get_ticks_usec() - t0) / 1000.0
	world.stage_msec[stage] = msec
	if hash_stages:
		world.stage_hashes[stage] = world.hash_stage(stage)
	stage_completed.emit(stage, msec)


func _done(world: WorldKitData) -> WorldKitData:
	if hash_stages:
		world.finalize_hash()
	return world
