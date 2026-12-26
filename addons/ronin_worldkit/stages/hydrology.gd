@tool
class_name WorldKitHydrology
extends RefCounted
## Hydrology: priority-flood depression filling and routing, discharge with a lake water balance,
## Strahler stream order and river polylines.
##
## Routing uses Priority-Flood (Barnes, Lehman and Mulla 2014) with an epsilon gradient over a bucket queue:
## heights are quantised into BUCKETS levels held as linked lists in two packed int arrays, so a push or pop
## costs O(1) and allocates nothing. Every pushed cell is raised to at least its parent's filled height plus
## epsilon, so each land cell has a strictly lower receiver and drains to the ocean, the map edge or a lake,
## whatever the order inside a bucket. The pop order is a topological order (receivers before donors).
## A bucket is popped last in, first out, so inside one bucket a cell can pass a slightly higher surface to
## its neighbours than an exact Priority-Flood would. tests/measure_fill.gd compares the two: on four worlds
## the filled surface was at most 0.09 m higher (never lower), and 0 or 1 cell changed between wet and dry.

const BUCKETS: int = 65536
## Minimum rise of the filled surface per cell across flats and depressions (metres).
const EPSILON_M: float = 0.01


## Result of `route()`.
class Route:
	extends RefCounted
	## Depression-filled surface (metres).
	var filled := PackedFloat32Array()
	## Steepest-descent receiver on the filled surface; -1 for ocean cells and off-map outlets.
	var receiver := PackedInt32Array()
	## Land cells in pop order: every receiver appears before its donors.
	var order := PackedInt32Array()


