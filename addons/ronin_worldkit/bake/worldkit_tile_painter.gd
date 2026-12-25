@tool
class_name WorldKitTilePainter
extends RefCounted
## Paints a WorldKitData into a TileMapLayer.
##
## `paint_biomes` uses each biome's `tile_atlas_coords`; `paint_custom` takes a picker for any other mapping.
## Both accept a region in world cells (paint only what the camera shows on big worlds) and a `step` to
## sample every n-th cell (one tile per n x n cells).


## Paints biome tiles. Returns the number of cells set.
static func paint_biomes(world: WorldKitData, layer: TileMapLayer, source_id: int = 0, region: Rect2i = Rect2i(), step: int = 1) -> int:
	var table: WorldKitBiomeTable = world.biome_table
	var coords: Array[Vector2i] = []
	for b in table.biomes:
		coords.append(b.tile_atlas_coords)
	var r: Rect2i = _clip(world, region)
	var s: int = maxi(step, 1)
	var count: int = 0
	for y in range(r.position.y, r.end.y, s):
		for x in range(r.position.x, r.end.x, s):
			var b: int = world.biome[y * world.width + x]
			layer.set_cell(Vector2i((x - r.position.x) / s, (y - r.position.y) / s), source_id, coords[b])
			count += 1
	return count


## Paints with a picker: `picker.call(world, cell_index) -> Vector3i(source_id, atlas_x, atlas_y)`;
## a negative source_id leaves the tile empty. Returns the number of cells set.
static func paint_custom(world: WorldKitData, layer: TileMapLayer, picker: Callable, region: Rect2i = Rect2i(), step: int = 1) -> int:
	var r: Rect2i = _clip(world, region)
	var s: int = maxi(step, 1)
	var count: int = 0
	for y in range(r.position.y, r.end.y, s):
		for x in range(r.position.x, r.end.x, s):
			var pick: Vector3i = picker.call(world, y * world.width + x)
			if pick.x < 0:
				continue
			layer.set_cell(Vector2i((x - r.position.x) / s, (y - r.position.y) / s), pick.x, Vector2i(pick.y, pick.z))
			count += 1
	return count


## A TileSet with one flat-colour tile per biome (atlas row 0, in table order), so a world can be painted
## without any art. Sets each biome's tile_atlas_coords to match.
static func make_swatch_tileset(table: WorldKitBiomeTable, tile_size: int = 8) -> TileSet:
	var count: int = table.biomes.size()
	var img := Image.create_empty(tile_size * count, tile_size, false, Image.FORMAT_RGBA8)
	for k in count:
		var c: Color = table.biomes[k].color
		img.fill_rect(Rect2i(k * tile_size, 0, tile_size, tile_size), c)
		# A darker hairline on the right and bottom edges keeps the cell grid readable when zoomed in.
		img.fill_rect(Rect2i(k * tile_size + tile_size - 1, 0, 1, tile_size), c.darkened(0.12))
		img.fill_rect(Rect2i(k * tile_size, tile_size - 1, tile_size, 1), c.darkened(0.12))
		table.biomes[k].tile_atlas_coords = Vector2i(k, 0)
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(img)
	source.texture_region_size = Vector2i(tile_size, tile_size)
	for k in count:
		source.create_tile(Vector2i(k, 0))
	var ts := TileSet.new()
	ts.tile_size = Vector2i(tile_size, tile_size)
	ts.add_source(source, 0)
	return ts


static func _clip(world: WorldKitData, region: Rect2i) -> Rect2i:
	var full := Rect2i(0, 0, world.width, world.height)
	if region.size.x <= 0 or region.size.y <= 0:
		return full
	return region.intersection(full)
