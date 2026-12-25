extends Control
## The plate's legend: the colour scale of the current view, map symbols, a scale bar and a north arrow, and
## at the foot of the column a diagram of the world drawn from its layers: the hypsographic curve (relief),
## the climate of the land cells over the biome table's classes (biomes, tiles), or the distribution of the
## shown layer over land (thematic views).

const Carto := preload("res://demo/carto.gd")
const MapPlate := preload("res://demo/map_plate.gd")

const WIDTH: float = 250.0
const AXIS_LEFT: float = 34.0
## Heading, gap, tick labels and caption around a diagram's plot.
const DIAGRAM_CHROME: float = 18.0 + 4.0 + 34.0

var plate: MapPlate
var _small: Font = Carto.FONT_SANS
var _caps: FontVariation = Carto.tracked(Carto.FONT_SANS_BOLD, 2)
# Diagram data are computed once per world and view (a full pass over a 1024² world takes a moment).
var _cache_world: WorldKitData
var _cache: Dictionary = {}


func _ready() -> void:
	custom_minimum_size = Vector2(270, 470)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if plate == null or plate.world == null:
		return
	var w: WorldKitData = plate.world
	if w != _cache_world:
		_cache_world = w
		_cache.clear()
	var y: float = 4.0
	match plate.view:
		MapPlate.View.RELIEF:
			var top: float = w.params.max_elevation_m
			var deep: float = w.params.ocean_depth_m
			y = _band_ramp(y, "ELEVATION", WorldKitBaker.default_land_ramp(), top,
				_band_ticks([0.0, 200.0, 500.0, 1000.0, 2000.0, 3000.0], top), "m")
			y = _band_ramp(y + 8.0, "SEA DEPTH", WorldKitBaker.default_sea_ramp(), deep,
				_band_ticks([0.0, 200.0, 1000.0, 2000.0, 3000.0], deep), "m")
			_text(Vector2(0, y), "Contours every 200 m, index contours 1000 m.", 11, Carto.INK_SOFT)
			y += 20.0
		MapPlate.View.BIOMES, MapPlate.View.TILES:
			y = _biome_table(y, w)
		_:
			var sc: Dictionary = plate.view_scale()
			y = _ramp(y, sc["title"], sc["ramp"], sc["lo"], sc["hi"], sc["log"], sc["ticks"])
			if plate.view == MapPlate.View.RESOURCES:
				y = _deposits(y + 6.0, w)
	y = _symbols(y + 8.0)
	y = _scale_bar(y + 10.0, w)
	var note: String = _method_note(w)
	if note != "":
		var nh: float = _small.get_multiline_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, WIDTH, 11).y
		if size.y - (y + 14.0 + 18.0 + nh) - DIAGRAM_CHROME - 14.0 >= 110.0:
			y = _heading(y + 14.0, "METHOD")
			draw_multiline_string(_small, Vector2(0, y + 9.0), note, HORIZONTAL_ALIGNMENT_LEFT, WIDTH, 11, -1, Carto.INK_SOFT)
			y += nh
	_diagram(y + 14.0, w)


# --- text helpers ------------------------------------------------------------------------------------

func _text(pos: Vector2, s: String, fsize: int, color: Color, font: Font = null) -> void:
	draw_string(font if font != null else _small, pos + Vector2(0, fsize), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, color)


