@tool
class_name WorldKitClimate
extends RefCounted
## Climate: mean annual temperature, precipitation by wind-borne moisture transport, potential
## evapotranspiration and a moisture index.
##
## Temperature falls with latitude and with elevation (lapse rate). Precipitation comes from an upwind sweep:
## air picks up moisture over the sea up to a temperature-dependent capacity (about 6.5 % more per °C),
## loses a little per kilometre over land, rains out whatever exceeds the capacity of the cooler air when it
## climbs (so the lee side of a range stays dry: a rain shadow), and gets part of the land rain back by
## evapotranspiration. In ZONAL mode two sweeps (eastward and westward air) are blended by latitude band
## (trade winds, westerlies, polar easterlies) and rain is scaled by Hadley-cell wet and dry belts.

## Fraction of the remaining humidity rained out per km over flat land.
const BASE_RAIN_PER_KM: float = 0.0019
## Extra rain-out per km of climb (scaled by params.orographic_strength).
const OROGRAPHIC_PER_KM_RISE: float = 0.55
## Fraction of the moisture deficit refilled per km over the sea.
const SEA_RECHARGE_PER_KM: float = 0.02
## Share of land rain returned to the air by evapotranspiration.
const RECYCLING: float = 0.62
## mm/yr produced by rain-out of one unit of humidity per km (calibrates the scale of the whole field).
const MM_PER_UNIT_PER_KM: float = 470000.0
## Width of the final smoothing, in km.
const SMOOTH_KM: float = 22.0


## Runs the climate stage: writes temperature, precipitation, pet and moisture.
static func run(world: WorldKitData) -> void:
	_temperature(world)
	_precipitation(world)
	_pet_and_moisture(world)


## Sea-level mean annual temperature at a latitude (°C).
static func sea_level_temperature(p: WorldKitParams, latitude_deg: float) -> float:
	var t: float = clampf(absf(latitude_deg) / 90.0, 0.0, 1.0)
	return p.equator_temp_c - (p.equator_temp_c - p.pole_temp_c) * pow(t, 1.8)


## Moisture capacity of air at a temperature, relative to 15 °C (Clausius-Clapeyron, about 6.5 % per °C).
static func capacity(temp_c: float) -> float:
	return clampf(exp(0.065 * (temp_c - 15.0)), 0.04, 1.7)


## Potential evapotranspiration (mm/yr) from mean annual temperature: an empirical fit that gives about
## 270 mm at 0 °C, 920 mm at 15 °C and 1500 mm at 27 °C. Not Thornthwaite; good enough for a water balance.
static func potential_evapotranspiration(temp_c: float) -> float:
	return 25.0 * pow(maxf(temp_c + 8.0, 0.0), 1.15)


static func _temperature(world: WorldKitData) -> void:
	var p: WorldKitParams = world.params
	var w: int = world.width
	var h: int = world.height
	var temp := PackedFloat32Array()
	temp.resize(w * h)
	var elev: PackedFloat32Array = world.elevation
	var ocean: PackedByteArray = world.ocean
	var lapse: float = p.lapse_rate_c_per_km / 1000.0
	for y in h:
		var t_sea: float = sea_level_temperature(p, world.latitude_of_row(y))
		var row: int = y * w
		for x in w:
			var i: int = row + x
			if ocean[i] == 1:
				temp[i] = t_sea
			else:
				temp[i] = t_sea - lapse * maxf(elev[i], 0.0)
	world.temperature = temp


static func _precipitation(world: WorldKitData) -> void:
	var p: WorldKitParams = world.params
	var w: int = world.width
	var h: int = world.height
	var precip: PackedFloat32Array
	if p.wind_mode == WorldKitParams.WindMode.FIXED:
		var a: float = deg_to_rad(p.wind_from_deg + 180.0)
		# Map x grows east, map y grows south.
		precip = _sweep(world, sin(a), -cos(a), false)
	else:
		var east: PackedFloat32Array = _sweep(world, 1.0, 0.0, true)
		var west: PackedFloat32Array = _sweep(world, -1.0, 0.0, true)
		precip = PackedFloat32Array()
		precip.resize(w * h)
		for y in h:
			var lat: float = absf(world.latitude_of_row(y))
			# Westerlies between about 30 and 60 degrees, easterlies elsewhere, with soft band edges.
			var wf: float = smoothstep(24.0, 36.0, lat) * (1.0 - smoothstep(56.0, 66.0, lat))
			var row: int = y * w
			for x in w:
				var i: int = row + x
				precip[i] = east[i] * wf + west[i] * (1.0 - wf)
	var radius: int = maxi(1, int(round(SMOOTH_KM / world.cell_km)))
	world.precipitation = WorldKitGridOps.box_blur(precip, w, h, radius, 2)


