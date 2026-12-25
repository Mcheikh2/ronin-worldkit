extends SceneTree
## Quick pipeline smoke run: prints the summary and per-stage timings.

func _initialize() -> void:
	var size: int = 256
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--size="):
			size = int(arg.substr(7))
	var p := WorldKitParams.new()
	p.world_seed = 7
	p.width = size
	p.height = size
	var gen := WorldKitGenerator.new()
	var t0 := Time.get_ticks_msec()
	var world: WorldKitData = gen.generate(p)
	print("total ms: ", Time.get_ticks_msec() - t0)
	for k: Variant in world.stage_msec.keys():
		print("  %-12s %8.1f ms" % [k, world.stage_msec[k]])
	print(world.summary())
	print(WorldKitBiomes.land_shares(world))
	quit(0)
