@tool
class_name WorldKitGridOps
extends RefCounted
## Raster helpers shared by the stages. All grids are row-major packed arrays, index = y * w + x.

const SQRT2: float = 1.4142135623730951


## Distance in cells from every cell to the nearest cell where `mask[i] != 0`, by a two-pass chamfer
## transform (weights 1 and sqrt(2)). Distances are capped at `max_dist`.
static func distance_to(mask: PackedByteArray, w: int, h: int, max_dist: float) -> PackedFloat32Array:
	var n: int = w * h
	var d := PackedFloat32Array()
	d.resize(n)
	for i in n:
		d[i] = 0.0 if mask[i] != 0 else max_dist
	# Forward pass: left, up-left, up, up-right.
	for y in h:
		var row: int = y * w
		for x in w:
			var i: int = row + x
			var v: float = d[i]
			if v == 0.0:
				continue
			if x > 0:
				v = minf(v, d[i - 1] + 1.0)
			if y > 0:
				var up: int = i - w
				v = minf(v, d[up] + 1.0)
				if x > 0:
					v = minf(v, d[up - 1] + SQRT2)
				if x < w - 1:
					v = minf(v, d[up + 1] + SQRT2)
			d[i] = v
	# Backward pass: right, down-right, down, down-left.
	for y in range(h - 1, -1, -1):
		var row: int = y * w
		for x in range(w - 1, -1, -1):
			var i: int = row + x
			var v: float = d[i]
			if v == 0.0:
				continue
			if x < w - 1:
				v = minf(v, d[i + 1] + 1.0)
			if y < h - 1:
				var dn: int = i + w
				v = minf(v, d[dn] + 1.0)
				if x < w - 1:
					v = minf(v, d[dn + 1] + SQRT2)
				if x > 0:
					v = minf(v, d[dn - 1] + SQRT2)
			d[i] = v
	return d


## Separable box blur with clamped edges (the average only counts cells inside the grid).
## `passes` repeated box blurs approach a Gaussian. Returns a new array.
static func box_blur(src: PackedFloat32Array, w: int, h: int, radius: int, passes: int = 1) -> PackedFloat32Array:
	var a: PackedFloat32Array = src.duplicate()
	if radius <= 0:
		return a
	var tmp := PackedFloat32Array()
	tmp.resize(w * h)
	for p in passes:
		# Horizontal.
		for y in h:
			var row: int = y * w
			var sum: float = 0.0
			var count: int = 0
			for x in mini(radius, w - 1) + 1:
				sum += a[row + x]
				count += 1
			for x in w:
				tmp[row + x] = sum / float(count)
				var add_x: int = x + radius + 1
				if add_x < w:
					sum += a[row + add_x]
					count += 1
				var drop_x: int = x - radius
				if drop_x >= 0:
					sum -= a[row + drop_x]
					count -= 1
		# Vertical.
		for x in w:
			var sum: float = 0.0
			var count: int = 0
			for y in mini(radius, h - 1) + 1:
				sum += tmp[y * w + x]
				count += 1
			for y in h:
				a[y * w + x] = sum / float(count)
				var add_y: int = y + radius + 1
				if add_y < h:
					sum += tmp[add_y * w + x]
					count += 1
				var drop_y: int = y - radius
				if drop_y >= 0:
					sum -= tmp[drop_y * w + x]
					count -= 1
	return a


## Labels connected components of cells where `mask[i] != 0`. Returns labels 1..k (0 = background) and
## stores the component sizes in `sizes` (index = label). `eight` selects 8-connectivity.
static func label_components(mask: PackedByteArray, w: int, h: int, eight: bool, sizes: PackedInt32Array) -> PackedInt32Array:
	var n: int = w * h
	var label := PackedInt32Array()
	label.resize(n)
	sizes.resize(1)
	sizes[0] = 0
	var queue := PackedInt32Array()
	queue.resize(n)
	var next_label: int = 0
	for start in n:
		if mask[start] == 0 or label[start] != 0:
			continue
		next_label += 1
		var head: int = 0
		var tail: int = 0
		queue[tail] = start
		tail += 1
		label[start] = next_label
		while head < tail:
			var c: int = queue[head]
			head += 1
			var cx: int = c % w
			var cy: int = c / w
			for dy in range(-1, 2):
				var ny: int = cy + dy
				if ny < 0 or ny >= h:
					continue
				for dx in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					if not eight and dx != 0 and dy != 0:
						continue
					var nx: int = cx + dx
					if nx < 0 or nx >= w:
						continue
					var j: int = ny * w + nx
					if mask[j] != 0 and label[j] == 0:
						label[j] = next_label
						queue[tail] = j
						tail += 1
		sizes.append(tail)
	return label


