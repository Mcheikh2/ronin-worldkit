extends SceneTree
## Crops a PNG (used for the editor screenshot in docs/screenshots):
##
##   godot --headless --path . -s res://tools/crop_png.gd -- --in=IN.png --out=OUT.png --rect=x,y,w,h


func _initialize() -> void:
	var src: String = ""
	var dst: String = ""
	var rect := Rect2i()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--in="):
			src = arg.substr(5)
		elif arg.begins_with("--out="):
			dst = arg.substr(6)
		elif arg.begins_with("--rect="):
			var v: PackedStringArray = arg.substr(7).split(",")
			if v.size() == 4:
				rect = Rect2i(int(v[0]), int(v[1]), int(v[2]), int(v[3]))
	var img := Image.load_from_file(src)
	if img == null or img.is_empty() or rect.size.x <= 0 or dst == "":
		push_error("usage: --in=IN.png --out=OUT.png --rect=x,y,w,h")
		quit(1)
		return
	rect = rect.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var err: Error = img.get_region(rect).save_png(dst)
	print("%s -> %s %s (%s)" % [src, dst, str(rect), error_string(err)])
	quit(0 if err == OK else 1)