func _heading(y: float, s: String) -> float:
	draw_string(_caps, Vector2(0, y + 11.0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Carto.INK)
	return y + 18.0


## A tick label centred on x, kept inside the column.
func _tick_label(x: float, baseline: float, s: String, color: Color = Carto.INK_SOFT) -> void:
	var tw: float = _small.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(_small, Vector2(clampf(x - tw * 0.5, 0.0, WIDTH + 18.0 - tw), baseline), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, color)


## A label right-aligned against x.
func _right_label(x: float, baseline: float, s: String) -> void:
	var tw: float = _small.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	draw_string(_small, Vector2(x - tw, baseline), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Carto.INK_SOFT)


static func _num(v: float) -> String:
	if absf(v) < 10.0 and not is_equal_approx(v, roundf(v)):
		return ("%.2f" % v).trim_suffix("0") if absf(v) < 1.0 else "%.1f" % v
	return str(int(round(v))).replace("-", "−")


static func _pct(share: float) -> String:
	var p: int = int(round(share * 100.0))
	return "<1 %" if p < 1 else "%d %%" % p


# --- scales ------------------------------------------------------------------------------------------

static func _band_ticks(base: Array, top: float) -> Array:
	var out: Array = []
	for v: float in base:
		if v < top - 1.0:
			out.append(v)
	out.append(top)
	return out


## A ramp whose tick values sit at equal spacing (piecewise linear between them), so the low bands where most
## land lies get as much room as the high ones.
func _band_ramp(y: float, title: String, g: Gradient, top: float, ticks: Array, unit: String) -> float:
	y = _heading(y, title)
	var n: int = ticks.size()
	var seg: float = WIDTH / float(n - 1)
	var strips: int = 125
	var sw: float = WIDTH / float(strips)
	for k in strips:
		var xc: float = (float(k) + 0.5) * sw
		var j: int = mini(int(xc / seg), n - 2)
		var v: float = lerpf(float(ticks[j]), float(ticks[j + 1]), (xc - float(j) * seg) / seg)
		draw_rect(Rect2(float(k) * sw, y, sw + 0.6, 11.0), g.sample(clampf(v / top, 0.0, 1.0)))
	draw_rect(Rect2(0, y, WIDTH, 11.0), Carto.INK, false, 1.0)
	for j in n:
		var x: float = float(j) * seg
		draw_line(Vector2(x, y + 11.0), Vector2(x, y + 15.0), Carto.INK, 1.0)
		_tick_label(x, y + 27.0, _num(float(ticks[j])) + (" " + unit if j == n - 1 else ""))
	return y + 34.0


static func _unit_x(v: float, lo: float, hi: float, log_scale: bool) -> float:
	if log_scale:
		return (log(maxf(v, 1.0e-6)) - log(lo)) / (log(hi) - log(lo))
	return (v - lo) / maxf(hi - lo, 1.0e-6)


func _ramp(y: float, title: String, g: Gradient, lo: float, hi: float, log_scale: bool, ticks: Array) -> float:
	y = _heading(y, title)
	var strips: int = 125
	var sw: float = WIDTH / float(strips)
	for k in strips:
		draw_rect(Rect2(float(k) * sw, y, sw + 0.6, 11.0), g.sample((float(k) + 0.5) / float(strips)))
	draw_rect(Rect2(0, y, WIDTH, 11.0), Carto.INK, false, 1.0)
	for v: float in ticks:
		var t: float = _unit_x(v, lo, hi, log_scale)
		if t < -0.001 or t > 1.001:
			continue
		var x: float = clampf(t, 0.0, 1.0) * WIDTH
		draw_line(Vector2(x, y + 11.0), Vector2(x, y + 15.0), Carto.INK, 1.0)
		_tick_label(x, y + 27.0, _num(v))
	return y + 34.0


# --- biome table, deposits, symbols, scale -------------------------------------------------------------

func _biome_table(y: float, w: WorldKitData) -> float:
	y = _heading(y, "BIOMES  ·  SHARE OF LAND")
	var shares: Dictionary = _shares(w)
	var keys: Array = shares.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return float(shares[a]) > float(shares[b]))
	var most: float = float(shares[keys[0]]) if not keys.is_empty() else 1.0
	var hidden := PackedStringArray()
	var shown: int = 0
	for key: Variant in keys:
		var share: float = shares[key]
		var b: WorldKitBiome = w.biome_table.biomes[w.biome_table.find_key(key)]
		if share < 0.005 or shown >= 13:
			hidden.append(b.display_name)
			continue
		draw_rect(Rect2(0, y + 2.0, 11, 11), b.color)
		draw_rect(Rect2(0, y + 2.0, 11, 11), Color(Carto.INK, 0.55), false, 1.0)
		draw_string(_small, Vector2(18.0, y + 12.0), b.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Carto.INK)
		draw_rect(Rect2(156.0, y + 6.0, maxf(1.0, 58.0 * share / most), 3.0), Color(Carto.INK_SOFT, 0.55))
		draw_string(_small, Vector2(WIDTH - 32.0, y + 12.0), _pct(share), HORIZONTAL_ALIGNMENT_RIGHT, 32, 12, Carto.INK_SOFT)
		y += 15.0
		shown += 1
	if not hidden.is_empty():
		var line: String = "Under 0.5 %: " + ", ".join(hidden) + "."
		if _small.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x > WIDTH - 18.0:
			line = "%d more biomes under 0.5 %% each." % hidden.size()
		_text(Vector2(18.0, y + 1.0), line, 11, Carto.INK_SOFT)
		y += 16.0
	return y + 2.0


