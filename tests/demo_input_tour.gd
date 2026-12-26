extends Node
## Drives the demo survey plate with real input events, the path a player's keyboard and mouse take
## (`Input.parse_input_event`): the view keys, the five parameter sliders dragged with the mouse, the G and N
## keys, clicks on a view button, a layer check box, Export PNG and GENERATE. Each step checks what it changed
## and prints PASS or FAIL; the process exits with the number of failures. It needs a renderer, so run it
## windowed (add `-- --ronin-shots=ABS_DIR` to also save three screenshots through RoninCapture):
##
##   godot --path . --resolution 1600x900 res://tests/demo_input_tour.tscn [-- --ronin-shots=ABS_DIR] [--export-dir=ABS_DIR]
##
## Export PNG writes to --export-dir (default res://output/tour, ignored by git and by the importer), never to
## user://, so a run leaves nothing outside the project folder.
## Added by the independent review of 2026-12-25, which found these inputs untested. Wave 3 added step 8: the
## mouse over a land cell, a river cell and the sea, and off the map, checked against the status line's text.

const SurveyPlateScene := preload("res://demo/survey_plate.tscn")
const SurveyPlate := preload("res://demo/survey_plate.gd")
const MapPlate := preload("res://demo/map_plate.gd")
const Capture := preload("res://addons/ronin_capture/ronin_capture.gd")

var _demo: SurveyPlate
var _cap: Capture
var _passed: int = 0
var _failed: int = 0
var _worlds: int = 0


func _ready() -> void:
	_cap = get_node("/root/RoninCapture") as Capture
	# The demo plays the documentation tour when RoninCapture is on: keep it off while the demo starts.
	var shots_on: bool = _cap.enabled
	_cap.enabled = false
	_demo = SurveyPlateScene.instantiate() as SurveyPlate
	add_child(_demo)
	_cap.enabled = shots_on
	var export_dir: String = ProjectSettings.globalize_path("res://output/tour")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--export-dir="):
			export_dir = arg.substr(13).strip_edges().trim_prefix("\"").trim_suffix("\"")
	DirAccess.make_dir_recursive_absolute(export_dir)
	if not FileAccess.file_exists(export_dir.path_join(".gdignore")):
		FileAccess.open(export_dir.path_join(".gdignore"), FileAccess.WRITE)  # keep the PNGs out of the import scan
	_demo.export_dir = export_dir
	_demo.generated.connect(func() -> void: _worlds += 1)
	_run.call_deferred()


