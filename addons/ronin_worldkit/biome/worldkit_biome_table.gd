@tool
class_name WorldKitBiomeTable
extends Resource
## A Whittaker-style biome table: water kinds plus LAND boxes in (temperature, precipitation, elevation)
## space. For land, the first LAND biome (in array order) whose box contains the cell wins.
##
## Classification uses an exact lookup table: every bound used by any LAND box is collected into three sorted
## threshold lists, each cell of their product is classified once, and a cell is looked up with three binary
## searches. Call `build_lookup()` after editing the table at runtime (the biome stage does it for you).

## Ocean shallower than this is SHALLOW_SEA, deeper is DEEP_OCEAN.
@export_range(10.0, 2000.0, 1.0, "suffix:m") var shelf_depth_m: float = 180.0
@export var biomes: Array[WorldKitBiome] = []

var _t := PackedFloat64Array()
var _p := PackedFloat64Array()
var _e := PackedFloat64Array()
var _lut := PackedByteArray()
var _kind_index: Dictionary = {}
var _fallback: int = 0


## The built-in table (Whittaker diagram bounds, mean annual °C and mm/yr).
static func create_default() -> WorldKitBiomeTable:
	var t := WorldKitBiomeTable.new()
	var list: Array[WorldKitBiome] = [
		WorldKitBiome.make(&"deep_ocean", "Deep ocean", WorldKitBiome.Kind.DEEP_OCEAN, Color("93abb8")).values(0.0, 0.0, 0.0),
		WorldKitBiome.make(&"shallow_sea", "Shallow sea", WorldKitBiome.Kind.SHALLOW_SEA, Color("b7cacf")).values(0.0, 0.0, 0.0),
		WorldKitBiome.make(&"lake", "Lake", WorldKitBiome.Kind.LAKE, Color("a5c3cf")).values(0.0, 0.0, 0.0),
		WorldKitBiome.make(&"salt_flat", "Salt flat", WorldKitBiome.Kind.SALT_FLAT, Color("e7dfd2")).values(0.0, 0.0, 0.05),
		WorldKitBiome.make(&"ice", "Ice sheet", WorldKitBiome.Kind.LAND, Color("f1f2ee")).box(-1000.0, -9.0, -1.0, 1.0e9).values(0.0, 0.0, 0.0),
		WorldKitBiome.make(&"bare_rock", "Bare rock", WorldKitBiome.Kind.LAND, Color("a59d91")).box(-1000.0, 1000.0, -1.0, 1.0e9, 3400.0, 1.0e6).values(0.0, 0.0, 0.05),
		WorldKitBiome.make(&"tundra", "Tundra", WorldKitBiome.Kind.LAND, Color("b8b79c")).box(-9.0, -2.0, -1.0, 1.0e9).values(0.1, 0.05, 0.15),
		WorldKitBiome.make(&"boreal_forest", "Boreal forest", WorldKitBiome.Kind.LAND, Color("5f7556")).box(-2.0, 5.0, 350.0, 1.0e9).values(0.35, 0.9, 0.45),
		WorldKitBiome.make(&"cold_steppe", "Cold steppe", WorldKitBiome.Kind.LAND, Color("c5bf96")).box(-2.0, 5.0, -1.0, 350.0).values(0.4, 0.05, 0.45),
		WorldKitBiome.make(&"temperate_desert", "Temperate desert", WorldKitBiome.Kind.LAND, Color("d9caa3")).box(5.0, 18.0, -1.0, 250.0).values(0.15, 0.0, 0.25),
		WorldKitBiome.make(&"temperate_grassland", "Temperate grassland", WorldKitBiome.Kind.LAND, Color("c3c78b")).box(5.0, 18.0, 250.0, 550.0).values(0.85, 0.1, 0.85),
		WorldKitBiome.make(&"woodland", "Woodland and shrubland", WorldKitBiome.Kind.LAND, Color("a4ae75")).box(5.0, 18.0, 550.0, 1000.0).values(0.7, 0.45, 0.85),
		WorldKitBiome.make(&"temperate_forest", "Temperate seasonal forest", WorldKitBiome.Kind.LAND, Color("71905c")).box(5.0, 18.0, 1000.0, 2200.0).values(0.75, 0.9, 0.8),
		WorldKitBiome.make(&"temperate_rainforest", "Temperate rainforest", WorldKitBiome.Kind.LAND, Color("4f7458")).box(5.0, 18.0, 2200.0, 1.0e9).values(0.55, 1.0, 0.55),
		WorldKitBiome.make(&"hot_desert", "Subtropical desert", WorldKitBiome.Kind.LAND, Color("e2cf9f")).box(18.0, 1000.0, -1.0, 400.0).values(0.08, 0.0, 0.15),
		WorldKitBiome.make(&"savanna", "Savanna", WorldKitBiome.Kind.LAND, Color("cdbd76")).box(18.0, 1000.0, 400.0, 1300.0).values(0.55, 0.2, 0.65),
		WorldKitBiome.make(&"tropical_seasonal_forest", "Tropical seasonal forest", WorldKitBiome.Kind.LAND, Color("8a9f58")).box(18.0, 1000.0, 1300.0, 2600.0).values(0.6, 0.75, 0.6),
		WorldKitBiome.make(&"tropical_rainforest", "Tropical rainforest", WorldKitBiome.Kind.LAND, Color("4b6e46")).box(18.0, 1000.0, 2600.0, 1.0e9).values(0.4, 1.0, 0.4),
	]
	for i in list.size():
		list[i].tile_atlas_coords = Vector2i(i, 0)
	t.biomes = list
	return t