func _deposits(y: float, w: WorldKitData) -> float:
	y = _heading(y, "DEPOSITS")
	var counts: Dictionary = {}
	for d in w.deposits:
		counts[d.kind] = int(counts.get(d.kind, 0)) + 1
	var col: int = 0
	var row_y: float = y
	for kind: StringName in [&"ore", &"gold", &"stone", &"salt", &"fish"]:
		var x: float = 0.0 if col == 0 else 136.0
		MapPlate.draw_deposit_symbol(self, Vector2(x + 7.0, row_y + 8.0), kind, MapPlate.DEPOSIT_COLORS[kind])
		draw_string(_small, Vector2(x + 20.0, row_y + 12.0), "%s (%d)" % [String(kind).capitalize(), int(counts.get(kind, 0))], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Carto.INK)
		col = 1 - col
		if col == 0:
			row_y += 19.0
	return row_y + (19.0 if col == 1 else 0.0)


func _symbols(y: float) -> float:
	y = _heading(y, "SYMBOLS")
	var rows: Array = [["city", "City"], ["town", "Town"], ["village", "Village"], ["trunk", "Trunk road"],
		["track", "Branch road"], ["river", "River"], ["lake", "Lake"], ["salt", "Dry lake bed"]]
	for k in rows.size():
		var col: int = k % 2
		var x: float = 0.0 if col == 0 else 136.0
		var ry: float = y + float(k / 2) * 20.0
		var c := Vector2(x + 12.0, ry + 8.0)
		match rows[k][0]:
			"city":
				Carto.draw_city(self, c)
			"town":
				Carto.draw_town(self, c)
			"village":
				Carto.draw_village(self, c)
			"trunk":
				draw_line(c - Vector2(11, 0), c + Vector2(11, 0), Carto.ROAD, 1.4, true)
			"track":
				Carto.draw_dashed_polyline(self, PackedVector2Array([c - Vector2(11, 0), c + Vector2(11, 0)]), Carto.ROAD, 1.15, 4.5, 3.5)
			"river":
				draw_polyline(PackedVector2Array([c + Vector2(-11, 3), c + Vector2(-4, -2), c + Vector2(4, 2), c + Vector2(11, -3)]), Carto.WATER, 1.8, true)
			"lake":
				draw_rect(Rect2(c - Vector2(10, 6), Vector2(20, 12)), Color("bdd6de"))
				draw_rect(Rect2(c - Vector2(10, 6), Vector2(20, 12)), Carto.WATER, false, 1.0)
			"salt":
				draw_rect(Rect2(c - Vector2(10, 6), Vector2(20, 12)), Color("ece6d6"))
				for d in 9:
					draw_rect(Rect2(c + Vector2(-8 + (d % 3) * 7, -4 + (d / 3) * 4), Vector2(1, 1)), Carto.CONTOUR)
		draw_string(_small, Vector2(x + 30.0, ry + 12.0), rows[k][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Carto.INK)
	return y + 80.0


func _scale_bar(y: float, w: WorldKitData) -> float:
	y = _heading(y, "SCALE")
	var px_per_km: float = plate.map_rect.size.x / w.params.map_width_km
	var nice: float = 100.0
	for s: float in [10.0, 20.0, 50.0, 100.0, 200.0, 250.0, 500.0, 1000.0]:
		if s * px_per_km <= 52.0:
			nice = s
	var seg: float = nice * px_per_km
	for k in 4:
		var r := Rect2(float(k) * seg, y + 4.0, seg, 6.0)
		draw_rect(r, Carto.INK if k % 2 == 0 else Carto.PAPER)
		draw_rect(r, Carto.INK, false, 1.0)
	for k in 5:
		var x: float = float(k) * seg
		var s: String = _num(nice * float(k)) + (" km" if k == 4 else "")
		var tw: float = _small.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_string(_small, Vector2(x - (tw * 0.5 if k < 4 else 6.0), y + 24.0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Carto.INK_SOFT)
	_text(Vector2(0, y + 30.0), "1 cell = %.2f km  ·  map %d km across" % [w.cell_km, int(w.params.map_width_km)], 12, Carto.INK_SOFT)
	# North arrow: a split needle.
	var c := Vector2(238.0, y + 8.0)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -16), c + Vector2(6, 10), c + Vector2(0, 5)]), Carto.INK)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -16), c + Vector2(-6, 10), c + Vector2(0, 5)]), Carto.PAPER)
	draw_polyline(PackedVector2Array([c + Vector2(0, -16), c + Vector2(-6, 10), c + Vector2(0, 5), c + Vector2(6, 10), c + Vector2(0, -16)]), Carto.INK, 1.0, true)
	draw_string(Carto.FONT_SERIF_BOLD, c + Vector2(-5, -20), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Carto.INK)
	return y + 46.0


