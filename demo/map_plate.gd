extends Control
## The survey plate: the shaded map (plate.gdshader), vector rivers, roads, deposits and settlements with
## names placed without overlaps, a TileMapLayer view, and the frame with a graduated border and ticks.

signal cell_hovered(cell: int)

const Carto := preload("res://demo/carto.gd")
const PLATE_SHADER: Shader = preload("res://demo/plate.gdshader")

enum View { RELIEF, BIOMES, RAINFALL, TEMPERATURE, SITES, RESOURCES, TILES }

const DEPOSIT_COLORS: Dictionary = {
	&"ore": Color("7e4a33"), &"gold": Color("b08a2c"), &"stone": Color("6f685e"), &"salt": Color("f7f3ea"), &"fish": Color("33648f"),
}
## Names are kept for features that read at plate scale: lakes of at least this many square pixels, rivers
## of at least this Strahler order, and no more than these counts.
const MIN_LAKE_LABEL_PX2: float = 260.0
const MAX_LAKE_LABELS: int = 8
const MIN_RIVER_LABEL_ORDER: int = 3
const MAX_RIVER_LABELS: int = 12
## Range of the rainfall view (log scale); the driest rain-shadow cells fall near the low end.
const RAIN_LO_MM: float = 10.0
const RAIN_HI_MM: float = 4000.0

var world: WorldKitData
var view: View = View.RELIEF
var show_contours: bool = true
var show_rivers: bool = true
var show_roads: bool = true
var show_settlements: bool = true
var show_labels: bool = true
var show_grid: bool = false
## The map area inside the frame, in this control's coordinates.
var map_rect := Rect2()

var _map := TextureRect.new()
var _material := ShaderMaterial.new()
var _overlay := Control.new()
var _tiles: TileMapLayer
var _tint_cache: Dictionary = {}
var _score_max: float = -1.0
var _rivers: Array = []
var _roads: Array = []
var _labels: Array = []
var _labels_for := Vector2.ZERO
var _city_font: FontVariation = Carto.tracked(Carto.FONT_SERIF_BOLD, 2)
var _tick_font: FontVariation = Carto.tracked(Carto.FONT_SANS, 1)


func _ready() -> void:
	clip_contents = false
	mouse_filter = Control.MOUSE_FILTER_PASS
	_material.shader = PLATE_SHADER
	_map.material = _material
	_map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map.stretch_mode = TextureRect.STRETCH_SCALE
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_map)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	resized.connect(_layout)


## Shows a new world: uploads its layers to the shader and prepares the vector overlays.
func set_world(w: WorldKitData) -> void:
	world = w
	_tint_cache.clear()
	_score_max = -1.0
	_labels.clear()
	_labels_for = Vector2.ZERO
	var n: int = w.cell_count()
	var elev := Image.create_from_data(w.width, w.height, false, Image.FORMAT_RF, w.elevation.to_byte_array())
	elev.convert(Image.FORMAT_RH)
	var coast := Image.create_from_data(w.width, w.height, false, Image.FORMAT_RF, w.coast_distance.to_byte_array())
	coast.convert(Image.FORMAT_RH)
	var masks := PackedByteArray()
	masks.resize(n * 2)
	for i in n:
		if w.water[i] == WorldKitData.Water.LAKE:
			masks[i * 2] = 255
		if w.lake_id[i] < 0:
			masks[i * 2 + 1] = 255
	var mask := Image.create_from_data(w.width, w.height, false, Image.FORMAT_RG8, masks)
	_material.set_shader_parameter("elev_tex", ImageTexture.create_from_image(elev))
	_material.set_shader_parameter("coast_tex", ImageTexture.create_from_image(coast))
	_material.set_shader_parameter("mask_tex", ImageTexture.create_from_image(mask))
	_material.set_shader_parameter("land_ramp", _ramp_texture(WorldKitBaker.default_land_ramp()))
	_material.set_shader_parameter("sea_ramp", _ramp_texture(WorldKitBaker.default_sea_ramp()))
	_material.set_shader_parameter("grid", Vector2(w.width, w.height))
	_material.set_shader_parameter("cell_m", w.cell_km * 1000.0)
	_material.set_shader_parameter("max_elev", w.params.max_elevation_m)
	_material.set_shader_parameter("ocean_depth", w.params.ocean_depth_m)
	_map.texture = ImageTexture.create_from_image(mask)
	_prepare_vectors()
	if _tiles != null:
		_tiles.clear()
	_layout()
	set_view(view)