func _run() -> void:
	await _until_world(0)
	var plate: MapPlate = _demo.plate
	print("[tour] first world: seed %d, %s" % [_demo.world.params.world_seed, _demo.world.world_hash.left(12)])

	# 1. View keys 1 to 7.
	for k in 7:
		await _key(KEY_1 + k)
		_check(int(plate.view) == k, "key %d selects view %d" % [k + 1, k])
	await _key(KEY_3)
	var buttons: Array[Button] = _demo._view_buttons
	_check(buttons[2].button_pressed and not buttons[0].button_pressed, "key 3 also presses the Rainfall view button")
	await _key(KEY_1)

	# 2. The five sliders, dragged with the mouse.
	var targets: Dictionary = {"land": 0.55, "mountains": 1.2, "erosion": 8.0, "rain": 0.7, "towns": 20.0}
	for key: String in targets:
		var s: HSlider = _demo._sliders[key]
		var target: float = targets[key]
		var before: float = s.value
		await _drag_slider(s, target)
		_check(absf(s.value - target) <= s.step * 1.01 and s.value != before,
			"dragging the %s slider moves it from %s to %s (target %s)" % [key, str(before), str(s.value), str(target)])

	# 3. G generates with the slider values.
	var n: int = _worlds
	await _key(KEY_G)
	await _until_world(n)
	var w: WorldKitData = _demo.world
	_check(is_equal_approx(w.params.land_fraction, _slider("land")), "G: the new world uses the Land slider")
	_check(is_equal_approx(w.params.mountain_strength, _slider("mountains")), "G: the new world uses the Mountains slider")
	_check(w.params.erosion_iterations == int(_slider("erosion")), "G: the new world uses the Erosion passes slider")
	_check(is_equal_approx(w.params.rainfall_scale, _slider("rain")), "G: the new world uses the Rainfall slider")
	_check(w.params.settlement_count == int(_slider("towns")) and w.settlements.size() == w.params.settlement_count,
		"G: the new world has as many settlements as the slider asks (%d)" % w.settlements.size())
	var land: float = w.summary()["land_fraction"]
	_check(absf(land - w.params.land_fraction) < 0.01, "G: land covers %.3f of the map, the slider asked %.2f" % [land, w.params.land_fraction])
	await _cap.shot("review-input-sliders-relief")

	# 4. Mouse clicks: a view button, then a layer check box.
	await _click(buttons[4])
	_check(plate.view == MapPlate.View.SITES, "clicking the Sites button shows the Sites view")
	var roads: CheckBox = _demo._checks["roads"]
	await _click(roads)
	_check(not plate.show_roads and not roads.button_pressed, "clicking the Roads check box hides the roads")
	await _cap.shot("review-input-sites-no-roads")
	await _click(roads)
	_check(plate.show_roads, "clicking it again shows them")

	# 5. Export PNG, clicked.
	await _click(_demo._export)
	var path: String = _demo.last_export_path
	var img: Image = null
	if path != "":
		img = Image.load_from_file(path)
	var plate_size := Vector2i(plate.get_global_rect().size)
	_check(img != null and img.get_size() == plate_size, "Export PNG writes the plate (%s) to %s" % [str(plate_size), path])

	# 6. N rolls a new seed and generates (the demo draws it from the global RNG; seeded here to repeat).
	seed(20261225)
	var old_seed: int = _demo.world.params.world_seed
	n = _worlds
	await _key(KEY_N)
	await _until_world(n)
	var new_seed: int = _demo.world.params.world_seed
	_check(new_seed != old_seed and new_seed == int(_demo._seed.value),
		"N: new seed %d (was %d) shown in the seed box and generated" % [new_seed, old_seed])
	await _key(KEY_2)
	await _cap.shot("review-input-new-seed-biomes")

	# 7. GENERATE, clicked, repeats the same world for the same seed and settings.
	var hash_before: String = _demo.world.world_hash
	n = _worlds
	await _click(_demo._generate)
	await _until_world(n)
	_check(_demo.world.world_hash == hash_before, "clicking GENERATE again gives the same world (%s)" % hash_before.left(12))

	# 8. The mouse over the map writes the cell's readout in the status line; off the map it goes back.
	var w8: WorldKitData = _demo.world
	var hovered: Array[int] = []
	plate.cell_hovered.connect(func(i: int) -> void: hovered.append(i))
	var picks: Dictionary = {"land": -1, "river": -1, "sea": -1}
	for i in w8.cell_count():
		var x: int = i % w8.width
		var y: int = i / w8.width
		if x < 3 or y < 3 or x >= w8.width - 3 or y >= w8.height - 3:
			continue
		var kind: String = "sea" if w8.ocean[i] == 1 else ("river" if w8.water[i] == WorldKitData.Water.RIVER else ("land" if w8.water[i] == WorldKitData.Water.LAND else ""))
		if kind != "" and int(picks[kind]) < 0:
			picks[kind] = i
	for kind: String in ["land", "river", "sea"]:
		var cell: int = picks[kind]
		if cell < 0:
			_check(false, "hover: the world has a %s cell away from the edge" % kind)
			continue
		_demo._hover_cell(cell)
		await get_tree().process_frame
		await get_tree().process_frame
		var shown: String = _demo._status.text
		_check(not hovered.is_empty() and hovered.back() == cell and shown == _readout(w8, cell),
			"hover over a %s cell (%d): the status line reads \"%s\"" % [kind, cell, shown])
	var off: Vector2 = plate.get_global_transform_with_canvas() * (plate.map_rect.position - Vector2(4, 4))
	await _motion(off, 0)
	await get_tree().process_frame
	_check(not hovered.is_empty() and hovered.back() == -1 and _demo._status.text == _demo._status_base,
		"moving off the map puts back the status line (\"%s\")" % _demo._status.text)

	print("[tour] %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(_failed)


## The status line the demo should show for `i`, written out from the world's own layers (the format of
## SurveyPlate._on_cell_hovered).
func _readout(w: WorldKitData, i: int) -> String:
	var lat: float = w.latitude_of_row(i / w.width)
	var text: String = "%.1f°%s  ·  %s  ·  %d m" % [absf(lat), "N" if lat >= 0.0 else "S", w.biome_at(i).display_name, int(round(w.elevation[i]))]
	if w.ocean[i] == 0:
		text += "  ·  %.1f °C  ·  %d mm/yr" % [w.temperature[i], int(w.precipitation[i])]
		if w.water[i] == WorldKitData.Water.RIVER:
			text += "  ·  river %.0f m³/s" % w.discharge[i]
	return text


func _slider(key: String) -> float:
	return (_demo._sliders[key] as HSlider).value


## Waits until the demo has generated more than `n` worlds (the demo generates on a worker thread).
func _until_world(n: int) -> void:
	while _worlds <= n:
		await get_tree().process_frame


func _check(ok: bool, what: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
	print("[%s] %s" % ["PASS" if ok else "FAIL", what])


func _key(keycode: int) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = keycode as Key
		ev.physical_keycode = keycode as Key
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await get_tree().process_frame
	await get_tree().process_frame


func _motion(pos: Vector2, mask: int) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	ev.button_mask = mask as MouseButtonMask
	Input.parse_input_event(ev)
	await get_tree().process_frame


func _button(pos: Vector2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = pos
	ev.global_position = pos
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0 as MouseButtonMask
	Input.parse_input_event(ev)
	await get_tree().process_frame


func _click(control: Control) -> void:
	var pos: Vector2 = control.get_global_rect().get_center()
	await _motion(pos, 0)
	await _button(pos, true)
	await _button(pos, false)
	await get_tree().process_frame


## Presses on the grabber, drags to the position of `value` and releases. Slider maps x to a ratio of its
## width minus the grabber's width (the theme's grabber and highlighted grabber have the same size).
func _drag_slider(s: HSlider, value: float) -> void:
	var r: Rect2 = s.get_global_rect()
	var grab: float = float(s.get_theme_icon("grabber").get_width())
	var span: float = s.max_value - s.min_value
	var y: float = r.get_center().y
	var x0: float = r.position.x + grab * 0.5 + (s.value - s.min_value) / span * (r.size.x - grab)
	var x1: float = r.position.x + grab * 0.5 + (value - s.min_value) / span * (r.size.x - grab)
	await _motion(Vector2(x0, y), 0)
	await _button(Vector2(x0, y), true)
	await _motion(Vector2((x0 + x1) * 0.5, y), MOUSE_BUTTON_MASK_LEFT)
	await _motion(Vector2(x1, y), MOUSE_BUTTON_MASK_LEFT)
	await _button(Vector2(x1, y), false)