## How the shown layer was made, in a sentence or two (drawn when the column has room).
func _method_note(w: WorldKitData) -> String:
	var p: WorldKitParams = w.params
	match plate.view:
		MapPlate.View.RAINFALL:
			return "Winds carry sea moisture inland; rising air rains it out on windward slopes, so the lee of a range lies in rain shadow."
		MapPlate.View.TEMPERATURE:
			return "Sea-level temperature falls with latitude; the land cools a further %.1f °C for every kilometre of height." % p.lapse_rate_c_per_km
		MapPlate.View.SITES:
			return "Each cell scores water, fertility, coast, defence and nearby resources, scaled by the biome's habitability. Settlements take the best sites at least %d km apart." % int(p.settlement_spacing_km)
		MapPlate.View.RESOURCES:
			return "Fertility comes from biome soil, moisture and flat ground, with a floodplain bonus. Ore and gold follow the mountain belts, salt the closed basins, fish the cold shelves."
	return ""


# --- diagram -----------------------------------------------------------------------------------------

## The diagram sits at the foot of the column; its plot takes the height left over, between 70 and 150 px.
func _diagram(top_y: float, w: WorldKitData) -> void:
	var plot_h: float = minf(150.0, size.y - top_y - DIAGRAM_CHROME)
	if plot_h < 70.0:
		return
	var y: float = size.y - DIAGRAM_CHROME - plot_h
	draw_line(Vector2(0, y - 8.0), Vector2(WIDTH, y - 8.0), Carto.RULE, 1.0)
	match plate.view:
		MapPlate.View.RELIEF:
			_hypsographic(y, plot_h, w)
		MapPlate.View.BIOMES, MapPlate.View.TILES:
			_climate_space(y, plot_h, w)
		_:
			_histogram(y, plot_h, w)


