extends RefCounted
## Shared test worlds, generated once per test run.

static var _cache: Dictionary = {}


## The default test world: 160 x 120 cells (rectangular on purpose), seed 1234, default params otherwise.
static func params_default() -> WorldKitParams:
	var p := WorldKitParams.new()
	p.world_seed = 1234
	p.width = 160
	p.height = 120
	return p


static func world_default() -> WorldKitData:
	if not _cache.has("default"):
		_cache["default"] = WorldKitGenerator.new().generate(params_default())
	return _cache["default"]


## A wider world with more settlements, for the road and settlement tests.
static func world_towns() -> WorldKitData:
	if not _cache.has("towns"):
		var p := WorldKitParams.new()
		p.world_seed = 99
		p.width = 192
		p.height = 160
		p.settlement_count = 40
		p.settlement_spacing_km = 90.0
		_cache["towns"] = WorldKitGenerator.new().generate(p)
	return _cache["towns"]


## Flat lowland params for synthetic terrains: no erosion so the given elevation is kept.
static func params_synthetic(width: int, height: int) -> WorldKitParams:
	var p := WorldKitParams.new()
	p.world_seed = 5
	p.width = width
	p.height = height
	p.map_width_km = float(width) * 5.0
	p.erosion_iterations = 0
	p.thermal_iterations = 0
	p.settlement_count = 0
	return p
