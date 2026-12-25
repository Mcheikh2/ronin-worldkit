extends Control
## Ronin WorldKit demo: a topographic survey plate of a generated world with a seed and parameter panel.
## Generation runs on a worker Thread; the plate, legend and panel update when it finishes.
##
## Keys: G generate, N new seed, 1-7 views. Under RoninCapture (--ronin-shots=DIR) it plays a scripted tour.

signal generated

const Carto := preload("res://demo/carto.gd")
const PlateTheme := preload("res://demo/plate_theme.gd")
const MapPlate := preload("res://demo/map_plate.gd")
const Legend := preload("res://demo/legend.gd")
const Capture := preload("res://addons/ronin_capture/ronin_capture.gd")

const SIZES: Array[int] = [256, 512, 1024]
const SHAPES: Array[String] = ["Continents", "Island", "Archipelago"]
const VIEWS: Array[String] = ["Relief", "Biomes", "Rainfall", "Temperature", "Sites", "Resources", "Tiles"]

var plate: MapPlate
var legend: Legend
var world: WorldKitData
## Folder the Export PNG button writes to (tests/demo_input_tour.gd points it inside the repository).
var export_dir: String = "user://exports"
## The file the last successful export wrote ("" before the first one).
var last_export_path: String = ""

var _thread: Thread
var _busy: bool = false
var _seed: SpinBox
var _size: OptionButton
var _shape: OptionButton
var _sliders: Dictionary = {}
var _view_buttons: Array[Button] = []
var _checks: Dictionary = {}
var _generate: Button
var _export: Button
var _title: Label
var _subtitle: Label
var _times: GridContainer
var _stats: GridContainer
var _status: Label
var _status_base: String = ""
var _panel: Control
var _stage_log: PackedStringArray = []


