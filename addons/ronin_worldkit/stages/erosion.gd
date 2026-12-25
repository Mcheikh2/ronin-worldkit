@tool
class_name WorldKitErosion
extends RefCounted
## Erosion: fluvial incision by the stream-power law, then thermal (talus) relaxation.
##
## Fluvial: dh/dt = -K A^m S^n with m = 0.5, n = 1, solved with the implicit scheme of Braun and Willett
## (2013). Each iteration routes water with priority-flood (so every cell has a receiver), accumulates the
## drainage area A in km², then walks cells downstream-first and sets
##     h_new = (h + F h_new[receiver]) / (1 + F),   F = strength * sqrt(A) / distance_km
## which is one O(N) pass and stable for any strength. Erosion only lowers terrain (no deposition); inside
## depressions it works on the filled surface, so lakes keep their beds.
##
## Sediment infill: depressions too small or shallow to hold a lake (by the hydrology params) are filled.
##
## Thermal: material moves from a cell to its lowest neighbour while the drop exceeds the talus slope
## (tan(talus_angle) times the distance). With large cells (several km) real slopes rarely exceed it, so
## the pass matters mainly for fine grids of small regions.


static func run(world: WorldKitData) -> void:
	var p: WorldKitParams = world.params
	if p.erosion_iterations > 0 and p.erosion_strength > 0.0:
		for it in p.erosion_iterations:
			fluvial_step(world, p.erosion_strength)
	if p.thermal_iterations > 0:
		for it in p.thermal_iterations:
			if thermal_step(world, p.talus_angle_deg) == 0:
				break
	fill_small_depressions(world, p.lake_min_depth_m, p.lake_min_area_km2)
	world.slope = WorldKitGridOps.slope(world.elevation, world.width, world.height, world.cell_km * 1000.0)


## Sediment infill: every depression shallower than `min_depth_m` or smaller than `min_area_km2` is raised to
## its epsilon-filled surface, so only depressions that can hold a real lake remain. Noise terrain has many
## tiny pits that would otherwise become specks of lake or salt. Returns the number of cells raised.
static func fill_small_depressions(world: WorldKitData, min_depth_m: float, min_area_km2: float) -> int:
	var w: int = world.width
	var h: int = world.height
	var n: int = w * h
	var elev: PackedFloat32Array = world.elevation
	var r: WorldKitHydrology.Route = WorldKitHydrology.route(elev, world.ocean, w, h, world.cell_km * 1000.0)
	var filled: PackedFloat32Array = r.filled
	var mask := PackedByteArray()
	mask.resize(n)
	var raised: float = WorldKitHydrology.EPSILON_M * 0.5
	for i in n:
		if world.ocean[i] == 0 and filled[i] - elev[i] > raised:
			mask[i] = 1
	var sizes := PackedInt32Array()
	var comp: PackedInt32Array = WorldKitGridOps.label_components(mask, w, h, true, sizes)
	var ncomp: int = sizes.size() - 1
	var depth := PackedFloat32Array()
	depth.resize(ncomp + 1)
	for i in n:
		var c: int = comp[i]
		if c > 0:
			depth[c] = maxf(depth[c], filled[i] - elev[i])
	var cell_area: float = world.cell_km * world.cell_km
	var fill := PackedByteArray()
	fill.resize(ncomp + 1)
	for c in range(1, ncomp + 1):
		if depth[c] < min_depth_m or float(sizes[c]) * cell_area < min_area_km2:
			fill[c] = 1
	var count: int = 0
	for i in n:
		var c: int = comp[i]
		if c > 0 and fill[c] == 1:
			elev[i] = filled[i]
			count += 1
	return count


## One implicit stream-power iteration. Returns the total volume removed in km³ (for diagnostics).
static func fluvial_step(world: WorldKitData, strength: float) -> float:
	var w: int = world.width
	var h: int = world.height
	var n: int = w * h
	var cell_km: float = world.cell_km
	var elev: PackedFloat32Array = world.elevation
	var ocean: PackedByteArray = world.ocean
	var r: WorldKitHydrology.Route = WorldKitHydrology.route(elev, ocean, w, h, cell_km * 1000.0)
	var order: PackedInt32Array = r.order
	var rec: PackedInt32Array = r.receiver
	var filled: PackedFloat32Array = r.filled
	var cell_area: float = cell_km * cell_km
	var area := PackedFloat32Array()
	area.resize(n)
	area.fill(cell_area)
	for k in range(order.size() - 1, -1, -1):
		var c: int = order[k]
		var rc: int = rec[c]
		if rc >= 0 and ocean[rc] == 0:
			area[rc] += area[c]
	var hnew: PackedFloat32Array = filled.duplicate()
	var diag_km: float = cell_km * WorldKitGridOps.SQRT2
	var removed_m: float = 0.0
	for k in order.size():
		var c: int = order[k]
		var rc: int = rec[c]
		if rc < 0:
			continue
		var base: float = 0.0 if ocean[rc] == 1 else hnew[rc]
		var dist: float = cell_km if (rc % w == c % w or rc / w == c / w) else diag_km
		var f: float = strength * sqrt(area[c]) / dist
		var hn: float = (filled[c] + f * base) / (1.0 + f)
		hnew[c] = hn
		if hn < elev[c]:
			removed_m += elev[c] - hn
			elev[c] = hn
	return removed_m * 0.001 * cell_area


## One thermal relaxation pass (Jacobi: all moves computed from the same heights). Returns cells moved.
static func thermal_step(world: WorldKitData, talus_angle_deg: float) -> int:
	var w: int = world.width
	var h: int = world.height
	var n: int = w * h
	var elev: PackedFloat32Array = world.elevation
	var ocean: PackedByteArray = world.ocean
	var cell_m: float = world.cell_km * 1000.0
	var talus: float = tan(deg_to_rad(talus_angle_deg)) * cell_m
	var talus_diag: float = talus * WorldKitGridOps.SQRT2
	var delta := PackedFloat32Array()
	delta.resize(n)
	var moved: int = 0
	var offs := PackedInt32Array([1, -1, w, -w, w + 1, w - 1, -w + 1, -w - 1])
	for y in range(1, h - 1):
		var row: int = y * w
		for x in range(1, w - 1):
			var i: int = row + x
			if ocean[i] == 1:
				continue
			var hi: float = elev[i]
			var best: int = -1
			var best_excess: float = 0.0
			for k in 8:
				var j: int = i + offs[k]
				var excess: float = hi - elev[j] - (talus if k < 4 else talus_diag)
				if excess > best_excess:
					best_excess = excess
					best = j
			if best >= 0:
				var amount: float = best_excess * 0.25
				delta[i] -= amount
				# Material sliding into the sea is lost: ocean depths stay as generated.
				if ocean[best] == 0:
					delta[best] += amount
				moved += 1
	if moved > 0:
		for i in n:
			if delta[i] != 0.0:
				elev[i] += delta[i]
	return moved