## Share of the whole map (sea floor included) that lies above each height.
func _hypsographic(y: float, h: float, w: WorldKitData) -> void:
	y = _heading(y, "HYPSOGRAPHIC CURVE")
	var data: Dictionary = _hypsometry(w)
	var q: PackedFloat32Array = data["quantiles"]
	var land: float = data["land"]
	var top: float = w.params.max_elevation_m
	var deep: float = w.params.ocean_depth_m
	var plot := Rect2(AXIS_LEFT, y + 4.0, WIDTH - AXIS_LEFT, h)
	var to_y := func(e: float) -> float:
		return plot.position.y + plot.size.y * (top - clampf(e, -deep, top)) / (top + deep)
	var land_ramp: Gradient = WorldKitBaker.default_land_ramp()
	var sea_ramp: Gradient = WorldKitBaker.default_sea_ramp()
	var sea_y: float = to_y.call(0.0)
	var cols: int = int(plot.size.x / 2.0)
	var line := PackedVector2Array()
	for c in cols:
		var f: float = (float(c) + 0.5) / float(cols)
		var e: float = _quantile(q, f)
		var x0: float = plot.position.x + float(c) * 2.0
		var ye: float = to_y.call(e)
		if e >= 0.0:
			draw_rect(Rect2(x0, ye, 2.0, sea_y - ye), land_ramp.sample(clampf(e / top, 0.0, 1.0)))
			draw_rect(Rect2(x0, sea_y, 2.0, plot.end.y - sea_y), Carto.PAPER_DARK)
		else:
			draw_rect(Rect2(x0, sea_y, 2.0, ye - sea_y), sea_ramp.sample(clampf(-e / deep, 0.0, 1.0)))
			draw_rect(Rect2(x0, ye, 2.0, plot.end.y - ye), Carto.PAPER_DARK)
	for k in q.size():
		line.append(Vector2(plot.position.x + plot.size.x * float(k) / float(q.size() - 1), to_y.call(q[k])))
	for v: float in [4000.0, 2000.0, 0.0, -2000.0, -4000.0]:
		if v > top or v < -deep:
			continue
		var gy: float = to_y.call(v)
		if v != 0.0:
			draw_line(Vector2(plot.position.x, gy), Vector2(plot.end.x, gy), Color(Carto.RULE, 0.9), 1.0)
		_right_label(plot.position.x - 4.0, gy + 4.0, _num(v))
	draw_line(Vector2(plot.position.x, sea_y), Vector2(plot.end.x, sea_y), Carto.INK_SOFT, 1.0)
	draw_polyline(line, Carto.INK, 1.3, true)
	draw_rect(plot, Carto.INK, false, 1.0)
	# The coast: where the curve crosses sea level.
	var cx: float = plot.position.x + plot.size.x * land
	draw_line(Vector2(cx, sea_y - 4.0), Vector2(cx, sea_y + 4.0), Carto.INK, 1.0)
	var note: String = "%d %% above sea level" % int(round(land * 100.0))
	var tw: float = _small.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	var nx: float = clampf(cx + 5.0, plot.position.x + 2.0, plot.end.x - tw - 3.0)
	draw_string_outline(_small, Vector2(nx, sea_y - 5.0), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color(Carto.PAPER, 0.9))
	draw_string(_small, Vector2(nx, sea_y - 5.0), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Carto.INK)
	for k in 5:
		var x: float = plot.position.x + plot.size.x * float(k) / 4.0
		draw_line(Vector2(x, plot.end.y), Vector2(x, plot.end.y + 3.0), Carto.INK, 1.0)
		_tick_label(x, plot.end.y + 15.0, str(k * 25) + (" %" if k == 4 else ""))
	_text(Vector2(0, plot.end.y + 18.0), "Height (m) against the share of the map above it.", 11, Carto.INK_SOFT)