func set_view(v: View) -> void:
	view = v
	if world == null:
		return
	var thematic: bool = v != View.RELIEF and v != View.BIOMES
	_material.set_shader_parameter("use_tint", v != View.RELIEF)
	_material.set_shader_parameter("quiet_sea", thematic)
	_material.set_shader_parameter("contours", show_contours and not thematic)
	_material.set_shader_parameter("shade_strength", 0.5 if thematic else (0.85 if v == View.BIOMES else 1.0))
	if v != View.RELIEF and v != View.TILES:
		_material.set_shader_parameter("tint_tex", _tint(v))
	_map.visible = v != View.TILES
	if v == View.TILES:
		_paint_tiles()
	if _tiles != null:
		_tiles.visible = v == View.TILES
	queue_redraw()
	_overlay.queue_redraw()


func refresh_layers() -> void:
	set_view(view)


## Colour ramp, range, ticks and wording of the current thematic view, and the layer it shows (for the legend).
func view_scale() -> Dictionary:
	match view:
		View.RAINFALL:
			return {"ramp": _rain_ramp(), "lo": RAIN_LO_MM, "hi": RAIN_HI_MM, "log": true, "title": "ANNUAL RAINFALL (MM)", "noun": "RAINFALL",
				"ticks": [10.0, 30.0, 100.0, 300.0, 1000.0, 3000.0], "layer": world.precipitation}
		View.TEMPERATURE:
			return {"ramp": _temp_ramp(), "lo": -24.0, "hi": 30.0, "log": false, "title": "MEAN ANNUAL TEMPERATURE (°C)", "noun": "TEMPERATURE",
				"ticks": [-20.0, -10.0, 0.0, 10.0, 20.0, 30.0], "layer": world.temperature}
		View.SITES:
			var top: float = _max_score()
			return {"ramp": _site_ramp(), "lo": 0.0, "hi": top, "log": false, "title": "SETTLEMENT SITE SCORE", "noun": "SITE SCORE",
				"ticks": [0.0, top * 0.25, top * 0.5, top * 0.75, top], "layer": world.site_score}
		View.RESOURCES:
			return {"ramp": _fertility_ramp(), "lo": 0.0, "hi": 1.0, "log": false, "title": "SOIL FERTILITY", "noun": "FERTILITY",
				"ticks": [0.0, 0.25, 0.5, 0.75, 1.0], "layer": world.fertility}
	return {}


func _tint(v: View) -> ImageTexture:
	if _tint_cache.has(v):
		return _tint_cache[v]
	var img: Image
	match v:
		View.BIOMES:
			img = WorldKitBaker.biome_image(world)
		View.RAINFALL:
			img = WorldKitBaker.layer_image(world, world.precipitation, RAIN_LO_MM, RAIN_HI_MM, _rain_ramp(), true)
		View.TEMPERATURE:
			img = WorldKitBaker.layer_image(world, world.temperature, -24.0, 30.0, _temp_ramp())
		View.SITES:
			img = WorldKitBaker.layer_image(world, world.site_score, 0.0, _max_score(), _site_ramp())
		_:
			img = WorldKitBaker.layer_image(world, world.fertility, 0.0, 1.0, _fertility_ramp())
	var tex := ImageTexture.create_from_image(img)
	_tint_cache[v] = tex
	return tex


