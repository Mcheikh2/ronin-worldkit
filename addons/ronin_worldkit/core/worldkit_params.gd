@tool
class_name WorldKitParams
extends Resource
## Every setting of one world. The same params (seed included) always give a byte-identical WorldKitData.
##
## The physical extent is fixed by `map_width_km`; `width` and `height` only set the resolution, so a small
## preview and a large bake of the same params describe the same continents.

enum Shape {
	## Several land masses from low-frequency noise.
	CONTINENTS,
	## One central island.
	ISLAND,
	## Many small islands.
	ARCHIPELAGO,
}

enum WindMode {
	## Trade winds, westerlies and polar easterlies by latitude, with Hadley-cell wet and dry belts.
	ZONAL,
	## One prevailing wind everywhere, blowing from `wind_from_deg`.
	FIXED,
}

@export_group("World")
## Master seed. Every stage derives its own seed from it.
@export var world_seed: int = 1
## Columns of the grid.
@export_range(16, 2048, 1) var width: int = 512
## Rows of the grid.
@export_range(16, 2048, 1) var height: int = 512
## Physical width of the map. The cell size is map_width_km / width.
@export_range(10.0, 20000.0, 1.0, "suffix:km") var map_width_km: float = 2400.0

@export_group("Terrain")
@export var shape: Shape = Shape.CONTINENTS
## Fraction of cells above sea level (the sea level is found by quantile).
@export_range(0.05, 0.95, 0.01) var land_fraction: float = 0.42
## Higher values give smaller, more numerous land masses.
@export_range(0.25, 4.0, 0.05) var feature_scale: float = 1.0
@export_range(1, 10) var noise_octaves: int = 7
## Domain warp amplitude: bends coastlines and ranges.
@export_range(0.0, 2.0, 0.01) var warp_strength: float = 0.55
## How strongly the map border is pushed under the sea (0 = land may run off the edge).
@export_range(0.0, 1.0, 0.01) var edge_falloff: float = 0.55
## Height of the ridged mountain belts.
@export_range(0.0, 2.0, 0.01) var mountain_strength: float = 0.85
## Highest land elevation.
@export_range(100.0, 9000.0, 10.0, "suffix:m") var max_elevation_m: float = 4200.0
## Deepest ocean.
@export_range(100.0, 11000.0, 10.0, "suffix:m") var ocean_depth_m: float = 4800.0
## Exponent applied to land heights: above 1 widens lowlands and sharpens peaks.
@export_range(0.5, 3.0, 0.05) var elevation_curve: float = 1.45

@export_group("Erosion")
## Stream-power iterations (each one routes water and incises valleys).
@export_range(0, 32) var erosion_iterations: int = 5
## Dimensionless incision strength per iteration.
@export_range(0.0, 1.0, 0.005) var erosion_strength: float = 0.05
## Thermal relaxation iterations (only slopes steeper than the talus angle move).
@export_range(0, 32) var thermal_iterations: int = 3
@export_range(5.0, 60.0, 0.5, "suffix:°") var talus_angle_deg: float = 33.0

@export_group("Climate")
## Latitude of the top row (positive = north).
@export_range(-90.0, 90.0, 0.5, "suffix:°") var latitude_north_deg: float = 60.0
## Latitude of the bottom row.
@export_range(-90.0, 90.0, 0.5, "suffix:°") var latitude_south_deg: float = 24.0
## Sea-level mean annual temperature at the equator.
@export_range(-10.0, 40.0, 0.5, "suffix:°C") var equator_temp_c: float = 27.0
## Sea-level mean annual temperature at the poles.
@export_range(-60.0, 10.0, 0.5, "suffix:°C") var pole_temp_c: float = -24.0
## Temperature drop per kilometre of elevation.
@export_range(0.0, 12.0, 0.1, "suffix:°C/km") var lapse_rate_c_per_km: float = 6.5
@export var wind_mode: WindMode = WindMode.ZONAL
## FIXED mode: the direction the wind comes from (meteorological: 270 = from the west).
@export_range(0.0, 360.0, 1.0, "suffix:°") var wind_from_deg: float = 270.0
## Multiplies all precipitation.
@export_range(0.1, 3.0, 0.05) var rainfall_scale: float = 1.0
## Extra rain where air is forced up slopes (rain shadows deepen with it).
@export_range(0.0, 3.0, 0.05) var orographic_strength: float = 1.0

