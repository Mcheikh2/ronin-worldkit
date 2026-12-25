@tool
class_name WorldKitBiomes
extends RefCounted
## Biomes: water kinds first (deep ocean, shallow sea, lake, dry lake bed), then land by the exact
## lookup table of a WorldKitBiomeTable (first LAND box containing temperature, precipitation, elevation).


## Runs the biome stage: writes world.biome and world.biome_table (the params' table, or the built-in default).
static func run(world: WorldKitData) -> void:
	var table: WorldKitBiomeTable = world.params.resolved_biome_table()
	var errors: PackedStringArray = table.validate()
	if not errors.is_empty():
		push_warning("WorldKit biome table: " + "; ".join(errors))
	# A null entry (the inspector's "Add Element" makes one) is dropped from the world's own copy of the table,
	# so the bakers, the TileMapLayer painter and later stages never meet one. The caller's table is untouched.
	for k in range(table.biomes.size() - 1, -1, -1):
		if table.biomes[k] == null:
			table.biomes.remove_at(k)
	table.build_lookup()
	world.biome_table = table
	var n: int = world.cell_count()
	var biome := PackedByteArray()
	biome.resize(n)
	var deep: int = table.kind_index(WorldKitBiome.Kind.DEEP_OCEAN)
	var shallow: int = table.kind_index(WorldKitBiome.Kind.SHALLOW_SEA)
	var lake: int = table.kind_index(WorldKitBiome.Kind.LAKE)
	var salt: int = table.kind_index(WorldKitBiome.Kind.SALT_FLAT)
	var shelf: float = -table.shelf_depth_m
	var ocean: PackedByteArray = world.ocean
	var lake_id: PackedInt32Array = world.lake_id
	var elev: PackedFloat32Array = world.elevation
	var temp: PackedFloat32Array = world.temperature
	var precip: PackedFloat32Array = world.precipitation
	for i in n:
		if ocean[i] == 1:
			biome[i] = shallow if elev[i] > shelf else deep
		elif lake_id[i] > 0:
			biome[i] = lake
		elif lake_id[i] < 0:
			biome[i] = salt
		else:
			biome[i] = table.classify_land(temp[i], precip[i], elev[i])
	world.biome = biome


## Share of land cells in each biome (key -> fraction), for summaries and tests.
static func land_shares(world: WorldKitData) -> Dictionary:
	var counts := PackedInt32Array()
	counts.resize(world.biome_table.biomes.size())
	var land: int = 0
	for i in world.cell_count():
		if world.ocean[i] == 0:
			counts[world.biome[i]] += 1
			land += 1
	var out: Dictionary = {}
	for k in counts.size():
		if counts[k] > 0:
			out[world.biome_table.biomes[k].key] = float(counts[k]) / float(maxi(land, 1))
	return out