func _max_score() -> float:
	if _score_max < 0.0:
		_score_max = 0.05
		for v in world.site_score:
			_score_max = maxf(_score_max, v)
	return _score_max


static func _gradient(offsets: Array, colors: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	return g


## Log scale from RAIN_LO_MM to RAIN_HI_MM: buff deserts, sage steppe and woodland, blue rain belts.
func _rain_ramp() -> Gradient:
	return _gradient([0.0, 0.35, 0.6, 0.82, 1.0], [Color("e9dcb4"), Color("cdd5a2"), Color("8fb5a0"), Color("4f839f"), Color("2d5379")])


## Diverging around 0 °C (offset 24 / 54 of the -24..30 °C range): cool greys below freezing, warm above.
func _temp_ramp() -> Gradient:
	return _gradient([0.0, 0.3, 24.0 / 54.0, 0.68, 1.0], [Color("6f8ba3"), Color("c3cfd2"), Color("efe7d3"), Color("dcae7d"), Color("a9513a")])


func _site_ramp() -> Gradient:
	return _gradient([0.0, 0.35, 0.7, 1.0], [Color("efe8d8"), Color("e2cfa6"), Color("c98a5c"), Color("8e3622")])


func _fertility_ramp() -> Gradient:
	return _gradient([0.0, 0.5, 1.0], [Color("ece4cf"), Color("bccb92"), Color("6f8f4f")])


static func _ramp_texture(g: Gradient) -> GradientTexture1D:
	var t := GradientTexture1D.new()
	t.gradient = g
	t.width = 256
	return t


func _prepare_vectors() -> void:
	_rivers.clear()
	var thr: float = world.params.river_threshold_m3s
	for rv in world.rivers:
		if rv.points.size() < 2:
			continue
		var widths := PackedFloat32Array()
		for q in rv.discharge:
			var t: float = clampf(log(maxf(q, thr) / thr) / log(150.0), 0.0, 1.0)
			widths.append(lerpf(0.6, 3.1, pow(t, 0.85)))
		_rivers.append(Carto.chaikin(rv.points, 2, widths))
	_roads.clear()
	for road in world.roads:
		var sm: Array = Carto.chaikin(road.points, 2)
		_roads.append([sm[0], road.trunk])


func _layout() -> void:
	if world == null:
		return
	var margin_l: float = 50.0
	var margin_r: float = 50.0
	var margin_t: float = 36.0
	var margin_b: float = 36.0
	var avail := Rect2(Vector2(margin_l, margin_t), size - Vector2(margin_l + margin_r, margin_t + margin_b))
	var aspect: float = float(world.width) / float(world.height)
	var w: float = minf(avail.size.x, avail.size.y * aspect)
	var h: float = w / aspect
	map_rect = Rect2(avail.position + (avail.size - Vector2(w, h)) * 0.5, Vector2(w, h)).abs()
	map_rect.position = map_rect.position.round()
	map_rect.size = map_rect.size.round()
	_map.position = map_rect.position
	_map.size = map_rect.size
	_overlay.position = map_rect.position
	_overlay.size = map_rect.size
	_material.set_shader_parameter("px_per_cell", map_rect.size.x / float(world.width))
	if _tiles != null and _tiles.visible:
		_fit_tiles()
	queue_redraw()
	_overlay.queue_redraw()


func _paint_tiles() -> void:
	if _tiles == null:
		_tiles = TileMapLayer.new()
		add_child(_tiles)
		move_child(_tiles, _overlay.get_index())
	_tiles.clear()
	_tiles.tile_set = WorldKitTilePainter.make_swatch_tileset(world.biome_table, 8)
	WorldKitTilePainter.paint_biomes(world, _tiles, 0, Rect2i(), _tile_step())
	_fit_tiles()


func _tile_step() -> int:
	return maxi(1, world.width / 128)


func _fit_tiles() -> void:
	var s: int = _tile_step()
	var cols: float = ceilf(float(world.width) / float(s))
	var rows: float = ceilf(float(world.height) / float(s))
	_tiles.position = map_rect.position
	_tiles.scale = Vector2(map_rect.size.x / (cols * 8.0), map_rect.size.y / (rows * 8.0))


func _to_px(cell_pos: Vector2) -> Vector2:
	return cell_pos * (map_rect.size / Vector2(world.width, world.height))


func _gui_input(event: InputEvent) -> void:
	if world == null or not (event is InputEventMouseMotion):
		return
	var p: Vector2 = (event as InputEventMouseMotion).position - map_rect.position
	if p.x < 0.0 or p.y < 0.0 or p.x >= map_rect.size.x or p.y >= map_rect.size.y:
		cell_hovered.emit(-1)
		return
	var c: Vector2 = p / map_rect.size * Vector2(world.width, world.height)
	cell_hovered.emit(world.index(int(c.x), int(c.y)))


# --- frame -------------------------------------------------------------------------------------------

func _draw() -> void:
	if world == null:
		return
	var r: Rect2 = map_rect
	var ink: Color = Carto.INK
	# Graduated border: latitude bands on the sides, 100 km bands on top and bottom.
	var inner: Rect2 = r.grow(3.5)
	var outer: Rect2 = r.grow(8.5)
	var lat_n: float = world.params.latitude_north_deg
	var lat_s: float = world.params.latitude_south_deg
	var lat_step: float = _lat_step(absf(lat_n - lat_s))
	var bands: Array = _lat_bands(lat_n, lat_s, lat_step)
	for k in bands.size() - 1:
		var y0: float = r.position.y + r.size.y * float(bands[k][1])
		var y1: float = r.position.y + r.size.y * float(bands[k + 1][1])
		if k % 2 == 0:
			draw_rect(Rect2(outer.position.x, y0, inner.position.x - outer.position.x, y1 - y0), ink)
			draw_rect(Rect2(inner.end.x, y0, outer.end.x - inner.end.x, y1 - y0), ink)
	var km_total: float = world.params.map_width_km
	var km_step: float = _km_step(km_total)
	var x_km: float = 0.0
	var band: int = 0
	while x_km < km_total - 0.01:
		var x0: float = r.position.x + r.size.x * x_km / km_total
		var x1: float = r.position.x + r.size.x * minf(x_km + km_step, km_total) / km_total
		if band % 2 == 0:
			draw_rect(Rect2(x0, outer.position.y, x1 - x0, inner.position.y - outer.position.y), ink)
			draw_rect(Rect2(x0, inner.end.y, x1 - x0, outer.end.y - inner.end.y), ink)
		x_km += km_step
		band += 1
	# Fill the corner squares of the band.
	for corner: Vector2 in [outer.position, Vector2(inner.end.x, outer.position.y), Vector2(outer.position.x, inner.end.y), inner.end]:
		draw_rect(Rect2(corner, Vector2(5.0, 5.0)), ink)
	draw_rect(r.grow(0.5), ink, false, 1.0)
	draw_rect(inner, ink, false, 1.0)
	draw_rect(outer, ink, false, 1.0)
	draw_rect(r.grow(15.0), ink, false, 2.2)
	# Labels: latitude every other band, km every other band.
	var fs: int = 12
	for k in bands.size():
		if k % 2 == 1 and k != bands.size() - 1:
			continue
		var lat: float = bands[k][0]
		var y: float = r.position.y + r.size.y * float(bands[k][1])
		var text: String = "%d°%s" % [absi(int(round(lat))), "N" if lat >= 0.0 else "S"]
		var tw: float = _tick_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(_tick_font, Vector2(r.position.x - 19.0 - tw, y + 4.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Carto.INK_SOFT)
		draw_string(_tick_font, Vector2(r.end.x + 19.0, y + 4.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Carto.INK_SOFT)
	x_km = 0.0
	band = 0
	while x_km <= km_total + 0.01:
		if band % 2 == 0:
			var x: float = r.position.x + r.size.x * x_km / km_total
			var text: String = "%d km" % int(x_km) if x_km >= km_total - 0.01 else str(int(x_km))
			var tw: float = _tick_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(_tick_font, Vector2(x - tw * 0.5, r.position.y - 21.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Carto.INK_SOFT)
			draw_string(_tick_font, Vector2(x - tw * 0.5, r.end.y + 30.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Carto.INK_SOFT)
		x_km += km_step
		band += 1


static func _lat_step(span: float) -> float:
	for s: float in [1.0, 2.0, 5.0, 10.0]:
		if span / s <= 22.0:
			return s
	return 15.0


static func _km_step(km: float) -> float:
	for s: float in [10.0, 25.0, 50.0, 100.0, 200.0, 500.0]:
		if km / s <= 26.0:
			return s
	return 1000.0


## Band edges as [latitude, fraction down the map], north to south, at multiples of the step.
static func _lat_bands(lat_n: float, lat_s: float, step: float) -> Array:
	var out: Array = [[lat_n, 0.0]]
	var down: bool = lat_n > lat_s
	var v: float = (floorf(lat_n / step) if down else ceilf(lat_n / step)) * step
	if is_equal_approx(v, lat_n):
		v += -step if down else step
	while (v > lat_s + 0.01) if down else (v < lat_s - 0.01):
		out.append([v, (lat_n - v) / (lat_n - lat_s)])
		v += -step if down else step
	out.append([lat_s, 1.0])
	return out


# --- overlay -----------------------------------------------------------------------------------------

func _draw_overlay() -> void:
	if world == null:
		return
	var o: Control = _overlay
	var tiles: bool = view == View.TILES
	if show_grid:
		_draw_grid(o)
	if show_rivers and not tiles:
		_draw_rivers(o)
	if show_roads:
		_draw_roads(o)
	if view == View.RESOURCES:
		_draw_deposits(o)
	if show_settlements:
		for s in world.settlements:
			Carto.draw_settlement(o, _to_px(s.position), s.rank)
	if show_labels:
		if _labels_for != map_rect.size:
			_labels = _place_labels()
			_labels_for = map_rect.size
		for lb: Dictionary in _labels:
			if lb["kind"] == "settlement" and not show_settlements:
				continue
			if lb["kind"] != "settlement" and (tiles or not show_rivers):
				continue
			_draw_label(o, lb)


func _draw_grid(o: Control) -> void:
	var c := Color(Carto.INK, 0.16)
	var lat_n: float = world.params.latitude_north_deg
	var lat_s: float = world.params.latitude_south_deg
	for b: Array in _lat_bands(lat_n, lat_s, _lat_step(absf(lat_n - lat_s))):
		var y: float = map_rect.size.y * float(b[1])
		o.draw_line(Vector2(0.0, y), Vector2(map_rect.size.x, y), c, 1.0)
	var km_total: float = world.params.map_width_km
	var step: float = _km_step(km_total) * 2.0
	var x_km: float = step
	while x_km < km_total:
		var x: float = map_rect.size.x * x_km / km_total
		o.draw_line(Vector2(x, 0.0), Vector2(x, map_rect.size.y), c, 1.0)
		x_km += step


func _draw_rivers(o: Control) -> void:
	var col := Carto.WATER
	for rv: Array in _rivers:
		var pts: PackedVector2Array = rv[0]
		var widths: PackedFloat32Array = rv[1]
		var run := PackedVector2Array()
		var run_w: float = -1.0
		for k in pts.size():
			var wq: float = snappedf(widths[k], 0.25)
			var p: Vector2 = _to_px(pts[k])
			if run_w < 0.0:
				run_w = wq
			if wq != run_w and run.size() >= 2:
				o.draw_polyline(run, col, run_w, true)
				var last: Vector2 = run[run.size() - 1]
				run = PackedVector2Array([last])
				run_w = wq
			run.append(p)
		if run.size() >= 2:
			o.draw_polyline(run, col, run_w, true)


func _draw_roads(o: Control) -> void:
	var casing := Color(Carto.PAPER, 0.7)
	var px_roads: Array = []
	for rd: Array in _roads:
		var pts := PackedVector2Array()
		for p in (rd[0] as PackedVector2Array):
			pts.append(_to_px(p))
		px_roads.append([pts, rd[1]])
		if pts.size() >= 2:
			o.draw_polyline(pts, casing, 3.2, true)
	for rd: Array in px_roads:
		var pts: PackedVector2Array = rd[0]
		if pts.size() < 2:
			continue
		if rd[1]:
			o.draw_polyline(pts, Carto.ROAD, 1.4, true)
		else:
			Carto.draw_dashed_polyline(o, pts, Carto.ROAD, 1.15, 4.5, 3.5)


func _draw_deposits(o: Control) -> void:
	for d in world.deposits:
		var p: Vector2 = _to_px(d.position)
		var c: Color = DEPOSIT_COLORS.get(d.kind, Carto.INK)
		draw_deposit_symbol(o, p, d.kind, c)


static func draw_deposit_symbol(o: CanvasItem, p: Vector2, kind: StringName, c: Color) -> void:
	var halo := Color(Carto.PAPER, 0.8)
	match kind:
		&"ore":
			var pts := PackedVector2Array([p + Vector2(0, -5), p + Vector2(4.5, 0), p + Vector2(0, 5), p + Vector2(-4.5, 0)])
			o.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -7), p + Vector2(6.5, 0), p + Vector2(0, 7), p + Vector2(-6.5, 0)]), halo)
			o.draw_colored_polygon(pts, c)
		&"gold":
			o.draw_circle(p, 5.5, halo)
			o.draw_circle(p, 4.0, c)
			o.draw_circle(p, 1.6, Carto.PAPER)
		&"stone":
			o.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -7), p + Vector2(6.5, 4.8), p + Vector2(-6.5, 4.8)]), halo)
			o.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -4.6), p + Vector2(4.4, 3.2), p + Vector2(-4.4, 3.2)]), c)
		&"salt":
			o.draw_rect(Rect2(p - Vector2(5.5, 5.5), Vector2(11, 11)), halo)
			o.draw_rect(Rect2(p - Vector2(3.8, 3.8), Vector2(7.6, 7.6)), c)
			o.draw_rect(Rect2(p - Vector2(3.8, 3.8), Vector2(7.6, 7.6)), Carto.INK, false, 1.0)
		_:
			o.draw_circle(p, 5.0, halo)
			o.draw_arc(p, 3.4, 0.0, TAU, 20, c, 1.6, true)


