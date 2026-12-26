extends SceneTree
## Measures how far the bucket-queue Priority-Flood of WorldKitHydrology.route() is from an exact one.
##
##   godot --headless --path . -s res://tests/measure_fill.gd
##
## route() keeps 65,536 height buckets and pops a bucket last in, first out, so inside one bucket a cell
## can be popped before a lower one and pass a slightly higher surface to its neighbours. Here the same
## elevation and ocean mask go through route() and through a reference that pops cells in exact order of
## their filled height (a binary heap, ties first in, first out), with the same epsilon and the same
## float32 storage. The report gives, over land cells, how much higher (or lower) the bucket surface is,
## and how much of that changes the water: cells whose depth of standing water (filled - elevation)
## crosses 1 cm, the lake test of WorldKitHydrology._find_lakes uses a depth above epsilon.
## Added in wave 3 (the 0.1.0 review noted the bound of one bucket but did not measure it).

const CASES: Array[Dictionary] = [
	{"seed": 1234, "width": 160, "height": 120, "shape": WorldKitParams.Shape.CONTINENTS},
	{"seed": 77, "width": 128, "height": 128, "shape": WorldKitParams.Shape.ISLAND},
	{"seed": 2026, "width": 144, "height": 96, "shape": WorldKitParams.Shape.ARCHIPELAGO},
	{"seed": 7, "width": 512, "height": 384, "shape": WorldKitParams.Shape.CONTINENTS},
]


func _initialize() -> void:
	print("Priority-Flood: bucket queue (route) against exact order | Godot %s" % Engine.get_version_info().get("string", "?"))
	print("world | land cells | bucket width (m) | cells differing | max higher (m) | max lower (m) | mean |diff| (m) | wet/dry flips at 1 cm")
	for c in CASES:
		var p := WorldKitParams.new()
		p.world_seed = c["seed"]
		p.width = c["width"]
		p.height = c["height"]
		p.shape = c["shape"]
		var g := WorldKitGenerator.new()
		g.stop_after = &"hydrology"
		var w: WorldKitData = g.generate(p)
		var cell_m: float = w.cell_km * 1000.0
		var r: WorldKitHydrology.Route = WorldKitHydrology.route(w.elevation, w.ocean, w.width, w.height, cell_m)
		var exact: PackedFloat32Array = exact_fill(w.elevation, w.ocean, w.width, w.height, WorldKitHydrology.EPSILON_M)
		var lo: float = 0.0
		var hi: float = 1.0
		var land: int = 0
		for i in w.cell_count():
			if w.ocean[i] == 0:
				land += 1
				lo = minf(lo, w.elevation[i])
				hi = maxf(hi, w.elevation[i])
		var bucket_m: float = (hi + 1.0 - lo) / float(WorldKitHydrology.BUCKETS - 1)
		var differ: int = 0
		var max_up: float = 0.0
		var max_down: float = 0.0
		var sum: float = 0.0
		var flips: int = 0
		for i in w.cell_count():
			if w.ocean[i] == 1:
				continue
			var d: float = r.filled[i] - exact[i]
			if d != 0.0:
				differ += 1
				sum += absf(d)
			if d > max_up:
				max_up = d
			if -d > max_down:
				max_down = -d
			var wet_b: bool = r.filled[i] - w.elevation[i] > 0.01
			var wet_e: bool = exact[i] - w.elevation[i] > 0.01
			if wet_b != wet_e:
				flips += 1
		print("seed %d %dx%d | %d | %.4f | %d | %.4f | %.4f | %.6f | %d" % [c["seed"], w.width, w.height, land, bucket_m,
			differ, max_up, max_down, sum / maxf(float(land), 1.0), flips])
	quit(0)


## Priority-Flood with epsilon (Barnes, Lehman and Mulla 2014), cells popped in exact order of their filled
## height: the reference the bucket queue approximates. Same seeds, neighbours and float32 storage as
## WorldKitHydrology.route().
static func exact_fill(elev: PackedFloat32Array, ocean: PackedByteArray, w: int, h: int, epsilon_m: float) -> PackedFloat32Array:
	var n: int = w * h
	var filled := PackedFloat32Array()
	filled.resize(n)
	var state := PackedByteArray()
	state.resize(n)
	var heap_h := PackedFloat64Array()
	var heap_k := PackedInt64Array()  # insertion counter << 24 | cell (ties: first in, first out)
	var counter: int = 0
	for y in h:
		for x in w:
			var i: int = y * w + x
			if ocean[i] == 1:
				filled[i] = 0.0
			elif x == 0 or y == 0 or x == w - 1 or y == h - 1:
				filled[i] = elev[i]
			else:
				continue
			state[i] = 1
			_push(heap_h, heap_k, filled[i], (counter << 24) | i)
			counter += 1
	while heap_h.size() > 0:
		var c: int = _pop(heap_h, heap_k) & 0xFFFFFF
		var fc: float = filled[c]
		var cx: int = c % w
		var cy: int = c / w
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				if dx == 0 and dy == 0:
					continue
				var nx: int = cx + dx
				var ny: int = cy + dy
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var j: int = ny * w + nx
				if state[j] != 0:
					continue
				state[j] = 1
				var e: float = elev[j]
				filled[j] = e if e > fc else fc + epsilon_m
				_push(heap_h, heap_k, filled[j], (counter << 24) | j)
				counter += 1
	return filled


static func _less(hh: PackedFloat64Array, hk: PackedInt64Array, a: int, b: int) -> bool:
	return hh[a] < hh[b] or (hh[a] == hh[b] and hk[a] < hk[b])


static func _push(hh: PackedFloat64Array, hk: PackedInt64Array, value: float, key: int) -> void:
	hh.append(value)
	hk.append(key)
	var i: int = hh.size() - 1
	while i > 0:
		var parent: int = (i - 1) >> 1
		if not _less(hh, hk, i, parent):
			break
		_swap(hh, hk, i, parent)
		i = parent


static func _pop(hh: PackedFloat64Array, hk: PackedInt64Array) -> int:
	var top: int = hk[0]
	var last: int = hh.size() - 1
	hh[0] = hh[last]
	hk[0] = hk[last]
	hh.resize(last)
	hk.resize(last)
	var i: int = 0
	while true:
		var l: int = 2 * i + 1
		if l >= last:
			break
		var m: int = l
		if l + 1 < last and _less(hh, hk, l + 1, l):
			m = l + 1
		if not _less(hh, hk, m, i):
			break
		_swap(hh, hk, i, m)
		i = m
	return top


static func _swap(hh: PackedFloat64Array, hk: PackedInt64Array, a: int, b: int) -> void:
	var th: float = hh[a]
	hh[a] = hh[b]
	hh[b] = th
	var tk: int = hk[a]
	hk[a] = hk[b]
	hk[b] = tk