## Fills depressions and routes every land cell to a strictly lower neighbour.
## Ocean cells (`ocean[i] == 1`) are base level 0 m; land cells on the map border may drain off the map.
static func route(elev: PackedFloat32Array, ocean: PackedByteArray, w: int, h: int, cell_m: float, epsilon_m: float = EPSILON_M) -> Route:
	var n: int = w * h
	var filled := PackedFloat32Array()
	filled.resize(n)
	var receiver := PackedInt32Array()
	receiver.resize(n)
	receiver.fill(-1)
	var state := PackedByteArray()
	state.resize(n)
	var order := PackedInt32Array()
	order.resize(n)
	var order_len: int = 0
	var head := PackedInt32Array()
	head.resize(BUCKETS)
	head.fill(-1)
	var nxt := PackedInt32Array()
	nxt.resize(n)

	var lo: float = 0.0
	var hi: float = 1.0
	for i in n:
		if ocean[i] == 0:
			var e: float = elev[i]
			if e < lo:
				lo = e
			if e > hi:
				hi = e
	hi += 1.0
	var scale: float = float(BUCKETS - 1) / (hi - lo)
	var diag: float = cell_m * WorldKitGridOps.SQRT2
	var off_x := PackedInt32Array([1, -1, 0, 0, 1, -1, 1, -1])
	var off_y := PackedInt32Array([0, 0, 1, -1, 1, 1, -1, -1])
	var off_d := PackedFloat32Array([cell_m, cell_m, cell_m, cell_m, diag, diag, diag, diag])

	# Seeds: every ocean cell at sea level, every land cell on the border at its own height.
	# (Seeding only coast-adjacent sea cells was measured: same output, no speed gain.)
	var sea_bucket: int = clampi(int((0.0 - lo) * scale), 0, BUCKETS - 1)
	for y in h:
		for x in w:
			var i: int = y * w + x
			if ocean[i] == 1:
				filled[i] = 0.0
				state[i] = 1
				nxt[i] = head[sea_bucket]
				head[sea_bucket] = i
			elif x == 0 or y == 0 or x == w - 1 or y == h - 1:
				var e: float = elev[i]
				filled[i] = e
				state[i] = 1
				var b: int = clampi(int((e - lo) * scale), 0, BUCKETS - 1)
				nxt[i] = head[b]
				head[b] = i

	var offs := PackedInt32Array([1, -1, w, -w, w + 1, w - 1, -w + 1, -w - 1])
	var inv_d := PackedFloat32Array()
	for k in 8:
		inv_d.append(1.0 / off_d[k])
	var cur: int = 0
	while true:
		while cur < BUCKETS and head[cur] < 0:
			cur += 1
		if cur >= BUCKETS:
			break
		var c: int = head[cur]
		head[cur] = nxt[c]
		state[c] = 2
		var fc: float = filled[c]
		var cx: int = c % w
		var cy: int = c / w
		var land: bool = ocean[c] == 0
		var best: int = -1
		var best_slope: float = 0.0
		if cx > 0 and cy > 0 and cx < w - 1 and cy < h - 1:
			# Interior cell: no bounds checks (same neighbour order as the border path below).
			for k in 8:
				var j: int = c + offs[k]
				var s: int = state[j]
				if s == 0:
					state[j] = 1
					var e: float = elev[j]
					var f: float = e if e > fc else fc + epsilon_m
					filled[j] = f
					var b: int = int((f - lo) * scale)
					if b < cur:
						b = cur
					elif b >= BUCKETS:
						b = BUCKETS - 1
					nxt[j] = head[b]
					head[b] = j
				elif s == 2 and land:
					var sl: float = (fc - filled[j]) * inv_d[k]
					if sl > best_slope:
						best_slope = sl
						best = j
		else:
			for k in 8:
				var nx: int = cx + off_x[k]
				var ny: int = cy + off_y[k]
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var j: int = ny * w + nx
				var s: int = state[j]
				if s == 0:
					state[j] = 1
					var e: float = elev[j]
					var f: float = e if e > fc else fc + epsilon_m
					filled[j] = f
					var b: int = int((f - lo) * scale)
					if b < cur:
						b = cur
					elif b >= BUCKETS:
						b = BUCKETS - 1
					nxt[j] = head[b]
					head[b] = j
				elif s == 2 and land:
					var sl: float = (fc - filled[j]) * inv_d[k]
					if sl > best_slope:
						best_slope = sl
						best = j
		if land:
			receiver[c] = best
			order[order_len] = c
			order_len += 1
	order.resize(order_len)
	var r := Route.new()
	r.filled = filled
	r.receiver = receiver
	r.order = order
	return r


## Runs the hydrology stage: routing, lakes, discharge (needs the climate layers), rivers and the water layer.
static func run(world: WorldKitData) -> void:
	var w: int = world.width
	var h: int = world.height
	var cell_m: float = world.cell_km * 1000.0
	var r := route(world.elevation, world.ocean, w, h, cell_m)
	world.filled = r.filled
	world.receiver = r.receiver
	world.drainage_order = r.order
	_find_lakes(world)
	_accumulate(world)
	_lake_centers(world)
	_water_layer(world)
	_strahler(world)
	_trace_rivers(world)
	_name_features(world)


## Runoff in m³/s of one land cell from the Budyko curve (actual evaporation from P and PET).
static func cell_runoff_m3s(precip_mm: float, pet_mm: float, cell_area_m2: float) -> float:
	if precip_mm <= 0.0:
		return 0.0
	var phi: float = maxf(pet_mm, 0.0) / precip_mm
	var evap_ratio: float = 0.0
	if phi > 0.0:
		evap_ratio = sqrt(phi * tanh(1.0 / phi) * (1.0 - exp(-phi)))
	var runoff_mm: float = precip_mm * maxf(1.0 - evap_ratio, 0.0)
	return runoff_mm * 0.001 * cell_area_m2 / WorldKitData.SECONDS_PER_YEAR


