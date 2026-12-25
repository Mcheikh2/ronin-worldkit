@tool
class_name WorldKitRoads
extends RefCounted
## Roads: a simple road graph between settlements, routed over the terrain.
##
## 1. Candidate links are the Delaunay edges between settlements on the same land mass.
## 2. Trunk roads: the minimum spanning tree of those edges (Kruskal). When a settlement of another land mass
##    splits the Delaunay edges of one land mass, the shortest same-land-mass pairs finish the tree, so every
##    land mass gets one connected network.
## 3. Shortcuts: a greedy spanner adds an edge when the network distance between its ends is more than
##    `road_detour_factor` times the straight line.
## 4. Each link is routed with AStarGrid2D. A cell costs 1.6 plus slope and river-crossing penalties; cells
##    already carrying a road cost 1.0, so later roads merge into earlier ones. Ocean and lakes are solid.


## Runs the road stage: links settlements of the same land mass, routes the links, writes roads and road_mask.
static func run(world: WorldKitData) -> void:
	var p: WorldKitParams = world.params
	var n: int = world.cell_count()
	world.roads.clear()
	var mask := PackedByteArray()
	mask.resize(n)
	world.road_mask = mask
	var count: int = world.settlements.size()
	if not p.roads_enabled or count < 2:
		return
	var links: Array[Vector3i] = plan_links(world)
	if links.is_empty():
		return
	var astar: AStarGrid2D = _make_grid(world)
	var w: int = world.width
	for link in links:
		var a: WorldKitData.Settlement = world.settlements[link.x]
		var b: WorldKitData.Settlement = world.settlements[link.y]
		var path: Array[Vector2i] = astar.get_id_path(world.cell_xy(a.cell), world.cell_xy(b.cell))
		if path.is_empty():
			continue
		var road := WorldKitData.Road.new()
		road.from_index = link.x
		road.to_index = link.y
		road.trunk = link.z == 1
		var length: float = 0.0
		for k in path.size():
			var c: Vector2i = path[k]
			var i: int = c.y * w + c.x
			road.cells.append(i)
			road.points.append(Vector2(float(c.x) + 0.5, float(c.y) + 0.5))
			if k > 0:
				length += Vector2(path[k] - path[k - 1]).length()
			if world.water[i] == WorldKitData.Water.RIVER and (road.bridges.is_empty() or road.bridges[road.bridges.size() - 1] != i):
				road.bridges.append(i)
			if mask[i] == 0:
				mask[i] = 1
				astar.set_point_weight_scale(c, 1.0)
		road.length_km = length * world.cell_km
		world.roads.append(road)


