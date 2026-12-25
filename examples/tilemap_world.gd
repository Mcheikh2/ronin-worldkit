extends Node2D
## Example: a generated world as TileMapLayers, the way a tile-based game would use it.
##
##   godot --path . res://examples/tilemap_world.tscn
##
## Ground: one flat-colour tile per biome (WorldKitTilePainter.make_swatch_tileset). Overlay: rivers and
## roads through paint_custom with a picker, so any tileset of your own can be mapped the same way.
## Settlements become pins (a dot and a Label) that keep their screen size at every zoom.
## Arrow keys pan, mouse wheel zooms.

const PRESET: String = "res://examples/presets/island_realm.tres"
const CELLS: int = 192
const TILE: int = 8
const INK := Color("2a2620")
const PAPER := Color("f2ece0")

var world: WorldKitData
var _camera := Camera2D.new()
var _pins: Array[Node2D] = []
var _fit_zoom: float = 1.0


func _ready() -> void:
	RenderingServer.set_default_clear_color(PAPER)
	var params: WorldKitParams = (load(PRESET) as WorldKitParams).duplicate_for_size(CELLS)
	world = WorldKitGenerator.new().generate(params)
	get_window().title = "WorldKit TileMapLayer example - %s (seed %d)" % [world.name, params.world_seed]

	var ground := TileMapLayer.new()
	ground.tile_set = WorldKitTilePainter.make_swatch_tileset(world.biome_table, TILE)
	add_child(ground)
	WorldKitTilePainter.paint_biomes(world, ground)

	var overlay := TileMapLayer.new()
	overlay.tile_set = _overlay_tileset()
	add_child(overlay)
	WorldKitTilePainter.paint_custom(world, overlay, _pick_overlay)

	for s in world.settlements:
		var pin := Node2D.new()
		pin.position = s.position * TILE
		var dot := ColorRect.new()
		dot.color = INK
		dot.size = Vector2(4, 4) if s.rank == WorldKitData.Rank.VILLAGE else Vector2(7, 7)
		dot.position = -dot.size * 0.5
		pin.add_child(dot)
		var label := Label.new()
		label.text = s.name
		label.add_theme_font_size_override("font_size", 15 if s.rank == WorldKitData.Rank.CITY else 12)
		label.add_theme_color_override("font_color", INK)
		label.add_theme_color_override("font_outline_color", PAPER)
		label.add_theme_constant_override("outline_size", 4)
		label.position = Vector2(6, -11)
		pin.add_child(label)
		add_child(pin)
		_pins.append(pin)

	add_child(_camera)
	_camera.position = Vector2(world.width, world.height) * TILE * 0.5
	var view: Vector2 = get_viewport_rect().size
	_fit_zoom = 0.92 * minf(view.x / float(world.width * TILE), view.y / float(world.height * TILE))
	_set_zoom(_fit_zoom)

	var hud := CanvasLayer.new()
	var caption := Label.new()
	caption.text = "%s, seed %d\n%d x %d cells as %d px tiles\nGround: one tile per biome\nOverlay: rivers (blue), roads (red)\n\nArrow keys pan, wheel zooms" % [
		world.name, params.world_seed, world.width, world.height, TILE]
	caption.position = Vector2(24, 24)
	caption.add_theme_font_size_override("font_size", 14)
	caption.add_theme_color_override("font_color", INK)
	hud.add_child(caption)
	add_child(hud)


## Rivers (source 0, tile 0) and roads (tile 1); everything else stays empty (source -1).
func _pick_overlay(w: WorldKitData, i: int) -> Vector3i:
	if w.road_mask[i] != 0:
		return Vector3i(0, 1, 0)
	if w.water[i] == WorldKitData.Water.RIVER:
		return Vector3i(0, 0, 0)
	return Vector3i(-1, 0, 0)


func _overlay_tileset() -> TileSet:
	var img := Image.create_empty(TILE * 2, TILE, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(2, 2, TILE - 4, TILE - 4), Color("33648f"))
	img.fill_rect(Rect2i(TILE + 2, 2, TILE - 4, TILE - 4), Color("8f3a25"))
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(img)
	source.texture_region_size = Vector2i(TILE, TILE)
	source.create_tile(Vector2i(0, 0))
	source.create_tile(Vector2i(1, 0))
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TILE, TILE)
	ts.add_source(source, 0)
	return ts


## Zooms the camera and counter-scales the pins so names stay readable at any zoom.
func _set_zoom(z: float) -> void:
	z = clampf(z, _fit_zoom * 0.5, 8.0)
	_camera.zoom = Vector2(z, z)
	for pin in _pins:
		pin.scale = Vector2.ONE / z


func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed:
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_zoom(_camera.zoom.x * 1.15)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_zoom(_camera.zoom.x / 1.15)


func _process(delta: float) -> void:
	var pan := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	_camera.position += pan * 600.0 * delta / _camera.zoom.x