## Depressions of a filled surface (see `find_depressions`).
class Depressions:
	extends RefCounted
	## Depression label per cell (1..count), 0 outside depressions.
	var label := PackedInt32Array()
	## Cells per depression, index = label (entry 0 unused).
	var sizes := PackedInt32Array()
	## Spill level of each depression in metres: the lowest filled height among the cells around it.
	var level := PackedFloat32Array()
	## Depth of the deepest cell below the spill level, metres.
	var depth := PackedFloat32Array()
	## Cells below the spill level (the water surface if the depression is full).
	var wet := PackedInt32Array()

	func count() -> int:
		return sizes.size() - 1


## Finds the depressions of a routed surface: 8-connected land cells that the filling raised above the
## terrain. A depression's water level is its spill height, the lowest filled height among the cells around
## it, so a flat that the epsilon gradient tilted holds no water and only cells strictly below the spill
## height count as wet. Shared by the lake search and by the sediment infill of erosion.
static func find_depressions(elev: PackedFloat32Array, ocean: PackedByteArray, filled: PackedFloat32Array, w: int, h: int) -> Depressions:
	var n: int = w * h
	var mask := PackedByteArray()
	mask.resize(n)
	var raised: float = EPSILON_M * 0.5
	for i in n:
		if ocean[i] == 0 and filled[i] - elev[i] > raised:
			mask[i] = 1
	var sizes := PackedInt32Array()
	var label: PackedInt32Array = WorldKitGridOps.label_components(mask, w, h, true, sizes)
	var count: int = sizes.size() - 1
	var level := PackedFloat32Array()
	level.resize(count + 1)
	level.fill(1.0e30)
	for i in n:
		var c: int = label[i]
		if c == 0:
			continue
		var x: int = i % w
		var y: int = i / w
		for ny in range(maxi(y - 1, 0), mini(y + 2, h)):
			for nx in range(maxi(x - 1, 0), mini(x + 2, w)):
				var j: int = ny * w + nx
				if label[j] == 0 and filled[j] < level[c]:
					level[c] = filled[j]
	var depth := PackedFloat32Array()
	depth.resize(count + 1)
	var wet := PackedInt32Array()
	wet.resize(count + 1)
	for i in n:
		var c: int = label[i]
		if c > 0 and elev[i] < level[c]:
			wet[c] += 1
			depth[c] = maxf(depth[c], level[c] - elev[i])
	var d := Depressions.new()
	d.label = label
	d.sizes = sizes
	d.level = level
	d.depth = depth
	d.wet = wet
	return d


## True when depression `c` holds a lake: at least `min_depth_m` deep below its spill level, with at least
## `min_area_km2` of water surface.
static func is_lake(dep: Depressions, c: int, min_depth_m: float, min_area_km2: float, cell_area_km2: float) -> bool:
	return dep.depth[c] >= min_depth_m and dep.wet[c] > 0 and float(dep.wet[c]) * cell_area_km2 >= min_area_km2


static func _find_lakes(world: WorldKitData) -> void:
	var p: WorldKitParams = world.params
	var n: int = world.cell_count()
	var elev: PackedFloat32Array = world.elevation
	var dep: Depressions = find_depressions(elev, world.ocean, world.filled, world.width, world.height)
	var cell_area_km2: float = world.cell_km * world.cell_km
	var count: int = dep.count()
	var lake_of := PackedInt32Array()
	lake_of.resize(count + 1)
	lake_of.fill(-1)
	world.lakes.clear()
	for c in range(1, count + 1):
		if is_lake(dep, c, p.lake_min_depth_m, p.lake_min_area_km2, cell_area_km2):
			var lake := WorldKitData.Lake.new()
			lake.id = world.lakes.size()
			lake.level_m = dep.level[c]
			lake_of[c] = lake.id
			world.lakes.append(lake)
	var label: PackedInt32Array = dep.label
	var level: PackedFloat32Array = dep.level
	var lake_id := PackedInt32Array()
	lake_id.resize(n)
	for i in n:
		var c: int = label[i]
		if c == 0:
			continue
		var l: int = lake_of[c]
		if l >= 0 and elev[i] < level[c]:
			lake_id[i] = l + 1
			world.lakes[l].cells.append(i)
	for lake in world.lakes:
		lake.area_km2 = float(lake.cells.size()) * cell_area_km2
	world.lake_id = lake_id