## Hadley-cell modulation of the rain rate by latitude (ZONAL mode): wet ITCZ, dry subtropical highs,
## a wetter mid-latitude storm track.
static func band_factor(latitude_deg: float) -> float:
	var a: float = absf(latitude_deg)
	var f: float = 1.0
	f += 1.1 * exp(-pow(a / 9.0, 2.0))
	f -= 0.62 * exp(-pow((a - 27.0) / 7.5, 2.0))
	f += 0.25 * exp(-pow((a - 52.0) / 10.0, 2.0))
	return maxf(f, 0.15)


## One upwind sweep for air moving along (vx, vy). Returns precipitation in mm/yr.
static func _sweep(world: WorldKitData, vx: float, vy: float, zonal: bool) -> PackedFloat32Array:
	var p: WorldKitParams = world.params
	var w: int = world.width
	var h: int = world.height
	var n: int = w * h
	var d_km: float = world.cell_km
	var elev: PackedFloat32Array = world.elevation
	var ocean: PackedByteArray = world.ocean
	var temp: PackedFloat32Array = world.temperature
	var q := PackedFloat32Array()
	q.resize(n)
	var out := PackedFloat32Array()
	out.resize(n)
	var ax: float = absf(vx)
	var ay: float = absf(vy)
	var total: float = ax + ay
	var wx: float = ax / total
	var wy: float = ay / total
	var sx: int = 1 if vx >= 0.0 else -1
	var sy: int = 1 if vy >= 0.0 else -1
	var base_frac: float = 1.0 - exp(-BASE_RAIN_PER_KM * d_km)
	var recharge: float = 1.0 - exp(-SEA_RECHARGE_PER_KM * d_km)
	var oro: float = OROGRAPHIC_PER_KM_RISE * p.orographic_strength
	var to_mm: float = MM_PER_UNIT_PER_KM * p.rainfall_scale / d_km
	var y0: int = 0 if sy > 0 else h - 1
	var x0: int = 0 if sx > 0 else w - 1
	for yk in h:
		var y: int = y0 + yk * sy
		var band: float = band_factor(world.latitude_of_row(y)) if zonal else 1.0
		var row: int = y * w
		var uy: int = y - sy
		for xk in w:
			var x: int = x0 + xk * sx
			var i: int = row + x
			var t: float = temp[i]
			var cap: float = capacity(t)
			var e_here: float = maxf(elev[i], 0.0)
			# Upwind humidity and ground height (air arriving from beyond the map edge is maritime).
			var q_in: float = 0.0
			var e_in: float = 0.0
			if wx > 0.0:
				var ux: int = x - sx
				if ux >= 0 and ux < w:
					q_in += wx * q[row + ux]
					e_in += wx * maxf(elev[row + ux], 0.0)
				else:
					q_in += wx * cap
					e_in += wx * e_here
			if wy > 0.0:
				if uy >= 0 and uy < h:
					q_in += wy * q[uy * w + x]
					e_in += wy * maxf(elev[uy * w + x], 0.0)
				else:
					q_in += wy * cap
					e_in += wy * e_here
			var rain: float = 0.0
			var qq: float = q_in
			if ocean[i] == 1:
				qq += (cap - qq) * recharge
				rain = qq * base_frac * 0.5 * band
				qq -= rain
			else:
				var rise_km: float = maxf(e_here - e_in, 0.0) * 0.001
				var frac: float = 1.0 - exp(-(BASE_RAIN_PER_KM * d_km * band + oro * rise_km))
				rain = qq * frac
				qq -= rain
				if qq > cap:
					rain += qq - cap
					qq = cap
				qq = minf(qq + rain * RECYCLING, cap)
			q[i] = qq
			out[i] = rain * to_mm
	return out


static func _pet_and_moisture(world: WorldKitData) -> void:
	var n: int = world.cell_count()
	var pet := PackedFloat32Array()
	pet.resize(n)
	var moist := PackedFloat32Array()
	moist.resize(n)
	var temp: PackedFloat32Array = world.temperature
	var precip: PackedFloat32Array = world.precipitation
	for i in n:
		var e: float = potential_evapotranspiration(temp[i])
		pet[i] = e
		var pr: float = precip[i]
		moist[i] = pr / (pr + e) if pr + e > 0.0 else 0.0
	world.pet = pet
	world.moisture = moist
