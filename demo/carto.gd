extends RefCounted
## Shared cartographic style of the demo: the palette, fonts and symbol drawing used by the map and the legend.

const PAPER := Color("f2ece0")
const PAPER_DARK := Color("e7dfcf")
const INK := Color("2a2620")
const INK_SOFT := Color("6b6255")
const RULE := Color("c9bfae")
const ACCENT := Color("a3442a")
const WATER := Color("33648f")
const ROAD := Color("8f3a25")
const CONTOUR := Color("735233")

const FONT_SERIF: FontFile = preload("res://demo/fonts/eb-garamond-latin-400-normal.woff2")
const FONT_SERIF_ITALIC: FontFile = preload("res://demo/fonts/eb-garamond-latin-400-italic.woff2")
const FONT_SERIF_MEDIUM: FontFile = preload("res://demo/fonts/eb-garamond-latin-500-normal.woff2")
const FONT_SERIF_BOLD: FontFile = preload("res://demo/fonts/eb-garamond-latin-600-normal.woff2")
const FONT_SANS: FontFile = preload("res://demo/fonts/ibm-plex-sans-condensed-latin-400-normal.woff2")
const FONT_SANS_MEDIUM: FontFile = preload("res://demo/fonts/ibm-plex-sans-condensed-latin-500-normal.woff2")
const FONT_SANS_BOLD: FontFile = preload("res://demo/fonts/ibm-plex-sans-condensed-latin-600-normal.woff2")
const FONT_MONO: FontFile = preload("res://demo/fonts/ibm-plex-mono-latin-400-normal.woff2")


## A font with extra letter spacing (for capitals and small headings).
static func tracked(base: Font, spacing: int) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = base
	f.spacing_glyph = spacing
	return f


static func draw_city(ci: CanvasItem, p: Vector2, scale: float = 1.0) -> void:
	ci.draw_circle(p, 7.0 * scale, Color(PAPER, 0.85))
	ci.draw_circle(p, 5.4 * scale, INK)
	ci.draw_circle(p, 2.6 * scale, PAPER)
	ci.draw_circle(p, 1.2 * scale, INK)


static func draw_town(ci: CanvasItem, p: Vector2, scale: float = 1.0) -> void:
	ci.draw_circle(p, 5.0 * scale, Color(PAPER, 0.85))
	ci.draw_circle(p, 3.4 * scale, INK)


static func draw_village(ci: CanvasItem, p: Vector2, scale: float = 1.0) -> void:
	ci.draw_circle(p, 3.6 * scale, Color(PAPER, 0.85))
	ci.draw_circle(p, 2.3 * scale, INK)
	ci.draw_circle(p, 1.15 * scale, PAPER)


## Radius a settlement symbol occupies (for label placement).
static func symbol_radius(rank: int) -> float:
	match rank:
		WorldKitData.Rank.CITY:
			return 7.0
		WorldKitData.Rank.TOWN:
			return 5.0
	return 3.6


static func draw_settlement(ci: CanvasItem, p: Vector2, rank: int) -> void:
	match rank:
		WorldKitData.Rank.CITY:
			draw_city(ci, p)
		WorldKitData.Rank.TOWN:
			draw_town(ci, p)
		_:
			draw_village(ci, p)


## A dashed polyline whose dash pattern runs continuously along the whole line.
static func draw_dashed_polyline(ci: CanvasItem, pts: PackedVector2Array, color: Color, width: float, dash: float, gap: float) -> void:
	var period: float = dash + gap
	var along: float = 0.0
	for k in range(1, pts.size()):
		var a: Vector2 = pts[k - 1]
		var b: Vector2 = pts[k]
		var seg: float = a.distance_to(b)
		var t: float = 0.0
		while t < seg:
			var phase: float = fmod(along + t, period)
			if phase < dash:
				var run: float = minf(dash - phase, seg - t)
				ci.draw_line(a.lerp(b, t / seg), a.lerp(b, (t + run) / seg), color, width, true)
				t += run
			else:
				t += minf(period - phase, seg - t)
		along += seg


## Chaikin corner cutting: rounds a polyline (ends kept). `values` (optional) is smoothed the same way.
static func chaikin(pts: PackedVector2Array, iterations: int, values := PackedFloat32Array()) -> Array:
	var p: PackedVector2Array = pts
	var v: PackedFloat32Array = values
	for it in iterations:
		if p.size() < 3:
			break
		var q := PackedVector2Array()
		var w := PackedFloat32Array()
		q.append(p[0])
		if not v.is_empty():
			w.append(v[0])
		for k in range(p.size() - 1):
			q.append(p[k].lerp(p[k + 1], 0.25))
			q.append(p[k].lerp(p[k + 1], 0.75))
			if not v.is_empty():
				w.append(lerpf(v[k], v[k + 1], 0.25))
				w.append(lerpf(v[k], v[k + 1], 0.75))
		q.append(p[p.size() - 1])
		if not v.is_empty():
			w.append(v[v.size() - 1])
		p = q
		v = w
	return [p, v]