## Label anchor of each lake: the water cell nearest the centroid (a centroid can fall on land for curved
## lakes). A fully dried closed lake is anchored on its dry bed.
static func _lake_centers(world: WorldKitData) -> void:
	for lake in world.lakes:
		var cells: PackedInt32Array = lake.cells if not lake.cells.is_empty() else lake.dry_cells
		if cells.is_empty():
			continue
		var sum := Vector2.ZERO
		for i in cells:
			sum += world.cell_center(i)
		var centroid: Vector2 = sum / float(cells.size())
		var best: int = cells[0]
		var best_d: float = INF
		for i in cells:
			var dd: float = world.cell_center(i).distance_squared_to(centroid)
			if dd < best_d:
				best_d = dd
				best = i
		lake.center = world.cell_center(best)


static func _accumulate(world: WorldKitData) -> void:
	var p: WorldKitParams = world.params
	var n: int = world.cell_count()
	var cell_area_m2: float = world.cell_km * world.cell_km * 1.0e6
	var precip: PackedFloat32Array = world.precipitation
	var pet: PackedFloat32Array = world.pet
	var lake_id: PackedInt32Array = world.lake_id
	var ocean: PackedByteArray = world.ocean
	var receiver: PackedInt32Array = world.receiver
	var order: PackedInt32Array = world.drainage_order
	var to_m3s: float = 0.001 * cell_area_m2 / WorldKitData.SECONDS_PER_YEAR
	var q := PackedFloat32Array()
	q.resize(n)
	for i in n:
		if ocean[i] == 1:
			continue
		if lake_id[i] > 0:
			q[i] = precip[i] * to_m3s
		else:
			q[i] = cell_runoff_m3s(precip[i], pet[i], cell_area_m2)
	# Potential evaporation of each full lake (open water evaporates at about the potential rate).
	var evap_left := PackedFloat32Array()
	evap_left.resize(world.lakes.size())
	for lake in world.lakes:
		var e: float = 0.0
		for i in lake.cells:
			e += pet[i] * to_m3s
		e *= p.evaporation_scale
		lake.evaporation_m3s = e
		evap_left[lake.id] = e
	for k in range(order.size() - 1, -1, -1):
		var c: int = order[k]
		var qc: float = q[c]
		var r: int = receiver[c]
		var lc: int = lake_id[c]
		if lc > 0 and (r < 0 or lake_id[r] != lc):
			var lake: WorldKitData.Lake = world.lakes[lc - 1]
			lake.inflow_m3s += qc
			var take: float = minf(qc, evap_left[lc - 1])
			evap_left[lc - 1] -= take
			qc -= take
			lake.outflow_m3s += qc
			if lake.outlet < 0:
				lake.outlet = c
		q[c] = qc
		if r >= 0 and ocean[r] == 0:
			q[r] += qc
	world.discharge = q
	# Closed lakes: no outflow. The lake shrinks to the area whose evaporation equals the inflow; the rest of
	# the basin floor becomes a dry salt flat.
	var elev: PackedFloat32Array = world.elevation
	for lake in world.lakes:
		if lake.outflow_m3s > 1.0e-6:
			lake.evaporation_m3s = lake.inflow_m3s - lake.outflow_m3s
			continue
		lake.closed = true
		lake.outflow_m3s = 0.0
		var lo: float = INF
		for i in lake.cells:
			lo = minf(lo, elev[i])
		var keys := PackedInt64Array()
		for i in lake.cells:
			keys.append((int((elev[i] - lo) * 100.0) << 24) | i)
		keys.sort()
		var budget: float = lake.inflow_m3s
		var wet := PackedInt32Array()
		var dry := PackedInt32Array()
		var used: float = 0.0
		for key in keys:
			var i: int = int(key & 0xFFFFFF)
			if used < budget:
				used += pet[i] * to_m3s * p.evaporation_scale
				wet.append(i)
			else:
				dry.append(i)
		wet.sort()
		dry.sort()
		lake.evaporation_m3s = minf(used, lake.inflow_m3s)
		for i in dry:
			lake_id[i] = -(lake.id + 1)
		lake.cells = wet
		lake.dry_cells = dry
		lake.area_km2 = float(wet.size()) * world.cell_km * world.cell_km
		if not wet.is_empty():
			var top: float = -INF
			for i in wet:
				top = maxf(top, elev[i])
			lake.level_m = top
	world.lake_id = lake_id


