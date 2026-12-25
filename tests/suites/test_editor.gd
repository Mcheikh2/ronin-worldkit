extends "res://tests/framework/test_suite.gd"
## Editor integration that runs without the editor: the inspector preview panel (threaded generation of a
## small copy of the world). EditorPlugin and EditorInspectorPlugin can only be instantiated by the editor,
## so plugin.gd and params_inspector.gd are not covered here.

const PreviewPanel := preload("res://addons/ronin_worldkit/editor/preview_panel.gd")


func test_preview_panel_generates_a_small_copy_on_a_thread() -> void:
	var p := WorldKitParams.new()
	p.world_seed = 5
	p.width = 400
	p.height = 300
	p.settlement_count = 12
	var panel: VBoxContainer = PreviewPanel.new()
	panel.params = p
	# In the inspector _ready starts the preview; here it is started by hand (the runner has no frame loop).
	panel.refresh()
	panel.wait_for_preview()
	var w: WorldKitData = panel.preview_world()
	if not check(w != null, "the preview produced a world"):
		panel.free()
		return
	check_eq(Vector2i(w.width, w.height), Vector2i(160, 120), "preview is PREVIEW_CELLS wide with the params' aspect")
	check_eq(p.width, 400, "the edited params are not changed by the preview")
	var tex: Texture2D = panel.preview_texture()
	check(tex != null and tex.get_size() == Vector2(160, 120), "the relief texture is on show")
	var text: String = panel.summary_text()
	check(text.begins_with(w.name) and text.contains("160 x 120 preview"), "summary names the world and its size: " + text)
	var direct: WorldKitData = WorldKitGenerator.new().generate(p.duplicate_for_size(160))
	check_eq(w.world_hash, direct.world_hash, "the threaded preview equals a direct run of the same small params")
	# The Biomes check box: setting button_pressed emits `toggled`, as a click does.
	var toggle: CheckBox = panel.get("_biomes") as CheckBox
	if check(toggle != null, "the panel has a Biomes toggle"):
		toggle.button_pressed = true
		var shown: Image = (panel.preview_texture() as ImageTexture).get_image()
		check(shown.get_data() == WorldKitBaker.relief_image(w, true).get_data(), "the Biomes toggle shows the biome-coloured relief")
	panel.free()


func test_preview_panel_without_params_says_so() -> void:
	var panel: VBoxContainer = PreviewPanel.new()
	panel.refresh()
	panel.wait_for_preview()
	check(panel.preview_world() == null, "no world without params")
	check(panel.summary_text().contains("No WorldKitParams"), "the panel explains why it is empty")
	panel.free()

