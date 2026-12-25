@tool
class_name WorldKitData
extends RefCounted
## One generated world: packed raster layers, feature lists, per-stage timings and hashes.
##
## Every layer holds `width * height` cells in row-major order (index = y * width + x, row 0 = north).
## Packed arrays are shared by reference in Godot 4: call `duplicate()` before editing a layer you do not own.

## Surface water classes of the `water` layer.
enum Water { LAND = 0, OCEAN = 1, LAKE = 2, RIVER = 3 }
## Settlement ranks.
enum Rank { CITY = 0, TOWN = 1, VILLAGE = 2 }
## Where a river ends.
enum Mouth { OCEAN = 0, LAKE = 1, CONFLUENCE = 2, EDGE = 3, SINK = 4 }

const SECONDS_PER_YEAR: float = 31557600.0

## A lake: a filled depression deep and large enough to hold standing water.
class Lake:
	extends RefCounted
	var id: int = 0
	## Cells under water (row-major indices).
	var cells := PackedInt32Array()
	## Dry bed cells of a closed lake that shrank below its spill level (salt flat).
	var dry_cells := PackedInt32Array()
	## Water surface elevation in metres.
	var level_m: float = 0.0
	var area_km2: float = 0.0
	## True when evaporation consumes all inflow: no outflow, salty water, a dry rim.
	var closed: bool = false
	var inflow_m3s: float = 0.0
	var evaporation_m3s: float = 0.0
	var outflow_m3s: float = 0.0
	## Cell through which the lake spills (or would spill) downstream.
	var outlet: int = -1
	var name: String = ""
	## Label anchor in cell coordinates.
	var center := Vector2.ZERO

	func to_dict() -> Dictionary:
		return {"id": id, "cells": cells, "dry": dry_cells, "level": level_m, "area": area_km2, "closed": closed,
			"in": inflow_m3s, "evap": evaporation_m3s, "out": outflow_m3s, "outlet": outlet, "name": name}

## A river polyline from its source to its mouth.
class River:
	extends RefCounted
	var cells := PackedInt32Array()
	## Cell centres in cell coordinates (x + 0.5, y + 0.5), source first. The last point is the mouth cell.
	var points := PackedVector2Array()
	## Discharge in m³/s at each point.
	var discharge := PackedFloat32Array()
	## Highest Strahler order reached.
	var strahler: int = 1
	var mouth: Mouth = Mouth.OCEAN
	var name: String = ""
	var length_km: float = 0.0

	func to_dict() -> Dictionary:
		return {"cells": cells, "q": discharge, "order": strahler, "mouth": mouth, "name": name, "len": length_km}

## A placed settlement and the parts of its site score.
class Settlement:
	extends RefCounted
	var cell: int = 0
	var position := Vector2.ZERO
	var name: String = ""
	var rank: Rank = Rank.VILLAGE
	var score: float = 0.0
	var population: int = 0
	var coastal: bool = false
	var on_river: bool = false
	var water_score: float = 0.0
	var fertility_score: float = 0.0
	var coast_score: float = 0.0
	var defense_score: float = 0.0
	var resource_score: float = 0.0
	## Index of the land mass the settlement stands on: dry cells joined edge to edge (4-connected), the same
	## connectivity the road router uses, so settlements with equal indices can be joined by road.
	var landmass: int = 0

	func to_dict() -> Dictionary:
		return {"cell": cell, "name": name, "rank": rank, "score": score, "pop": population, "coastal": coastal,
			"river": on_river, "parts": [water_score, fertility_score, coast_score, defense_score, resource_score]}

## A road between two settlements, routed over the terrain.
class Road:
	extends RefCounted
	var from_index: int = 0
	var to_index: int = 0
	var cells := PackedInt32Array()
	var points := PackedVector2Array()
	var length_km: float = 0.0
	## Road cells that cross a river.
	var bridges := PackedInt32Array()
	## True when the link belongs to the minimum spanning tree (trunk), false for a shortcut.
	var trunk: bool = true

	func to_dict() -> Dictionary:
		return {"a": from_index, "b": to_index, "cells": cells, "len": length_km, "bridges": bridges, "trunk": trunk}

## A discrete resource deposit.
class Deposit:
	extends RefCounted
	var kind: StringName = &""
	var cell: int = 0
	var position := Vector2.ZERO
	var richness: float = 0.0

	func to_dict() -> Dictionary:
		return {"kind": kind, "cell": cell, "rich": richness}


