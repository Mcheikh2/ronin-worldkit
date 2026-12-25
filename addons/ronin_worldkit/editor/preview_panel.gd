@tool
extends VBoxContainer
## Inspector preview of a WorldKitParams: generates a small copy of the world (same seed and settings,
## PREVIEW_CELLS cells across) on a worker thread and shows its shaded relief or biomes with a summary.
## The heightmap samples resolution-independent noise, so the preview shares the full world's layout; small
## features (single lakes, settlement names) can differ. Edits in the inspector refresh it after a short pause.

const PREVIEW_CELLS: int = 160
const DEBOUNCE_S: float = 0.6

var params: WorldKitParams

var _image := TextureRect.new()
var _refresh := Button.new()
var _biomes := CheckBox.new()
var _info := Label.new()
var _timer := Timer.new()
var _thread: Thread
var _pending: bool = false
var _world: WorldKitData
var _inspector: Object


func _init() -> void:
	add_theme_constant_override("separation", 4)
	_image.custom_minimum_size = Vector2(0, 180)
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(_image)
	var row := HBoxContainer.new()
	_refresh.text = "Refresh preview"
	_refresh.pressed.connect(refresh)
	row.add_child(_refresh)
	_biomes.text = "Biomes"
	_biomes.toggled.connect(func(_on: bool) -> void: _show())
	row.add_child(_biomes)
	add_child(row)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(120, 0)
	add_child(_info)
	_timer.one_shot = true
	_timer.wait_time = DEBOUNCE_S
	_timer.timeout.connect(refresh)
	add_child(_timer)


func _ready() -> void:
	if params != null and not params.changed.is_connected(_on_params_edited):
		params.changed.connect(_on_params_edited)
	# Inspector edits of plain exported properties do not emit `changed`; listen to the inspector as well.
	# Looked up by name so this script also loads outside the editor (tests, tools).
	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		_inspector = Engine.get_singleton("EditorInterface").call("get_inspector")
		if _inspector != null:
			_inspector.connect("property_edited", _on_property_edited)
	refresh()


func _exit_tree() -> void:
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()
		_thread = null
	if params != null and params.changed.is_connected(_on_params_edited):
		params.changed.disconnect(_on_params_edited)
	if _inspector != null and _inspector.is_connected("property_edited", _on_property_edited):
		_inspector.disconnect("property_edited", _on_property_edited)


## Starts a preview on a worker thread (or queues one if a preview is already running).
func refresh() -> void:
	if params == null:
		_info.text = "No WorldKitParams to preview."
		return
	if _thread != null:
		_pending = true
		return
	var p: WorldKitParams = params.duplicate_for_size(PREVIEW_CELLS)
	var problems: PackedStringArray = p.validate()
	if not problems.is_empty():
		_info.text = "Cannot preview: " + "; ".join(problems)
		return
	_info.text = "Generating a %d x %d preview..." % [p.width, p.height]
	_refresh.disabled = true
	_thread = Thread.new()
	_thread.start(_work.bind(p))
	set_process(true)


## Blocks until the running preview is finished and shown (for tests and tools; the editor never waits).
func wait_for_preview() -> void:
	if _thread == null:
		return
	var result: Dictionary = _thread.wait_to_finish()
	_thread = null
	_apply(result)


## The preview world, or null before the first preview finished.
func preview_world() -> WorldKitData:
	return _world


## The text under the image (the summary once a preview finished).
func summary_text() -> String:
	return _info.text


## The texture on show, or null before the first preview finished.
func preview_texture() -> Texture2D:
	return _image.texture


func _work(p: WorldKitParams) -> Dictionary:
	var t0: int = Time.get_ticks_msec()
	var w: WorldKitData = WorldKitGenerator.new().generate(p)
	return {"world": w, "ms": Time.get_ticks_msec() - t0}


# The main thread polls for the worker (no deferred call from the worker, so a panel freed while a preview
# runs leaves nothing behind: _exit_tree joins the thread).
func _process(_delta: float) -> void:
	if _thread == null:
		set_process(false)
		return
	if _thread.is_alive():
		return
	var result: Dictionary = _thread.wait_to_finish()
	_thread = null
	set_process(false)
	_apply(result)


func _apply(result: Dictionary) -> void:
	_refresh.disabled = false
	var w: WorldKitData = result["world"]
	if w == null:
		_info.text = "The preview could not be generated (see the Output panel)."
	else:
		_world = w
		var s: Dictionary = _world.summary()
		_info.text = "%s  ·  %d x %d preview in %d ms  ·  land %d %%  ·  %d rivers, %d lakes, %d settlements, %d roads" % [
			_world.name, _world.width, _world.height, int(result["ms"]), int(round(float(s["land_fraction"]) * 100.0)),
			int(s["rivers"]), int(s["lakes"]), int(s["settlements"]), int(s["roads"])]
		_show()
	if _pending:
		_pending = false
		refresh()


func _show() -> void:
	if _world == null:
		return
	_image.texture = ImageTexture.create_from_image(WorldKitBaker.relief_image(_world, _biomes.button_pressed))


func _on_params_edited() -> void:
	if is_inside_tree():
		_timer.start()


func _on_property_edited(_property: String) -> void:
	if _inspector != null and _inspector.call("get_edited_object") == params:
		_on_params_edited()