## Value at quantile q (0..1) of the array (a sorted copy is used; the input is unchanged).
static func quantile(values: PackedFloat32Array, q: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted: PackedFloat32Array = values.duplicate()
	sorted.sort()
	var k: int = clampi(int(floor(q * float(sorted.size() - 1))), 0, sorted.size() - 1)
	return sorted[k]


## Gradient magnitude (rise over run, dimensionless) from central differences; `cell_m` is the cell size in metres.
static func slope(elev: PackedFloat32Array, w: int, h: int, cell_m: float) -> PackedFloat32Array:
	var s := PackedFloat32Array()
	s.resize(w * h)
	for y in h:
		var ym: int = maxi(y - 1, 0)
		var yp: int = mini(y + 1, h - 1)
		var sy: float = float(yp - ym) * cell_m
		for x in w:
			var xm: int = maxi(x - 1, 0)
			var xp: int = mini(x + 1, w - 1)
			var gx: float = (elev[y * w + xp] - elev[y * w + xm]) / (float(xp - xm) * cell_m)
			var gy: float = (elev[yp * w + x] - elev[ym * w + x]) / sy
			s[y * w + x] = sqrt(gx * gx + gy * gy)
	return s


## Greedy best-first selection with a minimum spacing (a Poisson-disc constraint).
## `keys` must be sorted ascending, each key = (quantised value << 24) | cell index, so the best cells are
## at the end. Returns up to `max_count` cell indices, best first, no two closer than `spacing` cells.
static func pick_spaced(keys: PackedInt64Array, w: int, h: int, spacing: float, max_count: int) -> PackedInt32Array:
	var picked := PackedInt32Array()
	if max_count <= 0 or keys.is_empty():
		return picked
	var bucket: float = maxf(spacing, 1.0)
	var gw: int = int(ceil(float(w) / bucket)) + 1
	var gh: int = int(ceil(float(h) / bucket)) + 1
	var grid_head := PackedInt32Array()
	grid_head.resize(gw * gh)
	grid_head.fill(-1)
	var grid_next := PackedInt32Array()
	var spacing2: float = spacing * spacing
	for k in range(keys.size() - 1, -1, -1):
		var cell: int = int(keys[k] & 0xFFFFFF)
		var cx: int = cell % w
		var cy: int = cell / w
		var gx: int = int(float(cx) / bucket)
		var gy: int = int(float(cy) / bucket)
		var ok: bool = true
		for oy in range(maxi(gy - 1, 0), mini(gy + 2, gh)):
			if not ok:
				break
			for ox in range(maxi(gx - 1, 0), mini(gx + 2, gw)):
				var e: int = grid_head[oy * gw + ox]
				while e >= 0:
					var other: int = picked[e]
					var ddx: float = float(other % w - cx)
					var ddy: float = float(other / w - cy)
					if ddx * ddx + ddy * ddy < spacing2:
						ok = false
						break
					e = grid_next[e]
				if not ok:
					break
		if not ok:
			continue
		var slot: int = gy * gw + gx
		grid_next.append(grid_head[slot])
		grid_head[slot] = picked.size()
		picked.append(cell)
		if picked.size() >= max_count:
			break
	return picked


## Packs a 0..1 value and a cell index into a sortable key (value quantised to 2^30 steps).
static func score_key(value: float, cell: int) -> int:
	return (int(clampf(value, 0.0, 1.0) * 1073741823.0) << 24) | cell
