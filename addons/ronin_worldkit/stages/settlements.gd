@tool
class_name WorldKitSettlements
extends RefCounted
## Settlements: a site score per cell, then greedy best-first placement with a minimum spacing
## (a Poisson-disc constraint), ranks, populations and names.
##
## Score parts (0..1 each), weighted by the params and scaled by the biome's habitability and by slope and
## altitude penalties:
## * water     - closeness to a river or a fresh (open) lake, with a bonus on large rivers
## * fertility - mean soil fertility within about 20 km (the hinterland that feeds the town)
## * coast     - closeness to the open sea (harbours)
## * defense   - prominence over the surroundings on gentle ground (hills, spurs)
## * resources - ore, stone, timber, fish, salt and gold within about 25 km

const HINTERLAND_KM: float = 20.0
const RELIEF_KM: float = 25.0
const RESOURCE_KM: float = 25.0


## Runs the settlement stage: writes site_score and the settlements list, best site first.
static func run(world: WorldKitData) -> void:
	var p: WorldKitParams = world.params
	var w: int = world.width
	var h: int = world.height
	var n: int = w * h
	var cell_km: float = world.cell_km
	var longest: float = float(maxi(w, h))
	var water: PackedByteArray = world.water
	var lake_id: PackedInt32Array = world.lake_id
	var ocean: PackedByteArray = world.ocean
	var elev: PackedFloat32Array = world.elevation
	var slope: PackedFloat32Array = world.slope
	var coast: PackedFloat32Array = world.coast_distance
	var q: PackedFloat32Array = world.discharge

	var fresh := PackedByteArray()
	fresh.resize(n)
	for i in n:
		if water[i] == WorldKitData.Water.RIVER:
			fresh[i] = 1
		elif lake_id[i] > 0 and not world.lakes[lake_id[i] - 1].closed:
			fresh[i] = 1
	var d_fresh: PackedFloat32Array = WorldKitGridOps.distance_to(fresh, w, h, longest)
	var hinter: PackedFloat32Array = WorldKitGridOps.box_blur(world.fertility, w, h, _cells(HINTERLAND_KM, cell_km), 2)
	var relief: PackedFloat32Array = WorldKitGridOps.box_blur(elev, w, h, _cells(RELIEF_KM, cell_km), 1)
	var res_raw := PackedFloat32Array()
	res_raw.resize(n)
	var layers: Dictionary = world.resource_layers
	var ore: PackedFloat32Array = layers[&"ore"]
	var gold: PackedFloat32Array = layers[&"gold"]
	var stone: PackedFloat32Array = layers[&"stone"]
	var timber: PackedFloat32Array = layers[&"timber"]
	var fish: PackedFloat32Array = layers[&"fish"]
	var salt: PackedFloat32Array = layers[&"salt"]
	for i in n:
		res_raw[i] = minf(ore[i] * 0.8 + gold[i] + stone[i] * 0.4 + timber[i] * 0.5 + fish[i] * 0.8 + salt[i] * 0.6, 1.0)
	var res: PackedFloat32Array = WorldKitGridOps.box_blur(res_raw, w, h, _cells(RESOURCE_KM, cell_km), 1)

	var table: WorldKitBiomeTable = world.biome_table
	var biome: PackedByteArray = world.biome
	var ww: float = p.weight_water
	var wf: float = p.weight_fertility
	var wc: float = p.weight_coast
	var wd: float = p.weight_defense
	var wr: float = p.weight_resources
	var norm: float = maxf(ww + wf + wc + wd + wr, 1.0e-6)
	var score := PackedFloat32Array()
	score.resize(n)
	var parts: Array[PackedFloat32Array] = []
	for k in 5:
		var a := PackedFloat32Array()
		a.resize(n)
		parts.append(a)
	var log_thr: float = log(maxf(p.river_threshold_m3s, 1.0e-3))
	for i in n:
		if ocean[i] == 1 or lake_id[i] != 0:
			continue
		var hab: float = table.biomes[biome[i]].habitability
		if hab <= 0.0:
			continue
		var ws: float = exp(-d_fresh[i] * cell_km / 8.0)
		if water[i] == WorldKitData.Water.RIVER:
			ws = minf(ws + 0.2 * smoothstep(log_thr, log_thr + 3.0, log(maxf(q[i], 1.0e-6))), 1.0)
		var fs: float = hinter[i]
		var cs: float = exp(-maxf(coast[i] - 1.0, 0.0) * cell_km / 10.0) if coast[i] > 0.0 else 0.0
		var ds: float = clampf((elev[i] - relief[i]) / 250.0, 0.0, 1.0) * (1.0 - smoothstep(0.08, 0.25, slope[i]))
		var rs: float = res[i]
		var flat: float = 1.0 - smoothstep(0.06, 0.25, slope[i])
		var alt: float = 1.0 - smoothstep(1800.0, 3200.0, elev[i])
		var s: float = sqrt(hab) * flat * alt * (ww * ws + wf * fs + wc * cs + wd * ds + wr * rs) / norm
		score[i] = clampf(s, 0.0, 1.0)
		parts[0][i] = ws
		parts[1][i] = fs
		parts[2][i] = cs
		parts[3][i] = ds
		parts[4][i] = rs
	world.site_score = score

	# Land masses (for roads: no road crosses the sea or a lake). 4-connected, like the road router, which
	# cannot squeeze diagonally between two water cells.
	var dry := PackedByteArray()
	dry.resize(n)
	for i in n:
		if ocean[i] == 0 and lake_id[i] <= 0:
			dry[i] = 1
	var sizes := PackedInt32Array()
	var landmass: PackedInt32Array = WorldKitGridOps.label_components(dry, w, h, false, sizes)

	var keys := PackedInt64Array()
	var edge: int = p.settlement_edge_cells
	for i in n:
		if score[i] > 0.02:
			if edge > 0:
				var x: int = i % w
				var y: int = i / w
				if x < edge or y < edge or x >= w - edge or y >= h - edge:
					continue
			keys.append(WorldKitGridOps.score_key(score[i], i))
	keys.sort()
	var picked: PackedInt32Array = WorldKitGridOps.pick_spaced(keys, w, h, p.settlement_spacing_km / cell_km, p.settlement_count)

	var rng: RandomNumberGenerator = WorldKitSeed.rng_for(p.world_seed, WorldKitSeed.SALT_SETTLEMENTS)
	var tongue: WorldKitNames.Tongue = WorldKitNames.tongue_for(p.world_seed)
	var used: Dictionary = {}
	used[world.name] = true
	for rv in world.rivers:
		if rv.name != "":
			used[rv.name] = true
	for lake in world.lakes:
		used[lake.name] = true
	world.settlements.clear()
	for k in picked.size():
		var cell: int = picked[k]
		var s := WorldKitData.Settlement.new()
		s.cell = cell
		s.position = world.cell_center(cell)
		s.score = score[cell]
		if k < p.city_count:
			s.rank = WorldKitData.Rank.CITY
		elif k < p.city_count + p.town_count:
			s.rank = WorldKitData.Rank.TOWN
		else:
			s.rank = WorldKitData.Rank.VILLAGE
		s.coastal = coast[cell] > 0.0 and coast[cell] <= 1.5
		s.on_river = d_fresh[cell] * cell_km <= cell_km * 1.5
		s.water_score = parts[0][cell]
		s.fertility_score = parts[1][cell]
		s.coast_score = parts[2][cell]
		s.defense_score = parts[3][cell]
		s.resource_score = parts[4][cell]
		s.landmass = landmass[cell]
		s.population = _population(s, rng)
		s.name = WorldKitNames.unique(tongue, rng, used)
		world.settlements.append(s)


static func _population(s: WorldKitData.Settlement, rng: RandomNumberGenerator) -> int:
	var base: float
	match s.rank:
		WorldKitData.Rank.CITY:
			base = 30000.0
		WorldKitData.Rank.TOWN:
			base = 5000.0
		_:
			base = 600.0
	var f: float = (0.5 + s.score) * (0.6 + s.fertility_score) * rng.randf_range(0.75, 1.3)
	return int(round(base * f / 10.0)) * 10


static func _cells(km: float, cell_km: float) -> int:
	return maxi(1, int(round(km / cell_km)))
