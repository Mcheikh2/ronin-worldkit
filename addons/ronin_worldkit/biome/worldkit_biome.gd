@tool
class_name WorldKitBiome
extends Resource
## One row of a WorldKitBiomeTable: a box in (temperature, precipitation, elevation) space plus the values
## later stages read (fertility, timber, habitability) and how to draw or tile it.

enum Kind {
	## Classified by the climate box below.
	LAND,
	## Ocean deeper than the table's shelf depth.
	DEEP_OCEAN,
	## Ocean on the continental shelf.
	SHALLOW_SEA,
	## Standing fresh or salt lake water.
	LAKE,
	## Dry bed of a closed lake.
	SALT_FLAT,
}

@export var key: StringName = &""
@export var display_name: String = ""
@export var kind: Kind = Kind.LAND
@export var color: Color = Color.WHITE

@export_group("Climate box (LAND only)")
## Inclusive lower bound, °C mean annual temperature.
@export var min_temp_c: float = -1000.0
## Exclusive upper bound.
@export var max_temp_c: float = 1000.0
## Inclusive lower bound, mm/yr.
@export var min_precip_mm: float = -1.0
## Exclusive upper bound.
@export var max_precip_mm: float = 1.0e9
## Inclusive lower bound, metres.
@export var min_elevation_m: float = -1.0e6
## Exclusive upper bound.
@export var max_elevation_m: float = 1.0e6

@export_group("Values")
## 0..1 soil fertility before water and slope.
@export_range(0.0, 1.0, 0.01) var fertility: float = 0.5
## 0..1 timber density.
@export_range(0.0, 1.0, 0.01) var timber: float = 0.0
## 0..1 how attractive the climate is to settle.
@export_range(0.0, 1.0, 0.01) var habitability: float = 0.5

@export_group("Tiles")
## Atlas coordinates used by WorldKitTilePainter.
@export var tile_atlas_coords: Vector2i = Vector2i.ZERO


## True when a LAND biome's box contains the point (lower bounds inclusive, upper bounds exclusive).
func contains(temp_c: float, precip_mm: float, elevation_m: float) -> bool:
	return temp_c >= min_temp_c and temp_c < max_temp_c \
		and precip_mm >= min_precip_mm and precip_mm < max_precip_mm \
		and elevation_m >= min_elevation_m and elevation_m < max_elevation_m


## A new biome with a key, a display name, a kind and a map colour; finish it with `box()` and `values()`.
static func make(p_key: StringName, p_name: String, p_kind: Kind, p_color: Color) -> WorldKitBiome:
	var b := WorldKitBiome.new()
	b.key = p_key
	b.display_name = p_name
	b.kind = p_kind
	b.color = p_color
	return b


## Builder helper: sets the climate box and values, returns self.
func box(t_min: float, t_max: float, p_min: float, p_max: float, e_min: float = -1.0e6, e_max: float = 1.0e6) -> WorldKitBiome:
	min_temp_c = t_min
	max_temp_c = t_max
	min_precip_mm = p_min
	max_precip_mm = p_max
	min_elevation_m = e_min
	max_elevation_m = e_max
	return self


## Builder helper: sets fertility, timber and habitability, returns self.
func values(p_fertility: float, p_timber: float, p_habitability: float) -> WorldKitBiome:
	fertility = p_fertility
	timber = p_timber
	habitability = p_habitability
	return self