## Snapshot of the parameters this world was generated with (a duplicate, safe to keep).
var params: WorldKitParams
var width: int = 0
var height: int = 0
## Size of one cell in kilometres.
var cell_km: float = 1.0
var name: String = ""

# --- terrain ---------------------------------------------------------------------------------------
## Metres relative to sea level.
var elevation := PackedFloat32Array()
## 0..1 mountain-belt intensity written by the heightmap stage (geology input).
var uplift := PackedFloat32Array()
## 1 = open ocean (sea connected to the map edge or large enough to be a sea).
var ocean := PackedByteArray()
## Cells to the coast: positive on land, negative at sea.
var coast_distance := PackedFloat32Array()
## Rise over run (dimensionless), after erosion.
var slope := PackedFloat32Array()

# --- climate ---------------------------------------------------------------------------------------
## Mean annual temperature, °C.
var temperature := PackedFloat32Array()
## Mean annual precipitation, mm/yr.
var precipitation := PackedFloat32Array()
## Potential evapotranspiration, mm/yr.
var pet := PackedFloat32Array()
## P / (P + PET), 0..1.
var moisture := PackedFloat32Array()

# --- hydrology -------------------------------------------------------------------------------------
## Depression-filled surface in metres (the water surface over lakes).
var filled := PackedFloat32Array()
## Downstream neighbour of each land cell; -1 for ocean cells and for cells draining off the map edge.
var receiver := PackedInt32Array()
## Land cells ordered downstream first: a cell's receiver always comes before it.
var drainage_order := PackedInt32Array()
## Discharge in m³/s through each land cell. On lake water and on the dry bed of a closed lake it is the flow
## routed across the basin on the filled surface, not a channel (such cells are never `Water.RIVER`).
var discharge := PackedFloat32Array()
## WorldKitData.Water class per cell.
var water := PackedByteArray()
## Lake index + 1 on lake water, -(index + 1) on the dry bed of a closed lake, 0 elsewhere.
var lake_id := PackedInt32Array()
## Strahler stream order on river cells, 0 elsewhere.
var strahler := PackedByteArray()

# --- biomes, resources, settlements, roads ---------------------------------------------------------
## Index into the biome table.
var biome := PackedByteArray()
## The biome table used (never null after the biome stage).
var biome_table: WorldKitBiomeTable
## Agricultural fertility 0..1.
var fertility := PackedFloat32Array()
## Resource density layers 0..1, keyed by kind (&"ore", &"gold", &"stone", &"timber", &"fish", &"salt").
var resource_layers: Dictionary = {}
## 0..1 settlement suitability.
var site_score := PackedFloat32Array()
## 1 = road.
var road_mask := PackedByteArray()

var lakes: Array[Lake] = []
var rivers: Array[River] = []
var settlements: Array[Settlement] = []
var roads: Array[Road] = []
var deposits: Array[Deposit] = []

## Wall-clock milliseconds per stage, in run order.
var stage_msec: Dictionary = {}
## SHA-256 (hex) of each stage's outputs.
var stage_hashes: Dictionary = {}
## SHA-256 (hex) over all stage hashes: equal hashes mean byte-identical worlds.
var world_hash: String = ""


## Prepares an empty world for `p`. The params are deep-copied, external sub-resources included (Godot 4.5's
## `duplicate(true)` would share a biome table saved in its own file), so later edits do not leak in and
## worlds generated at the same time on different threads never share a biome table's lookup arrays.
func setup(p: WorldKitParams) -> void:
	params = p.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as WorldKitParams
	width = params.width
	height = params.height
	cell_km = params.map_width_km / float(width)


## Number of cells.
func cell_count() -> int:
	return width * height


## Cell index of column x, row y (row-major: y * width + x). No bounds check; see `in_bounds`.
func index(x: int, y: int) -> int:
	return y * width + x


## Column and row of cell index i.
func cell_xy(i: int) -> Vector2i:
	return Vector2i(i % width, i / width)


## Centre of a cell in cell coordinates.
func cell_center(i: int) -> Vector2:
	return Vector2(float(i % width) + 0.5, float(i / width) + 0.5)


## True when column x, row y lies on the grid.
func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < width and y < height


## True for cells that are neither ocean nor lake water.
func is_dry_land(i: int) -> bool:
	return water[i] == Water.LAND or water[i] == Water.RIVER


## Latitude in degrees of a row (row 0 = params.latitude_north_deg).
func latitude_of_row(y: int) -> float:
	var t: float = (float(y) + 0.5) / float(height)
	return lerpf(params.latitude_north_deg, params.latitude_south_deg, t)


