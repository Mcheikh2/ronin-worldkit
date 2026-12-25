@tool
class_name WorldKitResources
extends RefCounted
## Resources: geology-aware density layers (0..1) and discrete deposits.
##
## * ore    - metal veins in uplifted, rugged mountain belts
## * gold   - rare lodes in the belts, plus placer gold in rivers that leave mountain catchments
## * stone  - quarry rock on steep ground
## * timber - forest biomes with enough rain
## * fish   - shallow cold shelves near coasts, lakes and large rivers
## * salt   - dry beds and waters of closed lakes, arid hot coasts
## * fertility (world.fertility) - biome soil, moisture and flatness, with a floodplain bonus along rivers

const LAYER_KINDS: Array[StringName] = [&"ore", &"gold", &"stone", &"timber", &"fish", &"salt"]
## Kinds that also get discrete deposit sites, with their minimum value and deposits per spacing² of land.
const DEPOSIT_RULES: Dictionary = {
	&"ore": [0.35, 0.35],
	&"gold": [0.3, 0.12],
	&"stone": [0.4, 0.22],
	&"salt": [0.3, 0.25],
	&"fish": [0.55, 0.2],
}


## Runs the resource stage: writes fertility, the six resource_layers and the deposits list.
static func run(world: WorldKitData) -> void:
	var p: WorldKitParams = world.params
	var w: int = world.width
	var h: int = world.height
	var n: int = w * h
	var cell_km: float = world.cell_km
	var ab: float = p.resource_abundance
	var table: WorldKitBiomeTable = world.biome_table
	var longest: float = float(maxi(w, h))

	var vein := FastNoiseLite.new()
	vein.seed = WorldKitSeed.noise_seed(p.world_seed, WorldKitSeed.SALT_RESOURCES)
	vein.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	vein.frequency = 1.0
	vein.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	vein.fractal_octaves = 3
	var lode := FastNoiseLite.new()
	lode.seed = WorldKitSeed.noise_seed(p.world_seed, WorldKitSeed.SALT_RESOURCES + 1)
	lode.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	lode.frequency = 1.0
	lode.fractal_octaves = 2
	var rock := FastNoiseLite.new()
	rock.seed = WorldKitSeed.noise_seed(p.world_seed, WorldKitSeed.SALT_RESOURCES + 2)
	rock.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	rock.frequency = 1.0
	rock.fractal_octaves = 2

	var elev: PackedFloat32Array = world.elevation
	var ocean: PackedByteArray = world.ocean
	var lake_id: PackedInt32Array = world.lake_id
	var water: PackedByteArray = world.water
	var slope: PackedFloat32Array = world.slope
	var uplift: PackedFloat32Array = world.uplift
	var temp: PackedFloat32Array = world.temperature
	var precip: PackedFloat32Array = world.precipitation
	var moisture: PackedFloat32Array = world.moisture
	var coast: PackedFloat32Array = world.coast_distance
	var q: PackedFloat32Array = world.discharge
	var biome: PackedByteArray = world.biome

	# Distance to running or standing fresh water, in km (floodplains).
	var river_mask := PackedByteArray()
	river_mask.resize(n)
	for i in n:
		if water[i] == WorldKitData.Water.RIVER:
			river_mask[i] = 1
	var d_river: PackedFloat32Array = WorldKitGridOps.distance_to(river_mask, w, h, longest)

	# Mean uplift of each cell's upstream catchment (placer gold comes down from the mountains).
	var acc_u := PackedFloat32Array()
	acc_u.resize(n)
	var acc_a := PackedFloat32Array()
	acc_a.resize(n)
	for i in n:
		if ocean[i] == 0:
			acc_u[i] = uplift[i]
			acc_a[i] = 1.0
	var order: PackedInt32Array = world.drainage_order
	var receiver: PackedInt32Array = world.receiver
	for k in range(order.size() - 1, -1, -1):
		var c: int = order[k]
		var r: int = receiver[c]
		if r >= 0 and ocean[r] == 0:
			acc_u[r] += acc_u[c]
			acc_a[r] += acc_a[c]

	var ore := PackedFloat32Array()
	ore.resize(n)
	var gold := PackedFloat32Array()
	gold.resize(n)
	var stone := PackedFloat32Array()
	stone.resize(n)
	var timber := PackedFloat32Array()
	timber.resize(n)
	var fish := PackedFloat32Array()
	fish.resize(n)
	var salt := PackedFloat32Array()
	salt.resize(n)
	var fert := PackedFloat32Array()
	fert.resize(n)
	var thr: float = p.river_threshold_m3s
	var log_thr: float = log(thr)
	var freq: float = 9.0 * p.feature_scale
	for y in h:
		var v: float = (float(y) + 0.5) / longest
		for x in w:
			var i: int = y * w + x
			var u: float = (float(x) + 0.5) / longest
			if ocean[i] == 1:
				var depth: float = -elev[i]
				var shelf: float = 1.0 - smoothstep(60.0, 600.0, depth)
				var near: float = exp(-absf(coast[i]) * cell_km / 80.0)
				var cold: float = 1.15 - 0.45 * smoothstep(8.0, 26.0, temp[i])
				fish[i] = clampf(ab * shelf * (0.4 + 0.6 * near) * cold, 0.0, 1.0)
				continue
			var lid: int = lake_id[i]
			if lid > 0:
				var closed: bool = world.lakes[lid - 1].closed
				fish[i] = clampf(ab * (0.15 if closed else 0.55), 0.0, 1.0)
				salt[i] = clampf(ab * 0.6, 0.0, 1.0) if closed else 0.0
				continue
			var b: WorldKitBiome = table.biomes[biome[i]]
			var sl: float = slope[i]
			var flat: float = 1.0 - smoothstep(0.02, 0.12, sl)
			var up: float = smoothstep(0.15, 0.65, uplift[i])
			if lid < 0:
				salt[i] = clampf(ab, 0.0, 1.0)
			elif coast[i] > 0.0 and coast[i] <= 1.5 and moisture[i] < 0.22 and temp[i] > 16.0:
				salt[i] = clampf(ab * 0.45, 0.0, 1.0)
			var rugged: float = smoothstep(0.01, 0.08, sl)
			var vn: float = vein.get_noise_2d(u * freq, v * freq) * 0.5 + 0.5
			ore[i] = clampf(ab * up * (0.35 + 0.65 * rugged) * clampf((vn - 0.5) * 2.5, 0.0, 1.0), 0.0, 1.0)
			var ln: float = lode.get_noise_2d(u * freq * 0.7 + 50.0, v * freq * 0.7) * 0.5 + 0.5
			var lode_v: float = up * clampf((ln - 0.66) * 4.0, 0.0, 1.0) * 0.8
			var placer: float = 0.0
			if water[i] == WorldKitData.Water.RIVER:
				placer = smoothstep(0.2, 0.5, acc_u[i] / acc_a[i]) * (1.0 - smoothstep(0.005, 0.03, sl)) * 0.9
				fish[i] = clampf(ab * 0.35 * smoothstep(log_thr, log_thr + 3.0, log(maxf(q[i], 1.0e-6))), 0.0, 1.0)
			gold[i] = clampf(ab * maxf(lode_v, placer), 0.0, 1.0)
			var rk: float = rock.get_noise_2d(u * freq * 0.5 - 20.0, v * freq * 0.5 + 9.0) * 0.5 + 0.5
			stone[i] = clampf(ab * smoothstep(0.03, 0.15, sl) * (0.5 + 0.5 * up) * (0.6 + 0.4 * rk), 0.0, 1.0)
			timber[i] = clampf(ab * b.timber * smoothstep(250.0, 900.0, precip[i]), 0.0, 1.0)
			if lid < 0:
				fert[i] = 0.0
				continue
			var wet: float = smoothstep(0.2, 0.55, moisture[i])
			var flood: float = exp(-d_river[i] * cell_km / 12.0) * flat
			var f: float = b.fertility * (0.55 + 0.45 * wet) * (0.35 + 0.65 * flat)
			f += 0.45 * flood * (0.3 + 0.7 * clampf(b.habitability * 2.0, 0.0, 1.0)) * (1.0 if b.habitability > 0.0 else 0.0)
			fert[i] = clampf(f, 0.0, 1.0)

	world.fertility = fert
	world.resource_layers = {&"ore": ore, &"gold": gold, &"stone": stone, &"timber": timber, &"fish": fish, &"salt": salt}
	_place_deposits(world)