# --- names -------------------------------------------------------------------------------------------

func _place_labels() -> Array:
	var out: Array = []
	var taken: Array[Rect2] = []
	var bounds: Rect2 = Rect2(Vector2.ZERO, map_rect.size).grow(-3.0)
	for s in world.settlements:
		var p: Vector2 = _to_px(s.position)
		var rad: float = Carto.symbol_radius(s.rank)
		taken.append(Rect2(p - Vector2(rad, rad), Vector2(rad, rad) * 2.0))
	# Settlements, most important first.
	for rank: int in [WorldKitData.Rank.CITY, WorldKitData.Rank.TOWN, WorldKitData.Rank.VILLAGE]:
		for s in world.settlements:
			if s.rank != rank:
				continue
			var font: Font = Carto.FONT_SERIF
			var fsize: int = 13
			var text: String = s.name
			var color: Color = Carto.INK
			if rank == WorldKitData.Rank.CITY:
				font = _city_font
				fsize = 16
				text = s.name.to_upper()
			elif rank == WorldKitData.Rank.TOWN:
				font = Carto.FONT_SERIF_MEDIUM
				fsize = 15
			var sz: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
			var asc: float = font.get_ascent(fsize)
			var cap: float = asc * 0.68
			var p: Vector2 = _to_px(s.position)
			var gap: float = Carto.symbol_radius(rank) + 3.0
			var baselines: Array[Vector2] = [
				p + Vector2(gap, cap * 0.5), p + Vector2(-gap - sz.x, cap * 0.5),
				p + Vector2(-sz.x * 0.5, -gap - 1.0), p + Vector2(-sz.x * 0.5, gap + cap + 1.0),
				p + Vector2(gap - 2.0, -gap + 2.0), p + Vector2(gap - 2.0, gap + cap - 1.0),
				p + Vector2(-gap - sz.x + 2.0, -gap + 2.0), p + Vector2(-gap - sz.x + 2.0, gap + cap - 1.0),
			]
			for b in baselines:
				var rect := Rect2(b - Vector2(0.0, cap + 1.0), Vector2(sz.x, cap + 4.0)).grow(1.5)
				if bounds.encloses(rect) and not _hits(rect, taken):
					taken.append(rect)
					out.append({"kind": "settlement", "text": text, "font": font, "size": fsize, "color": color, "pos": b, "angle": 0.0})
					break
	# Lakes: only bodies that read as water at this scale, largest first; the name sits in the lake when it
	# fits and beside it otherwise.
	var px_area: float = pow(map_rect.size.x / float(world.width), 2.0)
	var lakes: Array = []
	for lake in world.lakes:
		if lake.name != "" and float(lake.cells.size()) * px_area >= MIN_LAKE_LABEL_PX2:
			lakes.append(lake)
	lakes.sort_custom(func(a: WorldKitData.Lake, b: WorldKitData.Lake) -> bool: return a.cells.size() > b.cells.size())
	var lake_count: int = 0
	for lake: WorldKitData.Lake in lakes:
		if lake_count >= MAX_LAKE_LABELS:
			break
		var font: Font = Carto.FONT_SERIF_ITALIC
		var fsize: int = 13
		var sz: Vector2 = font.get_string_size(lake.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
		var c: Vector2 = _to_px(lake.center)
		var r: float = sqrt(float(lake.cells.size()) * px_area / PI) + 3.0
		for b: Vector2 in [c + Vector2(-sz.x * 0.5, 4.0), c + Vector2(r, 4.0), c + Vector2(-r - sz.x, 4.0),
				c + Vector2(-sz.x * 0.5, r + 11.0), c + Vector2(-sz.x * 0.5, -r - 3.0)]:
			var rect := Rect2(b - Vector2(0.0, 10.0), Vector2(sz.x, 13.0)).grow(1.0)
			if bounds.encloses(rect) and not _hits(rect, taken):
				taken.append(rect)
				out.append({"kind": "water", "text": lake.name, "font": font, "size": fsize, "color": Carto.WATER, "pos": b, "angle": 0.0})
				lake_count += 1
				break
	# Rivers: only the main streams, longest first; italic, along the stream, beside the line.
	var rivers: Array = []
	for rv in world.rivers:
		if rv.name != "" and rv.points.size() >= 6 and rv.strahler >= MIN_RIVER_LABEL_ORDER:
			rivers.append(rv)
	rivers.sort_custom(func(a: WorldKitData.River, b: WorldKitData.River) -> bool: return a.length_km > b.length_km)
	var river_count: int = 0
	for rv: WorldKitData.River in rivers:
		if river_count >= MAX_RIVER_LABELS:
			break
		var font: Font = Carto.FONT_SERIF_ITALIC
		var fsize: int = 12
		var sz: Vector2 = font.get_string_size(rv.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
		var pts := PackedVector2Array()
		for q in rv.points:
			pts.append(_to_px(q))
		for frac: float in [0.55, 0.4, 0.7, 0.3, 0.8, 0.2]:
			var placed: Dictionary = _river_label(pts, frac, sz, font, fsize, rv.name)
			if placed.is_empty():
				continue
			var rect: Rect2 = placed["rect"]
			if bounds.encloses(rect) and not _hits(rect, taken):
				taken.append(rect)
				out.append(placed)
				river_count += 1
				break
	return out


func _river_label(pts: PackedVector2Array, frac: float, sz: Vector2, font: Font, fsize: int, text: String) -> Dictionary:
	var total: float = 0.0
	for k in range(1, pts.size()):
		total += pts[k].distance_to(pts[k - 1])
	if total < sz.x * 1.3:
		return {}
	var target: float = total * frac
	var along: float = 0.0
	var mid := Vector2.ZERO
	var k_mid: int = 0
	for k in range(1, pts.size()):
		var seg: float = pts[k].distance_to(pts[k - 1])
		if along + seg >= target:
			mid = pts[k - 1].lerp(pts[k], (target - along) / maxf(seg, 1.0e-6))
			k_mid = k
			break
		along += seg
	# Direction over a window about as long as the name.
	var a: Vector2 = _point_at(pts, maxf(target - sz.x * 0.6, 0.0))
	var b: Vector2 = _point_at(pts, minf(target + sz.x * 0.6, total))
	var dir: Vector2 = (b - a).normalized()
	if dir == Vector2.ZERO:
		return {}
	if dir.x < 0.0:
		dir = -dir
	var angle: float = dir.angle()
	if absf(angle) > deg_to_rad(65.0):
		return {}
	var normal := Vector2(dir.y, -dir.x)
	if normal.y > 0.0:
		normal = -normal
	var origin: Vector2 = mid + normal * 7.0
	var half := Vector2(sz.x * 0.5, 0.0)
	var corners: Array[Vector2] = []
	for off: Vector2 in [Vector2(-half.x, -11.0), Vector2(half.x, -11.0), Vector2(-half.x, 3.0), Vector2(half.x, 3.0)]:
		corners.append(origin + off.rotated(angle))
	var lo := corners[0]
	var hi := corners[0]
	for c in corners:
		lo = lo.min(c)
		hi = hi.max(c)
	return {"kind": "water", "text": text, "font": font, "size": fsize, "color": Carto.WATER, "pos": origin, "angle": angle,
		"rect": Rect2(lo, hi - lo).grow(1.0), "width": sz.x, "k": k_mid}


static func _point_at(pts: PackedVector2Array, dist: float) -> Vector2:
	var along: float = 0.0
	for k in range(1, pts.size()):
		var seg: float = pts[k].distance_to(pts[k - 1])
		if along + seg >= dist:
			return pts[k - 1].lerp(pts[k], (dist - along) / maxf(seg, 1.0e-6))
		along += seg
	return pts[pts.size() - 1]


static func _hits(rect: Rect2, taken: Array[Rect2]) -> bool:
	for t in taken:
		if t.intersects(rect):
			return true
	return false


func _draw_label(o: Control, lb: Dictionary) -> void:
	var font: Font = lb["font"]
	var fsize: int = lb["size"]
	var text: String = lb["text"]
	var halo := Color(Carto.PAPER, 0.88)
	var angle: float = lb["angle"]
	if angle == 0.0:
		var pos: Vector2 = lb["pos"]
		o.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 4, halo)
		o.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, lb["color"])
		return
	var w: float = lb["width"]
	o.draw_set_transform(lb["pos"], angle)
	o.draw_string_outline(font, Vector2(-w * 0.5, 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 4, halo)
	o.draw_string(font, Vector2(-w * 0.5, 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, lb["color"])
	o.draw_set_transform(Vector2.ZERO, 0.0)
