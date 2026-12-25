extends "res://tests/framework/test_suite.gd"
## Climate stage: temperature by latitude and lapse rate, evapotranspiration and moisture, rain shadows that
## follow the wind, and linear rainfall scaling.

const Fixtures := preload("res://tests/framework/fixtures.gd")


## A 120 x 40 strip at 5 km per cell: sea at both ends, a 100 m plain, and a north-south ridge at x = 60.
func _ridge_world(wind_from: float, ridge_m: float, orographic: float = 1.0) -> WorldKitData:
	var p: WorldKitParams = Fixtures.params_synthetic(120, 40)
	p.wind_mode = WorldKitParams.WindMode.FIXED
	p.wind_from_deg = wind_from
	p.orographic_strength = orographic
	p.latitude_north_deg = 46.0
	p.latitude_south_deg = 44.0
	var w := WorldKitData.new()
	w.setup(p)
	var elev := PackedFloat32Array()
	elev.resize(w.cell_count())
	for y in w.height:
		for x in w.width:
			var e: float = -200.0
			if x >= 10 and x < 110:
				var d: float = float(x - 60) / 4.0
				e = 100.0 + ridge_m * exp(-d * d)
			elev[y * w.width + x] = e
	w.elevation = elev
	WorldKitHeightmap.finish_terrain(w)
	WorldKitClimate.run(w)
	return w


func _strip_mean(w: WorldKitData, layer: PackedFloat32Array, x0: int, x1: int) -> float:
	var sum: float = 0.0
	var count: int = 0
	for y in w.height:
		for x in range(x0, x1):
			sum += layer[y * w.width + x]
			count += 1
	return sum / float(count)


func test_temperature_follows_latitude_and_lapse_rate() -> void:
	var w: WorldKitData = Fixtures.world_default()
	var p: WorldKitParams = w.params
	var lapse: float = p.lapse_rate_c_per_km / 1000.0
	var worst: float = 0.0
	for i in w.cell_count():
		var expected: float = WorldKitClimate.sea_level_temperature(p, w.latitude_of_row(i / w.width))
		if w.ocean[i] == 0:
			expected -= lapse * maxf(w.elevation[i], 0.0)
		worst = maxf(worst, absf(w.temperature[i] - expected))
	check(worst < 0.001, "temperature = sea-level value minus the lapse rate (worst error %.5f C)" % worst)
	check_near(WorldKitClimate.sea_level_temperature(p, 0.0), p.equator_temp_c, 1.0e-9, "equator temperature")
	check_near(WorldKitClimate.sea_level_temperature(p, 90.0), p.pole_temp_c, 1.0e-9, "pole temperature")
	check_eq(WorldKitClimate.sea_level_temperature(p, -35.0), WorldKitClimate.sea_level_temperature(p, 35.0), "hemispheres are symmetric")
	check(WorldKitClimate.sea_level_temperature(p, 60.0) < WorldKitClimate.sea_level_temperature(p, 24.0), "higher latitude is colder")


func test_evapotranspiration_and_moisture() -> void:
	check_eq(WorldKitClimate.potential_evapotranspiration(-12.0), 0.0, "no evapotranspiration far below freezing")
	var at0: float = WorldKitClimate.potential_evapotranspiration(0.0)
	var at15: float = WorldKitClimate.potential_evapotranspiration(15.0)
	var at27: float = WorldKitClimate.potential_evapotranspiration(27.0)
	check(at0 > 250.0 and at0 < 300.0, "PET at 0 C is about 270 mm (got %.0f)" % at0)
	check(at15 > 850.0 and at15 < 1000.0, "PET at 15 C is about 920 mm (got %.0f)" % at15)
	check(at27 > 1400.0 and at27 < 1600.0, "PET at 27 C is about 1500 mm (got %.0f)" % at27)
	var w: WorldKitData = Fixtures.world_default()
	var bad: int = 0
	for i in w.cell_count():
		var pr: float = w.precipitation[i]
		var e: float = w.pet[i]
		var m: float = w.moisture[i]
		if is_nan(pr) or pr < 0.0 or m < 0.0 or m > 1.0 or absf(m - pr / (pr + e)) > 1.0e-5:
			bad += 1
	check_eq(bad, 0, "cells with negative rain or a moisture index other than P / (P + PET)")


func test_rain_shadow_follows_the_wind() -> void:
	var west: WorldKitData = _ridge_world(270.0, 2500.0)
	var upwind: float = _strip_mean(west, west.precipitation, 30, 50)
	var slope: float = _strip_mean(west, west.precipitation, 52, 60)
	var lee: float = _strip_mean(west, west.precipitation, 70, 90)
	check(slope > upwind, "windward slope (%.0f mm) is wetter than the plain upwind (%.0f mm)" % [slope, upwind])
	check(lee < 0.6 * upwind, "lee plain (%.0f mm) is much drier than the upwind plain (%.0f mm)" % [lee, upwind])
	var east: WorldKitData = _ridge_world(90.0, 2500.0)
	var e_upwind: float = _strip_mean(east, east.precipitation, 70, 90)
	var e_lee: float = _strip_mean(east, east.precipitation, 30, 50)
	check(e_lee < 0.6 * e_upwind, "with an east wind the shadow moves west (%.0f vs %.0f mm)" % [e_lee, e_upwind])
	var flat: WorldKitData = _ridge_world(270.0, 0.0)
	var flat_ratio: float = _strip_mean(flat, flat.precipitation, 70, 90) / _strip_mean(flat, flat.precipitation, 30, 50)
	check(lee / upwind < flat_ratio - 0.2, "the ridge causes the shadow (ratio %.2f with it, %.2f without)" % [lee / upwind, flat_ratio])
	var gentle: WorldKitData = _ridge_world(270.0, 2500.0, 0.0)
	var gentle_slope: float = _strip_mean(gentle, gentle.precipitation, 52, 60)
	check(gentle_slope < slope, "orographic_strength adds windward rain (%.0f with 0, %.0f with 1)" % [gentle_slope, slope])


func test_rainfall_scale_is_linear() -> void:
	var base: WorldKitData = Fixtures.world_default()
	var p: WorldKitParams = Fixtures.params_default()
	p.rainfall_scale = 2.0
	var gen := WorldKitGenerator.new()
	gen.stop_after = &"climate"
	var w: WorldKitData = gen.generate(p)
	var worst: float = 0.0
	for i in w.cell_count():
		worst = maxf(worst, absf(w.precipitation[i] - 2.0 * base.precipitation[i]) / maxf(base.precipitation[i], 1.0))
	check(worst < 1.0e-4, "doubling rainfall_scale doubles every cell (worst relative error %s)" % str(worst))


func test_zonal_bands() -> void:
	check(WorldKitClimate.band_factor(0.0) > 1.5, "wet equatorial belt")
	check(WorldKitClimate.band_factor(27.0) < 0.6, "dry subtropical belt")
	check(WorldKitClimate.band_factor(52.0) > WorldKitClimate.band_factor(27.0), "storm track wetter than the subtropics")
	check(WorldKitClimate.capacity(25.0) > WorldKitClimate.capacity(5.0), "warm air holds more water")