func _ready() -> void:
	theme = PlateTheme.build()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	get_window().title = "Ronin WorldKit - survey plate"
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 0)
	add_child(row)
	plate = MapPlate.new()
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plate.size_flags_vertical = Control.SIZE_EXPAND_FILL
	plate.cell_hovered.connect(_on_cell_hovered)
	row.add_child(plate)
	_panel = _build_panel()
	row.add_child(_panel)
	_panel.resized.connect(queue_redraw)
	var cap := get_node_or_null("/root/RoninCapture") as Capture
	if cap != null and cap.enabled:
		_tour.call_deferred(cap)
	_on_generate_pressed.call_deferred()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Carto.PAPER)
	# Hairline between the plate and the panel.
	var x: float = (_panel.position.x if _panel != null else size.x - 690.0) + 8.0
	draw_line(Vector2(x, 24.0), Vector2(x, size.y - 24.0), Carto.RULE, 1.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()
	elif what == NOTIFICATION_PREDELETE and _thread != null and _thread.is_started():
		_thread.wait_to_finish()


# --- panel -------------------------------------------------------------------------------------------

func _build_panel() -> Control:
	var margin := MarginContainer.new()
	margin.custom_minimum_size = Vector2(690, 0)
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 20)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	margin.add_child(col)

	var kicker := Label.new()
	kicker.theme_type_variation = "Heading"
	kicker.text = "PLATE I  ·  PHYSICAL SURVEY OF A GENERATED WORLD"
	col.add_child(kicker)
	_title = Label.new()
	_title.add_theme_font_override("font", Carto.tracked(Carto.FONT_SERIF_BOLD, 5))
	_title.add_theme_font_size_override("font_size", 40)
	_title.add_theme_color_override("font_color", Carto.INK)
	_title.text = "SURVEYING"
	col.add_child(_title)
	_subtitle = Label.new()
	_subtitle.theme_type_variation = "Caption"
	col.add_child(_subtitle)
	col.add_child(HSeparator.new())

	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 30)
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(mid)
	var legend_col := VBoxContainer.new()
	legend_col.custom_minimum_size = Vector2(272, 0)
	legend_col.add_theme_constant_override("separation", 6)
	mid.add_child(legend_col)
	legend = Legend.new()
	legend.plate = plate
	legend.size_flags_vertical = Control.SIZE_EXPAND_FILL
	legend_col.add_child(legend)

	var ctl := VBoxContainer.new()
	ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctl.add_theme_constant_override("separation", 7)
	mid.add_child(ctl)
	ctl.add_child(_heading("SURVEY"))
	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 8)
	seed_row.add_child(_field_label("Seed", 64))
	_seed = SpinBox.new()
	_seed.min_value = 0
	_seed.max_value = 2147483647
	_seed.step = 1
	_seed.value = 7
	_seed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed.select_all_on_focus = true
	seed_row.add_child(_seed)
	var reroll := Button.new()
	reroll.text = "New seed"
	reroll.pressed.connect(_on_new_seed)
	seed_row.add_child(reroll)
	ctl.add_child(seed_row)
	var grid_row := HBoxContainer.new()
	grid_row.add_theme_constant_override("separation", 8)
	grid_row.add_child(_field_label("Grid", 64))
	_size = OptionButton.new()
	for s in SIZES:
		_size.add_item("%d²" % s)
	_size.select(1)
	_size.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_row.add_child(_size)
	_shape = OptionButton.new()
	for s in SHAPES:
		_shape.add_item(s)
	_shape.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_row.add_child(_shape)
	ctl.add_child(grid_row)
	_add_slider(ctl, "land", "Land", 0.15, 0.75, 0.01, 0.42, "%.2f")
	_add_slider(ctl, "mountains", "Mountains", 0.0, 1.6, 0.05, 0.85, "%.2f")
	_add_slider(ctl, "erosion", "Erosion passes", 0, 12, 1, 5, "%d")
	_add_slider(ctl, "rain", "Rainfall", 0.4, 2.0, 0.05, 1.0, "%.2f")
	_add_slider(ctl, "towns", "Settlements", 0, 80, 1, 36, "%d")

	ctl.add_child(_spacer(2))
	ctl.add_child(_heading("VIEW"))
	var views := GridContainer.new()
	views.columns = 4
	views.add_theme_constant_override("h_separation", 0)
	views.add_theme_constant_override("v_separation", 0)
	var group := ButtonGroup.new()
	for k in VIEWS.size():
		var b := Button.new()
		b.text = VIEWS[k]
		b.toggle_mode = true
		b.button_group = group
		b.theme_type_variation = "ViewButton"
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_select_view.bind(k))
		views.add_child(b)
		_view_buttons.append(b)
	_view_buttons[0].button_pressed = true
	ctl.add_child(views)

	ctl.add_child(_spacer(2))
	ctl.add_child(_heading("LAYERS"))
	var layers := GridContainer.new()
	layers.columns = 3
	layers.add_theme_constant_override("h_separation", 14)
	layers.add_theme_constant_override("v_separation", 2)
	for pair: Array in [["contours", "Contours"], ["rivers", "Water"], ["roads", "Roads"], ["settlements", "Settlements"],
			["labels", "Names"], ["grid", "Graticule"]]:
		var cb := CheckBox.new()
		cb.text = pair[1]
		cb.button_pressed = pair[0] != "grid"
		cb.focus_mode = Control.FOCUS_NONE
		cb.toggled.connect(_on_layer_toggled.bind(pair[0]))
		layers.add_child(cb)
		_checks[pair[0]] = cb
	ctl.add_child(layers)

	ctl.add_child(_spacer(4))
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	_generate = Button.new()
	_generate.text = "GENERATE"
	_generate.theme_type_variation = "PrimaryButton"
	_generate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_generate.custom_minimum_size = Vector2(0, 38)
	_generate.pressed.connect(_on_generate_pressed)
	actions.add_child(_generate)
	_export = Button.new()
	_export.text = "Export PNG"
	_export.custom_minimum_size = Vector2(0, 38)
	_export.pressed.connect(_on_export_pressed)
	actions.add_child(_export)
	ctl.add_child(actions)
	var keys := Label.new()
	keys.theme_type_variation = "Caption"
	keys.text = "Keys: G generate  ·  N new seed  ·  1 to 7 views. Same seed and settings, same world."
	keys.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ctl.add_child(keys)

	col.add_child(HSeparator.new())
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 30)
	col.add_child(bottom)
	var tcol := VBoxContainer.new()
	tcol.custom_minimum_size = Vector2(272, 0)
	tcol.add_child(_heading("STAGE TIMES, MS (WORKER THREAD)"))
	_times = GridContainer.new()
	_times.columns = 4
	_times.add_theme_constant_override("h_separation", 12)
	_times.add_theme_constant_override("v_separation", 0)
	tcol.add_child(_times)
	bottom.add_child(tcol)
	var scol := VBoxContainer.new()
	scol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scol.add_child(_heading("SURVEY RECORD"))
	_stats = GridContainer.new()
	_stats.columns = 4
	_stats.add_theme_constant_override("h_separation", 12)
	_stats.add_theme_constant_override("v_separation", 0)
	scol.add_child(_stats)
	bottom.add_child(scol)
	_status = Label.new()
	_status.theme_type_variation = "Caption"
	_status.clip_text = true
	_status.custom_minimum_size = Vector2(0, 20)
	col.add_child(_status)
	return margin