@export_group("Hydrology")
## Discharge above which a cell is drawn as a river.
@export_range(0.1, 5000.0, 0.1, "suffix:m³/s") var river_threshold_m3s: float = 40.0
## A depression becomes a lake only if it is at least this deep below its spill level ...
@export_range(0.5, 500.0, 0.5, "suffix:m") var lake_min_depth_m: float = 6.0
## ... and its water surface (cells below the spill level) is at least this large. Smaller depressions are
## filled with sediment by the erosion stage.
@export_range(0.0, 100000.0, 1.0, "suffix:km²") var lake_min_area_km2: float = 120.0
## Multiplies lake evaporation (higher = more closed salt lakes).
@export_range(0.0, 3.0, 0.05) var evaporation_scale: float = 1.0

@export_group("Biomes")
## Whittaker-style table. Leave empty for the built-in table.
@export var biome_table: WorldKitBiomeTable

@export_group("Resources")
## Multiplies every resource density.
@export_range(0.0, 3.0, 0.05) var resource_abundance: float = 1.0
## Minimum distance between two deposits of the same kind.
@export_range(1.0, 2000.0, 1.0, "suffix:km") var deposit_spacing_km: float = 90.0

@export_group("Settlements")
@export_range(0, 400) var settlement_count: int = 36
## The best sites become cities ...
@export_range(0, 100) var city_count: int = 4
## ... the next ones towns, the rest villages.
@export_range(0, 200) var town_count: int = 12
## Minimum distance between two settlements (Poisson-disc spacing).
@export_range(1.0, 2000.0, 1.0, "suffix:km") var settlement_spacing_km: float = 110.0
@export_range(0.0, 3.0, 0.05) var weight_water: float = 1.0
@export_range(0.0, 3.0, 0.05) var weight_fertility: float = 1.0
@export_range(0.0, 3.0, 0.05) var weight_coast: float = 0.6
@export_range(0.0, 3.0, 0.05) var weight_defense: float = 0.35
@export_range(0.0, 3.0, 0.05) var weight_resources: float = 0.4
## No settlement within this many cells of the map's edge, so a map drawn to its frame shows every town
## whole. 0 (the default) places them anywhere, exactly as WorldKit 0.1.0 did: existing worlds keep their
## settlements, roads and hashes. Added in 0.2.0.
@export_range(0, 64) var settlement_edge_cells: int = 0

@export_group("Roads")
@export var roads_enabled: bool = true
## A shortcut road is added when the network route is this many times longer than the straight line.
@export_range(1.0, 4.0, 0.05) var road_detour_factor: float = 1.7
## Cost of climbing: higher values make roads follow valleys.
@export_range(0.0, 100.0, 0.5) var road_slope_cost: float = 30.0
## Extra cost of a river crossing (a bridge or ford).
@export_range(0.0, 100.0, 0.5) var road_river_cost: float = 8.0


## Largest grid the generator accepts (4096 x 4096): cell indices are packed into 24-bit fields of sort keys.
const MAX_CELLS: int = 1 << 24
## Most settlements the generator accepts: settlement indices are packed into 16-bit fields by the roads stage.
const MAX_SETTLEMENTS: int = 65535


## Size of one cell in kilometres.
func cell_km() -> float:
	return map_width_km / float(width)


## Problems that make these params impossible to generate (empty = valid). The inspector ranges prevent them,
## but code or a `.tres` file can set any value; `WorldKitGenerator` refuses params that fail this check.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if width < 1 or height < 1:
		errors.append("width and height must be at least 1 (got %d x %d)" % [width, height])
	elif width > MAX_CELLS or height > MAX_CELLS or width * height > MAX_CELLS:  # the first two stop overflow
		errors.append("width * height must be at most %d cells (got %d x %d)" % [MAX_CELLS, width, height])
	if not (map_width_km > 0.0):
		errors.append("map_width_km must be positive (got %s)" % str(map_width_km))
	if settlement_count > MAX_SETTLEMENTS:
		errors.append("settlement_count must be at most %d (got %d)" % [MAX_SETTLEMENTS, settlement_count])
	if settlement_edge_cells < 0:
		errors.append("settlement_edge_cells must be 0 or more (got %d)" % settlement_edge_cells)
	return errors


## A copy at another resolution with the same physical extent (for previews). The copy is fully independent:
## an external biome table (one saved in its own file) is duplicated too.
func duplicate_for_size(new_width: int) -> WorldKitParams:
	var p := duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as WorldKitParams
	var aspect: float = float(height) / float(maxi(width, 1))
	p.width = maxi(new_width, 16)
	p.height = maxi(int(round(float(p.width) * aspect)), 16)
	return p


## The biome table to use: the assigned one, or the built-in default.
func resolved_biome_table() -> WorldKitBiomeTable:
	if biome_table != null and not biome_table.biomes.is_empty():
		return biome_table
	return WorldKitBiomeTable.create_default()