## The water class of every cell. The dry bed of a closed lake (lake_id < 0) is never a river: its cells
## still route, on the filled surface, toward the spill point that the shrunken lake no longer reaches, so
## their accumulated discharge is flow in transit to the lake, not a channel. Rivers that reach a salt flat
## end there (mouth SINK).
static func _water_layer(world: WorldKitData) -> void:
	var p: WorldKitParams = world.params
	var n: int = world.cell_count()
	var water := PackedByteArray()
	water.resize(n)
	var thr: float = p.river_threshold_m3s
	for i in n:
		if world.ocean[i] == 1:
			water[i] = WorldKitData.Water.OCEAN
		elif world.lake_id[i] > 0:
			water[i] = WorldKitData.Water.LAKE
		elif world.lake_id[i] == 0 and world.discharge[i] >= thr:
			water[i] = WorldKitData.Water.RIVER
	world.water = water


static func _strahler(world: WorldKitData) -> void:
	var n: int = world.cell_count()
	var water: PackedByteArray = world.water
	var receiver: PackedInt32Array = world.receiver
	var order: PackedInt32Array = world.drainage_order
	var strahler := PackedByteArray()
	strahler.resize(n)
	var maxd := PackedByteArray()
	maxd.resize(n)
	var cnt := PackedByteArray()
	cnt.resize(n)
	var river: int = WorldKitData.Water.RIVER
	for k in range(order.size() - 1, -1, -1):
		var c: int = order[k]
		if water[c] != river:
			continue
		var o: int = 1
		if maxd[c] > 0:
			o = maxd[c] + (1 if cnt[c] >= 2 else 0)
		o = mini(o, 255)
		strahler[c] = o
		var r: int = receiver[c]
		if r >= 0 and water[r] == river:
			if o > maxd[r]:
				maxd[r] = o
				cnt[r] = 1
			elif o == maxd[r]:
				cnt[r] = mini(cnt[r] + 1, 255)
	world.strahler = strahler