func _heading(text: String) -> Label:
	var l := Label.new()
	l.theme_type_variation = "Heading"
	l.text = text
	return l


func _field_label(text: String, width: float) -> Label:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(width, 0)
	l.add_theme_color_override("font_color", Carto.INK_SOFT)
	return l


func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _add_slider(parent: Control, key: String, text: String, lo: float, hi: float, step: float, value: float, fmt: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_field_label(text, 104))
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	row.add_child(s)
	var v := Label.new()
	v.theme_type_variation = "Mono"
	v.custom_minimum_size = Vector2(42, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.text = fmt % value
	s.value_changed.connect(func(x: float) -> void: v.text = fmt % x)
	row.add_child(v)
	parent.add_child(row)
	_sliders[key] = s


# --- actions -----------------------------------------------------------------------------------------

func _params_from_ui() -> WorldKitParams:
	var p := WorldKitParams.new()
	p.world_seed = int(_seed.value)
	p.width = SIZES[_size.selected]
	p.height = p.width
	p.shape = _shape.selected as WorldKitParams.Shape
	p.land_fraction = (_sliders["land"] as HSlider).value
	p.mountain_strength = (_sliders["mountains"] as HSlider).value
	p.erosion_iterations = int((_sliders["erosion"] as HSlider).value)
	p.rainfall_scale = (_sliders["rain"] as HSlider).value
	p.settlement_count = int((_sliders["towns"] as HSlider).value)
	if p.shape == WorldKitParams.Shape.ARCHIPELAGO:
		p.settlement_spacing_km = 80.0
	return p


func _on_generate_pressed() -> void:
	if _busy:
		return
	_busy = true
	_generate.disabled = true
	_generate.text = "SURVEYING"
	_stage_log.clear()
	var p := _params_from_ui()
	_set_status("Surveying seed %d on a %d x %d grid..." % [p.world_seed, p.width, p.height])
	_thread = Thread.new()
	_thread.start(_worker.bind(p))


func _worker(p: WorldKitParams) -> void:
	var gen := WorldKitGenerator.new()
	gen.stage_completed.connect(func(stage: StringName, ms: float) -> void: _on_stage.call_deferred(stage, ms))
	var t0: int = Time.get_ticks_msec()
	var w: WorldKitData = gen.generate(p)
	_on_generated.call_deferred(w, Time.get_ticks_msec() - t0)


func _on_stage(stage: StringName, ms: float) -> void:
	_stage_log.append(String(stage))
	_set_status("Surveying... %s done (%.0f ms)" % [stage, ms])


func _on_generated(w: WorldKitData, total_ms: int) -> void:
	_thread.wait_to_finish()
	_thread = null
	world = w
	plate.set_world(w)
	_update_record(w, total_ms)
	_busy = false
	_generate.disabled = false
	_generate.text = "GENERATE"
	legend.queue_redraw()
	_set_status("Generated in %.1f s on a worker thread. Hover the map to read a cell." % (float(total_ms) / 1000.0))
	generated.emit()


func _on_new_seed() -> void:
	_seed.value = randi_range(1, 999999)
	_on_generate_pressed()


func _select_view(k: int) -> void:
	# set_pressed_no_signal does not release the other buttons of the group, so set every one.
	for j in _view_buttons.size():
		_view_buttons[j].set_pressed_no_signal(j == k)
	plate.set_view(k as MapPlate.View)
	legend.queue_redraw()


func _on_layer_toggled(on: bool, key: String) -> void:
	match key:
		"contours":
			plate.show_contours = on
		"rivers":
			plate.show_rivers = on
		"roads":
			plate.show_roads = on
		"settlements":
			plate.show_settlements = on
		"labels":
			plate.show_labels = on
		"grid":
			plate.show_grid = on
	plate.refresh_layers()


func _on_export_pressed() -> void:
	if world == null:
		return
	var img: Image = get_viewport().get_texture().get_image()
	var r: Rect2i = Rect2i(plate.get_global_rect()).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var crop: Image = img.get_region(r)
	DirAccess.make_dir_recursive_absolute(export_dir)
	var path: String = export_dir.path_join("%s-seed%d-%d.png" % [world.name.to_lower(), world.params.world_seed, world.width])
	var err: Error = crop.save_png(path)
	if err == OK:
		last_export_path = path
	_set_status(("Saved " + ProjectSettings.globalize_path(path)) if err == OK else "Export failed (error %d)" % err)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_G:
			_on_generate_pressed()
		KEY_N:
			_on_new_seed()
		_:
			var idx: int = k.keycode - KEY_1
			if idx >= 0 and idx < VIEWS.size():
				_select_view(idx)


# --- record ------------------------------------------------------------------------------------------

func _update_record(w: WorldKitData, total_ms: int) -> void:
	_title.text = w.name.to_upper()
	_subtitle.text = "Seed %d  ·  %s  ·  %d x %d cells of %.2f km  ·  latitudes %d°N to %d°N" % [w.params.world_seed,
		SHAPES[w.params.shape], w.width, w.height, w.cell_km, int(w.params.latitude_north_deg), int(w.params.latitude_south_deg)]
	for c in _times.get_children():
		c.queue_free()
	var sum: float = 0.0
	for stage in WorldKitGenerator.STAGES:
		var ms: float = w.stage_msec.get(stage, 0.0)
		sum += ms
		_cell(_times, String(stage), false)
		_cell(_times, "%.0f" % ms, true)
	_cell(_times, "total", false)
	_cell(_times, "%.0f" % sum, true)
	for c in _stats.get_children():
		c.queue_free()
	var s: Dictionary = w.summary()
	var rows: Array = [
		["land", "%.1f %%" % (float(s["land_fraction"]) * 100.0)], ["lakes", str(s["lakes"])],
		["rivers", str(s["rivers"])], ["salt lakes", str(s["closed_lakes"])],
		["roads", str(s["roads"])], ["settlements", str(s["settlements"])],
		["deposits", str(s["deposits"])], ["wall", "%.1f s" % (float(total_ms) / 1000.0)],
		["hash", w.world_hash.left(12)],
	]
	for r: Array in rows:
		_cell(_stats, r[0], false)
		_cell(_stats, r[1], true)


func _cell(grid: GridContainer, text: String, value: bool) -> void:
	var l := Label.new()
	l.text = text
	if value:
		l.theme_type_variation = "Mono"
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.custom_minimum_size = Vector2(44, 0)
	else:
		l.add_theme_color_override("font_color", Carto.INK_SOFT)
		l.add_theme_font_size_override("font_size", 13)
	grid.add_child(l)


func _set_status(text: String) -> void:
	_status_base = text
	_status.text = text


func _on_cell_hovered(i: int) -> void:
	if world == null or i < 0:
		_status.text = _status_base
		return
	var lat: float = world.latitude_of_row(i / world.width)
	var hemi: String = "N" if lat >= 0.0 else "S"
	var b: WorldKitBiome = world.biome_at(i)
	var e: float = world.elevation[i]
	var text: String = "%.1f°%s  ·  %s  ·  %d m" % [absf(lat), hemi, b.display_name, int(round(e))]
	if world.ocean[i] == 0:
		text += "  ·  %.1f °C  ·  %d mm/yr" % [world.temperature[i], int(world.precipitation[i])]
		if world.water[i] == WorldKitData.Water.RIVER:
			text += "  ·  river %.0f m³/s" % world.discharge[i]
	_status.text = text


# --- capture tour ------------------------------------------------------------------------------------

func _tour(cap: Capture) -> void:
	await generated
	await cap.shot("01-relief-seed7-512")
	_select_view(MapPlate.View.BIOMES)
	await cap.shot("02-biomes")
	_select_view(MapPlate.View.RAINFALL)
	await cap.shot("03-rainfall")
	_select_view(MapPlate.View.RESOURCES)
	await cap.shot("04-resources")
	_select_view(MapPlate.View.TILES)
	await cap.shot("05-tilemap-layer")
	_select_view(MapPlate.View.RELIEF)
	_seed.value = 2026
	_shape.select(2)
	_on_generate_pressed()
	await generated
	await cap.shot("06-archipelago-seed2026")
	_seed.value = 7
	_shape.select(0)
	_size.select(2)
	_on_generate_pressed()
	await generated
	await cap.shot("07-relief-seed7-1024")
	_select_view(MapPlate.View.TEMPERATURE)
	await cap.shot("13-temperature-seed7-1024")
	_select_view(MapPlate.View.SITES)
	if not world.settlements.is_empty():
		_hover_cell(world.settlements[0].cell)
	await cap.shot("14-sites-hover-seed7-1024")
	cap.finish()


## Moves the pointer over a cell through the input pipeline (the path a real mouse takes), so the status
## line shows that cell's readout.
func _hover_cell(i: int) -> void:
	var local: Vector2 = plate.map_rect.position + world.cell_center(i) * (plate.map_rect.size / Vector2(world.width, world.height))
	var ev := InputEventMouseMotion.new()
	ev.position = plate.get_global_transform_with_canvas() * local
	ev.global_position = ev.position
	Input.parse_input_event(ev)