## Bilinear sample of a float layer at a position in cell coordinates.
func sample(layer: PackedFloat32Array, pos: Vector2) -> float:
	var fx: float = clampf(pos.x - 0.5, 0.0, float(width - 1))
	var fy: float = clampf(pos.y - 0.5, 0.0, float(height - 1))
	var x0: int = mini(int(fx), width - 2) if width > 1 else 0
	var y0: int = mini(int(fy), height - 2) if height > 1 else 0
	var tx: float = fx - float(x0)
	var ty: float = fy - float(y0)
	var x1: int = mini(x0 + 1, width - 1)
	var y1: int = mini(y0 + 1, height - 1)
	var a: float = lerpf(layer[y0 * width + x0], layer[y0 * width + x1], tx)
	var b: float = lerpf(layer[y1 * width + x0], layer[y1 * width + x1], tx)
	return lerpf(a, b, ty)


## The biome definition of a cell.
func biome_at(i: int) -> WorldKitBiome:
	return biome_table.biomes[biome[i]]


## Names of the raster layers a stage writes, in hash order.
static func stage_layers(stage: StringName) -> PackedStringArray:
	match stage:
		&"heightmap":
			return PackedStringArray(["elevation", "uplift", "ocean", "coast_distance"])
		&"erosion":
			return PackedStringArray(["elevation", "slope"])
		&"climate":
			return PackedStringArray(["temperature", "precipitation", "pet", "moisture"])
		&"hydrology":
			return PackedStringArray(["filled", "receiver", "drainage_order", "discharge", "water", "lake_id", "strahler"])
		&"biomes":
			return PackedStringArray(["biome"])
		&"resources":
			return PackedStringArray(["fertility"])
		&"settlements":
			return PackedStringArray(["site_score"])
		&"roads":
			return PackedStringArray(["road_mask"])
	return PackedStringArray()


## SHA-256 over everything a stage produced: its raster layers, then its feature lists.
func hash_stage(stage: StringName) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes([String(stage), width, height]))
	for layer_name in stage_layers(stage):
		var layer: Variant = get(layer_name)
		ctx.update(_layer_bytes(layer))
	match stage:
		&"hydrology":
			for lake in lakes:
				ctx.update(var_to_bytes(lake.to_dict()))
			for river in rivers:
				ctx.update(var_to_bytes(river.to_dict()))
		&"resources":
			# Sorted as Strings: StringNames sort by their interned address, which differs between processes.
			var kinds := PackedStringArray()
			for kind: Variant in resource_layers.keys():
				kinds.append(String(kind))
			kinds.sort()
			for kind in kinds:
				ctx.update(var_to_bytes(kind))
				ctx.update(_layer_bytes(resource_layers[StringName(kind)]))
			for dep in deposits:
				ctx.update(var_to_bytes(dep.to_dict()))
		&"settlements":
			for s in settlements:
				ctx.update(var_to_bytes(s.to_dict()))
		&"roads":
			for r in roads:
				ctx.update(var_to_bytes(r.to_dict()))
	return ctx.finish().hex_encode()


## Combines the stage hashes (in run order) into `world_hash`.
func finalize_hash() -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for stage: Variant in stage_hashes.keys():
		ctx.update((String(stage) + ":" + String(stage_hashes[stage])).to_utf8_buffer())
	world_hash = ctx.finish().hex_encode()
	return world_hash


static func _layer_bytes(layer: Variant) -> PackedByteArray:
	match typeof(layer):
		TYPE_PACKED_FLOAT32_ARRAY:
			return (layer as PackedFloat32Array).to_byte_array()
		TYPE_PACKED_INT32_ARRAY:
			return (layer as PackedInt32Array).to_byte_array()
		TYPE_PACKED_BYTE_ARRAY:
			return layer as PackedByteArray
	return var_to_bytes(layer)


## A compact summary for logs and the demo.
func summary() -> Dictionary:
	var land: int = 0
	for i in cell_count():
		if ocean[i] == 0:
			land += 1
	var closed: int = 0
	for lake in lakes:
		if lake.closed:
			closed += 1
	return {
		"name": name, "seed": params.world_seed, "size": Vector2i(width, height), "cell_km": cell_km,
		"land_fraction": float(land) / float(maxi(cell_count(), 1)), "lakes": lakes.size(), "closed_lakes": closed,
		"rivers": rivers.size(), "settlements": settlements.size(), "roads": roads.size(), "deposits": deposits.size(),
		"hash": world_hash,
	}