## Mean annual temperature against annual rainfall of sampled land cells, over the biome table's classes.
func _climate_space(y: float, h: float, w: WorldKitData) -> void:
	y = _heading(y, "CLIMATE OF LAND CELLS")
	var plot := Rect2(AXIS_LEFT, y + 4.0, WIDTH - AXIS_LEFT, h)
	var t_lo: float = -20.0
	var t_hi: float = 32.0
	var p_lo: float = 10.0
	var p_hi: float = 4000.0
	var to_x := func(t: float) -> float:
		return plot.position.x + plot.size.x * (clampf(t, t_lo, t_hi) - t_lo) / (t_hi - t_lo)
	var to_y := func(p: float) -> float:
		return plot.end.y - plot.size.y * (log(clampf(p, p_lo, p_hi)) - log(p_lo)) / (log(p_hi) - log(p_lo))
	for b: WorldKitBiome in w.biome_table.biomes:
		if b.kind != WorldKitBiome.Kind.LAND or b.min_elevation_m > -1.0e5 or b.max_elevation_m < 1.0e5:
			continue
		var x0: float = to_x.call(b.min_temp_c)
		var x1: float = to_x.call(b.max_temp_c)
		var y0: float = to_y.call(b.max_precip_mm)
		var y1: float = to_y.call(b.min_precip_mm)
		if x1 - x0 < 0.5 or y1 - y0 < 0.5:
			continue
		var r := Rect2(x0, y0, x1 - x0, y1 - y0)
		draw_rect(r, b.color.lerp(Carto.PAPER, 0.12))
		draw_rect(r, Carto.PAPER, false, 1.0)
	var pts: PackedVector2Array = _climate_points(w)
	var dot := Color(Carto.INK, 0.36)
	for v in pts:
		draw_rect(Rect2(to_x.call(v.x) - 0.75, to_y.call(v.y) - 0.75, 1.5, 1.5), dot)
	draw_rect(plot, Carto.INK, false, 1.0)
	for p: float in [10.0, 30.0, 100.0, 300.0, 1000.0, 3000.0]:
		var gy: float = to_y.call(p)
		draw_line(Vector2(plot.position.x - 3.0, gy), Vector2(plot.position.x, gy), Carto.INK, 1.0)
		_right_label(plot.position.x - 5.0, gy + 4.0, _num(p))
	for t: float in [-20.0, -10.0, 0.0, 10.0, 20.0, 30.0]:
		var x: float = to_x.call(t)
		draw_line(Vector2(x, plot.end.y), Vector2(x, plot.end.y + 3.0), Carto.INK, 1.0)
		_tick_label(x, plot.end.y + 15.0, _num(t) + (" °C" if t == 30.0 else ""))
	_text(Vector2(0, plot.end.y + 18.0), "Rainfall (mm / yr, log) against temperature.", 11, Carto.INK_SOFT)


## Share of land cells in 50 bins of the shown layer, on the same scale and colours as its ramp.
func _histogram(y: float, h: float, w: WorldKitData) -> void:
	var sc: Dictionary = plate.view_scale()
	y = _heading(y, "LAND CELLS BY " + String(sc["noun"]))
	var lo: float = sc["lo"]
	var hi: float = sc["hi"]
	var log_scale: bool = sc["log"]
	var g: Gradient = sc["ramp"]
	var shares: PackedFloat32Array = _layer_histogram(w, sc["layer"], lo, hi, log_scale)
	var most: float = 0.0
	for s in shares:
		most = maxf(most, s)
	var step: float = 0.01
	for c: float in [0.01, 0.02, 0.05, 0.1, 0.2]:
		if most / c <= 4.0:
			step = c
			break
	var top: float = maxf(most * 1.12, 1.0e-6)
	var plot := Rect2(0.0, y + 4.0, WIDTH, h)
	var grid := PackedVector2Array()  # (share, y) of each gridline
	var g_v: float = step
	while g_v <= most + 1.0e-6:
		var gy: float = plot.end.y - plot.size.y * g_v / top
		draw_line(Vector2(0, gy), Vector2(WIDTH, gy), Color(Carto.RULE, 0.9), 1.0)
		grid.append(Vector2(g_v, gy))
		g_v += step
	var bins: int = shares.size()
	var bw: float = WIDTH / float(bins)
	for k in bins:
		var bh: float = plot.size.y * shares[k] / top
		if bh <= 0.0:
			continue
		draw_rect(Rect2(float(k) * bw + 0.5, plot.end.y - bh, bw - 1.0, bh), g.sample((float(k) + 0.5) / float(bins)))
	# Gridline labels go on top of the bars with a paper halo, so a tall first bin cannot hide them.
	for gl in grid:
		var label: String = "%d %%" % int(round(gl.x * 100.0))
		var at := Vector2(1.0, gl.y - 2.0)
		draw_string_outline(_small, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 4, Carto.PAPER)
		draw_string(_small, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Carto.INK_SOFT)
	draw_line(Vector2(0, plot.end.y), Vector2(WIDTH, plot.end.y), Carto.INK, 1.0)
	for v: float in sc["ticks"]:
		var t: float = _unit_x(v, lo, hi, log_scale)
		if t < -0.001 or t > 1.001:
			continue
		var x: float = clampf(t, 0.0, 1.0) * WIDTH
		draw_line(Vector2(x, plot.end.y), Vector2(x, plot.end.y + 3.0), Carto.INK, 1.0)
		_tick_label(x, plot.end.y + 15.0, _num(v))
	var caption: String = "Share of land cells; the map's own ramp."
	if plate.view == MapPlate.View.SITES:
		# Rug: the score of each settled cell, on the baseline.
		for s in w.settlements:
			var x: float = clampf(_unit_x(w.site_score[s.cell], lo, hi, false), 0.0, 1.0) * WIDTH
			draw_line(Vector2(x, plot.end.y - 6.0), Vector2(x, plot.end.y), Carto.INK, 1.2)
		caption = "Share of land cells; ticks on the axis are the settled cells."
	_text(Vector2(0, plot.end.y + 18.0), caption, 11, Carto.INK_SOFT)


