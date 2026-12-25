extends Node2D
## Example: a generated world as TileMapLayers, the way a tile-based game would use it.
##
##   godot --path . res://examples/tilemap_world.tscn
##
## Ground: one flat-colour tile per biome (WorldKitTilePainter.make_swatch_tileset). Overlay: rivers and
## roads through paint_custom with a picker, so any tileset of your own can be mapped the same way.
## Settlements become Label nodes. Arrow keys pan, mouse wheel zooms.

const PRESET: String = "res://examples/presets/island_realm.tres"
const CELLS: int = 192
const TILE: int = 8

var world: WorldKitData
var _camera := Camera2D.new()


func _ready() -> void:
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
		var label := Label.new()
		label.text = s.name
		label.add_theme_font_size_override("font_size", 14 if s.rank == WorldKitData.Rank.CITY else 10)
		label.add_theme_color_override("font_color", Color("2a2620"))
		label.add_theme_color_override("font_outline_color", Color("f2ece0"))
		label.add_theme_constant_override("outline_size", 4)
		label.position = s.position * TILE + Vector2(5, -8)
		add_child(label)
		var dot := ColorRect.new()
		dot.color = Color("2a2620")
		dot.size = Vector2(4, 4) if s.rank == WorldKitData.Rank.VILLAGE else Vector2(6, 6)
		dot.position = s.position * TILE - dot.size * 0.5
		add_child(dot)

	add_child(_camera)
	_camera.position = Vector2(world.width, world.height) * TILE * 0.5
	var fit: float = minf(get_viewport_rect().size.x / float(world.width * TILE), get_viewport_rect().size.y / float(world.height * TILE))
	_camera.zoom = Vector2.ONE * fit * 0.95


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


func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed:
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_camera.zoom *= 1.15
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_camera.zoom /= 1.15


func _process(delta: float) -> void:
	var pan := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	_camera.position += pan * 600.0 * delta / _camera.zoom.x