static func _place_deposits(world: WorldKitData) -> void:
	var p: WorldKitParams = world.params
	var w: int = world.width
	var h: int = world.height
	var n: int = w * h
	world.deposits.clear()
	var land_cells: int = 0
	for i in n:
		if world.ocean[i] == 0:
			land_cells += 1
	var land_km2: float = float(land_cells) * world.cell_km * world.cell_km
	var spacing_cells: float = p.deposit_spacing_km / world.cell_km
	var unit_km2: float = p.deposit_spacing_km * p.deposit_spacing_km
	for kind: StringName in DEPOSIT_RULES.keys():
		var rule: Array = DEPOSIT_RULES[kind]
		var min_value: float = rule[0]
		var per_unit: float = rule[1]
		var layer: PackedFloat32Array = world.resource_layers[kind]
		var keys := PackedInt64Array()
		for i in n:
			var value: float = layer[i]
			if value >= min_value:
				keys.append(WorldKitGridOps.score_key(value, i))
		keys.sort()
		var max_count: int = maxi(1, int(round(land_km2 / unit_km2 * per_unit * p.resource_abundance)))
		var picked: PackedInt32Array = WorldKitGridOps.pick_spaced(keys, w, h, spacing_cells, max_count)
		for cell in picked:
			var d := WorldKitData.Deposit.new()
			d.kind = kind
			d.cell = cell
			d.position = world.cell_center(cell)
			d.richness = layer[cell]
			world.deposits.append(d)