# --- cached data -------------------------------------------------------------------------------------

func _shares(w: WorldKitData) -> Dictionary:
	if not _cache.has("shares"):
		_cache["shares"] = WorldKitBiomes.land_shares(w)
	return _cache["shares"]


## Elevations of a regular sample of cells, sorted high to low and reduced to 109 quantiles, and the land share.
func _hypsometry(w: WorldKitData) -> Dictionary:
	if _cache.has("hyps"):
		return _cache["hyps"]
	var n: int = w.cell_count()
	var stride: int = _stride(w, 65536)
	var sample := PackedFloat32Array()
	var land: int = 0
	var count: int = 0
	var i: int = 0
	while i < n:
		sample.append(w.elevation[i])
		if w.ocean[i] == 0:
			land += 1
		count += 1
		i += stride
	sample.sort()
	sample.reverse()
	var q := PackedFloat32Array()
	for k in 109:
		q.append(sample[int(round(float(k) / 108.0 * float(sample.size() - 1)))])
	var out: Dictionary = {"quantiles": q, "land": float(land) / float(maxi(count, 1))}
	_cache["hyps"] = out
	return out


static func _quantile(q: PackedFloat32Array, f: float) -> float:
	var x: float = clampf(f, 0.0, 1.0) * float(q.size() - 1)
	var k: int = mini(int(x), q.size() - 2)
	return lerpf(q[k], q[k + 1], x - float(k))


## (temperature, rainfall) of about 1800 land cells taken at a regular stride (lakes and dry beds left out).
func _climate_points(w: WorldKitData) -> PackedVector2Array:
	if _cache.has("climate"):
		return _cache["climate"]
	var pts := PackedVector2Array()
	var n: int = w.cell_count()
	var stride: int = _stride(w, 4200)
	var i: int = 0
	while i < n:
		if w.ocean[i] == 0 and w.water[i] != WorldKitData.Water.LAKE and w.lake_id[i] >= 0:
			pts.append(Vector2(w.temperature[i], w.precipitation[i]))
		i += stride
	_cache["climate"] = pts
	return pts


func _layer_histogram(w: WorldKitData, layer: PackedFloat32Array, lo: float, hi: float, log_scale: bool) -> PackedFloat32Array:
	var key: String = "hist_%d" % plate.view
	if _cache.has(key):
		return _cache[key]
	var bins: int = 50
	var counts := PackedFloat32Array()
	counts.resize(bins)
	var n: int = w.cell_count()
	var stride: int = _stride(w, 262144)
	var total: int = 0
	var i: int = 0
	while i < n:
		if w.ocean[i] == 0 and w.water[i] != WorldKitData.Water.LAKE:
			var t: float = _unit_x(layer[i], lo, hi, log_scale)
			counts[clampi(int(t * float(bins)), 0, bins - 1)] += 1.0
			total += 1
		i += stride
	for k in bins:
		counts[k] /= float(maxi(total, 1))
	_cache[key] = counts
	return counts


## A sampling stride that gives about `target` cells and does not divide the row width (so a sample is not
## stuck on a few columns).
static func _stride(w: WorldKitData, target: int) -> int:
	var s: int = maxi(1, w.cell_count() / target)
	while s > 1 and w.width % s == 0:
		s += 1
	return s