## Links to build as Vector3i(settlement a, settlement b, 1 = trunk / 0 = shortcut): trunk links first, then
## shortcuts, each group ordered by length. Pure function of the settlements (no terrain), exposed for tests
## and tools.
static func plan_links(world: WorldKitData) -> Array[Vector3i]:
	var p: WorldKitParams = world.params
	var count: int = world.settlements.size()
	var pts := PackedVector2Array()
	for s in world.settlements:
		pts.append(s.position)
	var pairs: Dictionary = {}
	var tri: PackedInt32Array = Geometry2D.triangulate_delaunay(pts)
	if tri.is_empty():
		for a in count:
			for b in range(a + 1, count):
				pairs[a * 65536 + b] = true
	else:
		for t in range(0, tri.size(), 3):
			for e in 3:
				var a: int = tri[t + e]
				var b: int = tri[t + (e + 1) % 3]
				pairs[mini(a, b) * 65536 + maxi(a, b)] = true
	var keys := PackedInt64Array()
	for key: int in pairs.keys():
		var a: int = key / 65536
		var b: int = key % 65536
		if world.settlements[a].landmass != world.settlements[b].landmass:
			continue
		var d: float = pts[a].distance_to(pts[b])
		keys.append((int(d * 1000.0) << 32) | (a << 16) | b)
	keys.sort()
	# Kruskal.
	var parent := PackedInt32Array()
	parent.resize(count)
	for i in count:
		parent[i] = i
	var adj: Array[PackedInt32Array] = []
	adj.resize(count)
	for i in count:
		adj[i] = PackedInt32Array()
	var trunk: Array[Vector3i] = []
	var rest := PackedInt64Array()
	for key in keys:
		var a: int = (key >> 16) & 0xFFFF
		var b: int = key & 0xFFFF
		var ra: int = _find(parent, a)
		var rb: int = _find(parent, b)
		if ra != rb:
			parent[ra] = rb
			trunk.append(Vector3i(a, b, 1))
			adj[a].append(b)
			adj[b].append(a)
		else:
			rest.append(key)
	# Join land masses whose Delaunay edges were split by settlements elsewhere (rare: needs islands or
	# peninsulas between them). Kruskal continues over every remaining same-land-mass pair.
	if trunk.size() < count - _landmass_count(world):
		var extra := PackedInt64Array()
		for a in count:
			for b in range(a + 1, count):
				if world.settlements[a].landmass == world.settlements[b].landmass and not pairs.has(a * 65536 + b):
					extra.append((int(pts[a].distance_to(pts[b]) * 1000.0) << 32) | (a << 16) | b)
		extra.sort()
		for key in extra:
			var a: int = (key >> 16) & 0xFFFF
			var b: int = key & 0xFFFF
			var ra: int = _find(parent, a)
			var rb: int = _find(parent, b)
			if ra != rb:
				parent[ra] = rb
				trunk.append(Vector3i(a, b, 1))
				adj[a].append(b)
				adj[b].append(a)
	# Greedy spanner shortcuts.
	var shortcuts: Array[Vector3i] = []
	for key in rest:
		var a: int = (key >> 16) & 0xFFFF
		var b: int = key & 0xFFFF
		var limit: float = p.road_detour_factor * pts[a].distance_to(pts[b])
		if _graph_distance(pts, adj, a, b, limit) > limit:
			shortcuts.append(Vector3i(a, b, 0))
			adj[a].append(b)
			adj[b].append(a)
	trunk.append_array(shortcuts)
	return trunk


static func _landmass_count(world: WorldKitData) -> int:
	var seen: Dictionary = {}
	for s in world.settlements:
		seen[s.landmass] = true
	return seen.size()


static func _find(parent: PackedInt32Array, i: int) -> int:
	var r: int = i
	while parent[r] != r:
		r = parent[r]
	var c: int = i
	while parent[c] != r:
		var nxt: int = parent[c]
		parent[c] = r
		c = nxt
	return r


## Shortest network distance (straight-line edge lengths) by Dijkstra; INF when unreachable or longer than
## `limit` (the search stops there, which keeps the spanner fast on large settlement counts).
static func _graph_distance(pts: PackedVector2Array, adj: Array[PackedInt32Array], from: int, to: int, limit: float = INF) -> float:
	var count: int = pts.size()
	var dist := PackedFloat64Array()
	dist.resize(count)
	dist.fill(INF)
	var done := PackedByteArray()
	done.resize(count)
	dist[from] = 0.0
	for step in count:
		var u: int = -1
		var best: float = INF
		for i in count:
			if done[i] == 0 and dist[i] < best:
				best = dist[i]
				u = i
		if u < 0 or best > limit:
			return INF
		if u == to:
			return best
		done[u] = 1
		for v in adj[u]:
			var nd: float = dist[u] + pts[u].distance_to(pts[v])
			if nd < dist[v]:
				dist[v] = nd
	return dist[to]


static func _make_grid(world: WorldKitData) -> AStarGrid2D:
	var p: WorldKitParams = world.params
	var w: int = world.width
	var h: int = world.height
	var astar := AStarGrid2D.new()
	astar.region = Rect2i(0, 0, w, h)
	astar.cell_size = Vector2.ONE
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	var water: PackedByteArray = world.water
	var slope: PackedFloat32Array = world.slope
	var river: int = WorldKitData.Water.RIVER
	var land: int = WorldKitData.Water.LAND
	for y in h:
		var row: int = y * w
		for x in w:
			var i: int = row + x
			var wt: int = water[i]
			if wt != land and wt != river:
				astar.set_point_solid(Vector2i(x, y), true)
				continue
			var cost: float = 1.6 + p.road_slope_cost * slope[i]
			if wt == river:
				cost += p.road_river_cost
			astar.set_point_weight_scale(Vector2i(x, y), cost)
	return astar