static func _trace_rivers(world: WorldKitData) -> void:
	var w: int = world.width
	var n: int = w * world.height
	var water: PackedByteArray = world.water
	var receiver: PackedInt32Array = world.receiver
	var order: PackedInt32Array = world.drainage_order
	var q: PackedFloat32Array = world.discharge
	var river: int = WorldKitData.Water.RIVER
	var first_donor := PackedInt32Array()
	first_donor.resize(n)
	first_donor.fill(-1)
	var next_sib := PackedInt32Array()
	next_sib.resize(n)
	next_sib.fill(-1)
	var mouths := PackedInt32Array()
	for c in order:
		if water[c] != river:
			continue
		var r: int = receiver[c]
		if r >= 0 and water[r] == river:
			next_sib[c] = first_donor[r]
			first_donor[r] = c
		else:
			mouths.append(c)
	world.rivers.clear()
	var stack := PackedInt32Array()
	for mouth in mouths:
		stack.append(mouth)
		stack.append(-1)
		while not stack.is_empty():
			var junction: int = stack[stack.size() - 1]
			var start: int = stack[stack.size() - 2]
			stack.resize(stack.size() - 2)
			var cells := PackedInt32Array()
			var cur: int = start
			while cur >= 0:
				cells.append(cur)
				var best: int = -1
				var best_q: float = -1.0
				var d: int = first_donor[cur]
				while d >= 0:
					if q[d] > best_q:
						best_q = q[d]
						best = d
					d = next_sib[d]
				d = first_donor[cur]
				while d >= 0:
					if d != best:
						stack.append(d)
						stack.append(cur)
					d = next_sib[d]
				cur = best
			cells.reverse()
			var rv := WorldKitData.River.new()
			rv.cells = cells
			var top_order: int = 0
			for c in cells:
				rv.points.append(world.cell_center(c))
				rv.discharge.append(q[c])
				top_order = maxi(top_order, world.strahler[c])
			rv.strahler = maxi(top_order, 1)
			if junction >= 0:
				rv.mouth = WorldKitData.Mouth.CONFLUENCE
				rv.points.append(world.cell_center(junction))
				rv.discharge.append(q[junction])
			else:
				var end: int = receiver[cells[cells.size() - 1]]
				if end < 0:
					rv.mouth = WorldKitData.Mouth.EDGE
				elif world.ocean[end] == 1:
					rv.mouth = WorldKitData.Mouth.OCEAN
				elif world.lake_id[end] > 0:
					rv.mouth = WorldKitData.Mouth.LAKE
				else:
					rv.mouth = WorldKitData.Mouth.SINK
				if end >= 0:
					rv.points.append(world.cell_center(end))
					rv.discharge.append(q[cells[cells.size() - 1]])
			var length: float = 0.0
			for k in range(1, rv.points.size()):
				length += rv.points[k].distance_to(rv.points[k - 1])
			rv.length_km = length * world.cell_km
			world.rivers.append(rv)


## Names the largest main-stem rivers and every lake with the world's tongue.
static func _name_features(world: WorldKitData) -> void:
	var rng: RandomNumberGenerator = WorldKitSeed.rng_for(world.params.world_seed, WorldKitSeed.SALT_NAMES + 1)
	var tongue: WorldKitNames.Tongue = WorldKitNames.tongue_for(world.params.world_seed)
	var used: Dictionary = {world.name: true}
	var keys := PackedInt64Array()
	for i in world.rivers.size():
		var rv: WorldKitData.River = world.rivers[i]
		if rv.mouth == WorldKitData.Mouth.CONFLUENCE:
			continue
		var mouth_q: float = rv.discharge[rv.discharge.size() - 1]
		keys.append(_name_key(mouth_q, i))
	keys.sort()
	var named: int = 0
	for k in range(keys.size() - 1, -1, -1):
		if named >= 10:
			break
		var rv: WorldKitData.River = world.rivers[_river_of(keys[k])]
		rv.name = WorldKitNames.unique(tongue, rng, used)
		named += 1
	for lake in world.lakes:
		lake.name = WorldKitNames.unique(tongue, rng, used)


# Sort key of a river for naming: its mouth discharge in hundredths of m³/s (at most 1e9, 30 bits) above
# the river's index. The index takes 24 bits, enough for any river of a grid WorldKitParams accepts
# (MAX_CELLS = 2^24 cells). Until 0.2.0 it took 20 bits, so past 1,048,575 rivers an index ran into the
# discharge bits and the wrong river got a name. The order is (discharge, index) either way, so worlds
# below that size name the same rivers.
const _NAME_KEY_RIVER_BITS: int = 24


static func _name_key(mouth_q: float, river: int) -> int:
	return (int(clampf(mouth_q, 0.0, 1.0e7) * 100.0) << _NAME_KEY_RIVER_BITS) | river


static func _river_of(key: int) -> int:
	return key & ((1 << _NAME_KEY_RIVER_BITS) - 1)
