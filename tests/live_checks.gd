extends Node
## Checks that need real frames, run by tests/run_tests.gd after the suites (the suites run without a
## frame loop): the inspector preview's refresh after an edit, which waits on a Timer and polls its worker
## thread from _process.
##
## The editor's EditorInspector cannot be made outside the editor, so a stand-in object with the same
## `property_edited` signal and `get_edited_object()` method plays its part; the panel connects to the real
## one the same way (preview_panel.gd, _ready).
## Added in wave 3: the 0.1.0 tests never let a frame pass, so the refresh after an edit was never run.

const PreviewPanel := preload("res://addons/ronin_worldkit/editor/preview_panel.gd")

## True once every check has finished.
var done: bool = false
## One entry per check: [name, PackedStringArray of failures].
var results: Array = []


## The part of EditorInspector the preview panel uses.
class InspectorStandIn:
	extends RefCounted
	signal property_edited(property: String)
	var edited: Object

	func get_edited_object() -> Object:
		return edited


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	await _preview_refreshes_after_an_edit()
	done = true


func _preview_refreshes_after_an_edit() -> void:
	var fails := PackedStringArray()
	var p := WorldKitParams.new()
	p.world_seed = 5
	p.width = 400
	p.height = 300
	p.settlement_count = 12
	var panel: PreviewPanel = PreviewPanel.new()
	panel.params = p
	add_child(panel)  # _ready starts the first preview, as in the inspector
	var first: WorldKitData = await _next_world(panel, null, 30.0)
	if first == null:
		fails.append("the first preview did not finish within 30 s")
		_end(panel, null, "live.preview_refreshes_after_an_edit", fails)
		return
	var inspector := InspectorStandIn.new()
	inspector.edited = p
	panel.set("_inspector", inspector)
	inspector.property_edited.connect(Callable(panel, "_on_property_edited"))

	# Three edits 0.2 s apart, as when a slider is dragged: one refresh, 0.6 s after the last edit.
	for seed_value: int in [6, 7, 8]:
		p.world_seed = seed_value
		inspector.property_edited.emit("world_seed")
		await get_tree().create_timer(0.2).timeout
	if panel.preview_world() != first:
		fails.append("the preview refreshed before the %.1f s pause after the last edit" % PreviewPanel.DEBOUNCE_S)
	var second: WorldKitData = await _next_world(panel, first, 30.0)
	if second == null:
		fails.append("no refresh within 30 s of the edits")
	else:
		var direct: WorldKitData = WorldKitGenerator.new().generate(p.duplicate_for_size(PreviewPanel.PREVIEW_CELLS))
		if second.world_hash != direct.world_hash:
			fails.append("the refreshed preview is not the edited params' world (seed %d)" % second.params.world_seed)
		if not panel.summary_text().begins_with(second.name):
			fails.append("the summary does not name the new world: " + panel.summary_text())
		# No second refresh follows from the burst of edits.
		await get_tree().create_timer(PreviewPanel.DEBOUNCE_S + 0.5).timeout
		if panel.preview_world() != second:
			fails.append("the three edits caused more than one refresh")
		# An edit of another object in the inspector leaves the preview alone.
		inspector.edited = WorldKitParams.new()
		inspector.property_edited.emit("world_seed")
		await get_tree().create_timer(PreviewPanel.DEBOUNCE_S + 0.5).timeout
		if panel.preview_world() != second:
			fails.append("an edit of another object refreshed the preview")
	_end(panel, inspector, "live.preview_refreshes_after_an_edit", fails)


## Waits until the panel shows a world other than `old`, or `timeout_s` seconds passed (then null).
func _next_world(panel: PreviewPanel, old: WorldKitData, timeout_s: float) -> WorldKitData:
	var t0: int = Time.get_ticks_msec()
	while panel.preview_world() == old:
		if Time.get_ticks_msec() - t0 > int(timeout_s * 1000.0):
			return null
		await get_tree().process_frame
	return panel.preview_world()


func _end(panel: PreviewPanel, inspector: InspectorStandIn, check_name: String, fails: PackedStringArray) -> void:
	if inspector != null and inspector.property_edited.is_connected(Callable(panel, "_on_property_edited")):
		inspector.property_edited.disconnect(Callable(panel, "_on_property_edited"))
	panel.set("_inspector", null)
	remove_child(panel)  # _exit_tree joins a preview thread that may still run
	panel.free()
	results.append([check_name, fails])