## Problems that would make classification ambiguous or impossible (empty = valid).
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if biomes.is_empty():
		errors.append("the table has no biomes")
	if biomes.size() > 255:
		errors.append("at most 255 biomes fit in the byte layer")
	var seen: Dictionary = {}
	var land: int = 0
	for b in biomes:
		if b == null:
			errors.append("null entry")
			continue
		if b.kind == WorldKitBiome.Kind.LAND:
			land += 1
			if b.min_temp_c >= b.max_temp_c or b.min_precip_mm >= b.max_precip_mm or b.min_elevation_m >= b.max_elevation_m:
				errors.append("%s has an empty climate box" % b.key)
		elif seen.has(b.kind):
			errors.append("more than one biome of kind %d" % b.kind)
		seen[b.kind] = true
	if land == 0:
		errors.append("no LAND biome")
	for kind: int in [WorldKitBiome.Kind.DEEP_OCEAN, WorldKitBiome.Kind.SHALLOW_SEA, WorldKitBiome.Kind.LAKE, WorldKitBiome.Kind.SALT_FLAT]:
		if not seen.has(kind):
			errors.append("missing a biome of kind %d" % kind)
	return errors


## Index of the biome of a water kind (or the fallback when the table lacks it).
func kind_index(kind: WorldKitBiome.Kind) -> int:
	return int(_kind_index.get(kind, _fallback))


## Builds the exact lookup table. Must be called before `classify_land`.
func build_lookup() -> void:
	_kind_index.clear()
	_fallback = -1
	var t_set: Dictionary = {}
	var p_set: Dictionary = {}
	var e_set: Dictionary = {}
	for i in biomes.size():
		var b: WorldKitBiome = biomes[i]
		if b == null:
			continue
		if b.kind != WorldKitBiome.Kind.LAND:
			if not _kind_index.has(b.kind):
				_kind_index[b.kind] = i
			continue
		if _fallback < 0:
			_fallback = i
		t_set[b.min_temp_c] = true
		t_set[b.max_temp_c] = true
		p_set[b.min_precip_mm] = true
		p_set[b.max_precip_mm] = true
		e_set[b.min_elevation_m] = true
		e_set[b.max_elevation_m] = true
	_fallback = maxi(_fallback, 0)
	_t = _sorted(t_set)
	_p = _sorted(p_set)
	_e = _sorted(e_set)
	var nt: int = _t.size() + 1
	var np: int = _p.size() + 1
	var ne: int = _e.size() + 1
	_lut.resize(nt * np * ne)
	for ti in nt:
		var tv: float = _rep(_t, ti)
		for pi in np:
			var pv: float = _rep(_p, pi)
			for ei in ne:
				var ev: float = _rep(_e, ei)
				_lut[(ti * np + pi) * ne + ei] = _first_land(tv, pv, ev)


## Biome index for a land cell, by lookup (exactly the first LAND box containing the point).
func classify_land(temp_c: float, precip_mm: float, elevation_m: float) -> int:
	var ti: int = _t.bsearch(temp_c, false)
	var pi: int = _p.bsearch(precip_mm, false)
	var ei: int = _e.bsearch(elevation_m, false)
	return _lut[(ti * (_p.size() + 1) + pi) * (_e.size() + 1) + ei]


## Biome index for a land cell by scanning the rules (slow reference used by the tests).
func classify_land_bruteforce(temp_c: float, precip_mm: float, elevation_m: float) -> int:
	return _first_land(temp_c, precip_mm, elevation_m)


## Number of interval cells in the lookup table (for diagnostics).
func lookup_size() -> int:
	return _lut.size()


## Index of a biome by key, or -1.
func find_key(key: StringName) -> int:
	for i in biomes.size():
		if biomes[i] != null and biomes[i].key == key:
			return i
	return -1


func _first_land(temp_c: float, precip_mm: float, elevation_m: float) -> int:
	for i in biomes.size():
		var b: WorldKitBiome = biomes[i]
		if b != null and b.kind == WorldKitBiome.Kind.LAND and b.contains(temp_c, precip_mm, elevation_m):
			return i
	return _fallback


static func _sorted(values_set: Dictionary) -> PackedFloat64Array:
	var a := PackedFloat64Array()
	for k: Variant in values_set.keys():
		a.append(float(k))
	a.sort()
	return a


## A representative value of interval k: thresholds[k - 1] (inclusive lower bound), or below the first one.
static func _rep(thresholds: PackedFloat64Array, k: int) -> float:
	if k == 0:
		return thresholds[0] - 1.0 if not thresholds.is_empty() else 0.0
	return thresholds[k - 1]
