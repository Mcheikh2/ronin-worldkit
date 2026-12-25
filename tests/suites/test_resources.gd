extends "res://tests/framework/test_suite.gd"
## Resources: every layer is a 0..1 field placed by geology and water, and deposits respect their rules,
## spacing and abundance.

const Fixtures := preload("res://tests/framework/fixtures.gd")


func test_layers_are_complete_and_in_range() -> void:
	var w: WorldKitData = Fixtures.world_default()
	var n: int = w.cell_count()
	check_eq(w.fertility.size(), n, "fertility layer size")
	for kind in WorldKitResources.LAYER_KINDS:
		check(w.resource_layers.has(kind), "layer %s exists" % kind)
		if not w.resource_layers.has(kind):
			continue
		var layer: PackedFloat32Array = w.resource_layers[kind]
		check_eq(layer.size(), n, "layer %s size" % kind)
		var out: int = 0
		for v in layer:
			if is_nan(v) or v < 0.0 or v > 1.0:
				out += 1
		check_eq(out, 0, "values of %s outside 0..1" % kind)


func test_land_resources_stay_on_land_and_fish_in_water() -> void:
	var w: WorldKitData = Fixtures.world_default()
	var L: Dictionary = w.resource_layers
	var land_kinds: Array[StringName] = [&"ore", &"gold", &"stone", &"timber"]
	var at_sea: int = 0
	var fish_on_land: int = 0
	for i in w.cell_count():
		if w.ocean[i] == 1:
			for kind in land_kinds:
				if (L[kind] as PackedFloat32Array)[i] != 0.0:
					at_sea += 1
			if w.fertility[i] != 0.0:
				at_sea += 1
		if w.water[i] == WorldKitData.Water.LAND and (L[&"fish"] as PackedFloat32Array)[i] != 0.0:
			fish_on_land += 1
	check_eq(at_sea, 0, "land resources or fertility at sea")
	check_eq(fish_on_land, 0, "fish on dry land")


func test_geology_places_ore_in_mountain_belts() -> void:
	var w: WorldKitData = Fixtures.world_default()
	var ore: PackedFloat32Array = w.resource_layers[&"ore"]
	var lowland_ore: int = 0
	var belt_cells: int = 0
	var belt_ore: int = 0
	for i in w.cell_count():
		if w.ocean[i] == 1 or w.lake_id[i] > 0:
			continue
		if w.uplift[i] < 0.15 and ore[i] > 0.0:
			lowland_ore += 1
		if w.uplift[i] >= 0.5:
			belt_cells += 1
			if ore[i] > 0.0:
				belt_ore += 1
	check_eq(lowland_ore, 0, "ore outside the uplifted belts")
	check(belt_cells > 0 and belt_ore > 0, "ore occurs in the mountain belts (%d of %d belt cells)" % [belt_ore, belt_cells])


func test_fertility_peaks_in_river_valleys_and_fish_on_shelves() -> void:
	var w: WorldKitData = Fixtures.world_default()
	var river := PackedByteArray()
	river.resize(w.cell_count())
	for i in w.cell_count():
		if w.water[i] == WorldKitData.Water.RIVER:
			river[i] = 1
	var d: PackedFloat32Array = WorldKitGridOps.distance_to(river, w.width, w.height, 1.0e6)
	var near_sum: float = 0.0
	var near_n: int = 0
	var far_sum: float = 0.0
	var far_n: int = 0
	for i in w.cell_count():
		if w.ocean[i] == 1 or w.lake_id[i] != 0 or w.water[i] == WorldKitData.Water.RIVER:
			continue
		if d[i] <= 1.5:
			near_sum += w.fertility[i]
			near_n += 1
		elif d[i] >= 10.0:
			far_sum += w.fertility[i]
			far_n += 1
	check(near_n > 0 and far_n > 0, "cells near and far from rivers exist")
	if near_n > 0 and far_n > 0:
		check(near_sum / near_n > far_sum / far_n + 0.05, "fertility near rivers %.3f > far from rivers %.3f" % [near_sum / near_n, far_sum / far_n])
	var fish: PackedFloat32Array = w.resource_layers[&"fish"]
	var shelf_sum: float = 0.0
	var shelf_n: int = 0
	var deep_sum: float = 0.0
	var deep_n: int = 0
	for i in w.cell_count():
		if w.ocean[i] == 0:
			continue
		if w.elevation[i] > -150.0:
			shelf_sum += fish[i]
			shelf_n += 1
		elif w.elevation[i] < -2000.0:
			deep_sum += fish[i]
			deep_n += 1
	check(shelf_n > 0 and deep_n > 0, "shelf and deep ocean cells exist")
	if shelf_n > 0 and deep_n > 0:
		check(shelf_sum / shelf_n > 5.0 * (deep_sum / deep_n + 0.001), "fish on shelves %.3f vs deep ocean %.3f" % [shelf_sum / shelf_n, deep_sum / deep_n])


func test_deposits_follow_their_rules() -> void:
	var w: WorldKitData = Fixtures.world_default()
	check(w.deposits.size() > 0, "the default world has deposits")
	var spacing: float = w.params.deposit_spacing_km / w.cell_km
	var by_kind: Dictionary = {}
	var bad: int = 0
	for dep in w.deposits:
		check(WorldKitResources.DEPOSIT_RULES.has(dep.kind), "deposit kind %s has a rule" % dep.kind)
		if not WorldKitResources.DEPOSIT_RULES.has(dep.kind):
			continue
		var layer: PackedFloat32Array = w.resource_layers[dep.kind]
		var min_value: float = (WorldKitResources.DEPOSIT_RULES[dep.kind] as Array)[0]
		if dep.richness != layer[dep.cell] or dep.richness < min_value:
			bad += 1
		if not by_kind.has(dep.kind):
			by_kind[dep.kind] = []
		(by_kind[dep.kind] as Array).append(dep)
	check_eq(bad, 0, "deposits whose richness is not their layer value above the rule minimum")
	var close: int = 0
	for kind: Variant in by_kind.keys():
		var list: Array = by_kind[kind]
		for a in list.size():
			for b in range(a + 1, list.size()):
				var pa: Vector2 = (list[a] as WorldKitData.Deposit).position
				var pb: Vector2 = (list[b] as WorldKitData.Deposit).position
				if pa.distance_to(pb) < spacing - 1.0e-3:
					close += 1
	check_eq(close, 0, "pairs of same-kind deposits closer than deposit_spacing_km")


func test_abundance_scales_resources() -> void:
	var gen := WorldKitGenerator.new()
	gen.stop_after = &"resources"
	var p0: WorldKitParams = Fixtures.params_default()
	p0.resource_abundance = 0.0
	var none: WorldKitData = gen.generate(p0)
	var nonzero: int = 0
	for kind in WorldKitResources.LAYER_KINDS:
		for v in (none.resource_layers[kind] as PackedFloat32Array):
			if v != 0.0:
				nonzero += 1
	check_eq(nonzero, 0, "abundance 0 leaves every resource layer empty")
	check_eq(none.deposits.size(), 0, "abundance 0 places no deposits")
	var p2: WorldKitParams = Fixtures.params_default()
	p2.resource_abundance = 2.0
	var rich: WorldKitData = gen.generate(p2)
	check(rich.deposits.size() >= Fixtures.world_default().deposits.size(), "abundance 2 places at least as many deposits (%d vs %d)" % [rich.deposits.size(), Fixtures.world_default().deposits.size()])
