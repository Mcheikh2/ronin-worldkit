@tool
class_name WorldKitBaker
extends RefCounted
## Bakes WorldKitData layers into Images and ImageTextures.
##
## Colour ramps are sampled once into 1024-entry lookup tables, so baking a 1024 x 1024 layer costs one
## table read per pixel instead of one Gradient call.

const LUT_SIZE: int = 1024


## Elevation in metres as a single-channel float image (FORMAT_RF): for shaders and 3D terrain tools.
static func height_image(world: WorldKitData) -> Image:
	return Image.create_from_data(world.width, world.height, false, Image.FORMAT_RF, world.elevation.to_byte_array())


## Elevation remapped to 0..1 between min_m and max_m (FORMAT_RF), the usual input of heightmap terrain addons.
static func height_image_normalized(world: WorldKitData, min_m: float, max_m: float) -> Image:
	var n: int = world.cell_count()
	var v := PackedFloat32Array()
	v.resize(n)
	var span: float = maxf(max_m - min_m, 1.0e-6)
	for i in n:
		v[i] = clampf((world.elevation[i] - min_m) / span, 0.0, 1.0)
	return Image.create_from_data(world.width, world.height, false, Image.FORMAT_RF, v.to_byte_array())


## Any float layer as FORMAT_RF.
static func float_layer_image(world: WorldKitData, layer: PackedFloat32Array) -> Image:
	return Image.create_from_data(world.width, world.height, false, Image.FORMAT_RF, layer.to_byte_array())


## Lambert hillshade, 1.0 on flat ground, below 1 in shade, above 1 on lit slopes (up to about 1.4).
## `exaggeration` multiplies slopes (small-scale maps need 2 to 6).
static func hillshade_values(world: WorldKitData, azimuth_deg: float = 315.0, altitude_deg: float = 42.0, exaggeration: float = 3.0) -> PackedFloat32Array:
	var w: int = world.width
	var h: int = world.height
	var elev: PackedFloat32Array = world.elevation
	var out := PackedFloat32Array()
	out.resize(w * h)
	var az: float = deg_to_rad(azimuth_deg)
	var alt: float = deg_to_rad(altitude_deg)
	var lx: float = sin(az) * cos(alt)
	var ly: float = -cos(az) * cos(alt)
	var lz: float = sin(alt)
	var k: float = exaggeration / (2.0 * world.cell_km * 1000.0)
	for y in h:
		var ym: int = maxi(y - 1, 0) * w
		var yp: int = mini(y + 1, h - 1) * w
		var row: int = y * w
		for x in w:
			var xm: int = maxi(x - 1, 0)
			var xp: int = mini(x + 1, w - 1)
			var ex: float = maxf(elev[row + xp], 0.0) - maxf(elev[row + xm], 0.0)
			var ey: float = maxf(elev[yp + x], 0.0) - maxf(elev[ym + x], 0.0)
			var nx: float = -ex * k
			var ny: float = -ey * k
			var inv: float = 1.0 / sqrt(nx * nx + ny * ny + 1.0)
			var d: float = (nx * lx + ny * ly + lz) * inv
			out[row + x] = clampf(d / lz, 0.0, 1.6)
	return out


## Hillshade as an 8-bit grayscale image (flat ground = 160).
static func hillshade_image(world: WorldKitData, azimuth_deg: float = 315.0, altitude_deg: float = 42.0, exaggeration: float = 3.0) -> Image:
	var v: PackedFloat32Array = hillshade_values(world, azimuth_deg, altitude_deg, exaggeration)
	var bytes := PackedByteArray()
	bytes.resize(v.size())
	for i in v.size():
		bytes[i] = clampi(int(v[i] * 160.0), 0, 255)
	return Image.create_from_data(world.width, world.height, false, Image.FORMAT_L8, bytes)


## Survey-plate hypsometric tints for land, 0 = sea level, 1 = max_elevation_m: muted sage lowlands, buff
## uplands, warm grey-brown heights and pale summits.
static func default_land_ramp() -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.03, 0.08, 0.16, 0.28, 0.42, 0.58, 0.76, 1.0])
	g.colors = PackedColorArray([Color("b2bd9a"), Color("bfc6a0"), Color("d0d2aa"), Color("dfd8b3"),
		Color("d9c8a2"), Color("cbb08e"), Color("b99c80"), Color("a8978a"), Color("e9e6e0")])
	return g


## Bathymetric tints for the sea, 0 = coast, 1 = ocean_depth_m. Low contrast on purpose: the shelf is only a
## little paler than the deep water, so coasts read through lines rather than a bright band.
static func default_sea_ramp() -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.04, 0.15, 0.4, 1.0])
	g.colors = PackedColorArray([Color("d3dfdc"), Color("c9d9d8"), Color("bed0d3"), Color("b0c5cc"), Color("9cb4bf")])
	return g


## Hypsometric (land) and bathymetric (sea) tint, RGB8. Land is scaled to max_elevation_m of the params.
static func hypsometric_image(world: WorldKitData, land_ramp: Gradient = null, sea_ramp: Gradient = null) -> Image:
	var land_lut: PackedByteArray = ramp_lut(land_ramp if land_ramp != null else default_land_ramp())
	var sea_lut: PackedByteArray = ramp_lut(sea_ramp if sea_ramp != null else default_sea_ramp())
	var n: int = world.cell_count()
	var top: float = world.params.max_elevation_m
	var deep: float = world.params.ocean_depth_m
	var bytes := PackedByteArray()
	bytes.resize(n * 3)
	var last: int = LUT_SIZE - 1
	for i in n:
		var e: float = world.elevation[i]
		var k: int
		var src: PackedByteArray
		if world.ocean[i] == 1:
			k = clampi(int(-e / deep * float(last)), 0, last) * 3
			src = sea_lut
		else:
			k = clampi(int(e / top * float(last)), 0, last) * 3
			src = land_lut
		bytes[i * 3] = src[k]
		bytes[i * 3 + 1] = src[k + 1]
		bytes[i * 3 + 2] = src[k + 2]
	return Image.create_from_data(world.width, world.height, false, Image.FORMAT_RGB8, bytes)


## Biome colours from the world's biome table, RGB8.
static func biome_image(world: WorldKitData) -> Image:
	var table: WorldKitBiomeTable = world.biome_table
	var colors := PackedByteArray()
	for b in table.biomes:
		colors.append(b.color.r8)
		colors.append(b.color.g8)
		colors.append(b.color.b8)
	var n: int = world.cell_count()
	var bytes := PackedByteArray()
	bytes.resize(n * 3)
	for i in n:
		var k: int = world.biome[i] * 3
		bytes[i * 3] = colors[k]
		bytes[i * 3 + 1] = colors[k + 1]
		bytes[i * 3 + 2] = colors[k + 2]
	return Image.create_from_data(world.width, world.height, false, Image.FORMAT_RGB8, bytes)


## A float layer through a colour ramp between lo and hi (logarithmic when `log_scale`), RGB8.
## `land_only` paints ocean cells with the ramp's first colour darkened.
static func layer_image(world: WorldKitData, layer: PackedFloat32Array, lo: float, hi: float, ramp: Gradient, log_scale: bool = false, land_only: bool = false) -> Image:
	var lut: PackedByteArray = ramp_lut(ramp)
	var n: int = world.cell_count()
	var bytes := PackedByteArray()
	bytes.resize(n * 3)
	var last: int = LUT_SIZE - 1
	var a: float = log(maxf(lo, 1.0e-9)) if log_scale else lo
	var b: float = log(maxf(hi, 1.0e-9)) if log_scale else hi
	var span: float = maxf(b - a, 1.0e-9)
	var sea := Color("8eaab8")
	for i in n:
		if land_only and world.ocean[i] == 1:
			bytes[i * 3] = sea.r8
			bytes[i * 3 + 1] = sea.g8
			bytes[i * 3 + 2] = sea.b8
			continue
		var v: float = layer[i]
		if log_scale:
			v = log(maxf(v, 1.0e-9))
		var k: int = clampi(int((v - a) / span * float(last)), 0, last) * 3
		bytes[i * 3] = lut[k]
		bytes[i * 3 + 1] = lut[k + 1]
		bytes[i * 3 + 2] = lut[k + 2]
	return Image.create_from_data(world.width, world.height, false, Image.FORMAT_RGB8, bytes)


## Water classes as an 8-bit image: 0 land, 1 ocean, 2 lake, 3 river (WorldKitData.Water), for shaders.
static func water_image(world: WorldKitData) -> Image:
	return Image.create_from_data(world.width, world.height, false, Image.FORMAT_R8, world.water.duplicate())


## A finished CPU relief map: tints (or biome colours) times hillshade, lakes, river cells, salt flats.
## Used by the editor preview and for exports where no shader is available.
static func relief_image(world: WorldKitData, use_biomes: bool = false, shade_strength: float = 0.75) -> Image:
	var base: Image = biome_image(world) if use_biomes else hypsometric_image(world)
	var bytes: PackedByteArray = base.get_data()
	var shade: PackedFloat32Array = hillshade_values(world)
	var n: int = world.cell_count()
	var lake := Color("9fc2d3")
	var river := Color("3d78a8")
	var salt := Color("ebe4d8")
	for i in n:
		var wt: int = world.water[i]
		if wt == WorldKitData.Water.LAKE:
			_put(bytes, i, lake)
			continue
		if wt == WorldKitData.Water.OCEAN:
			continue
		var s: float = lerpf(1.0, shade[i], shade_strength)
		if wt == WorldKitData.Water.RIVER:
			_put(bytes, i, river)
			continue
		if world.lake_id[i] < 0 and not use_biomes:
			_put(bytes, i, salt * s)
			continue
		bytes[i * 3] = clampi(int(float(bytes[i * 3]) * s), 0, 255)
		bytes[i * 3 + 1] = clampi(int(float(bytes[i * 3 + 1]) * s), 0, 255)
		bytes[i * 3 + 2] = clampi(int(float(bytes[i * 3 + 2]) * s), 0, 255)
	return Image.create_from_data(world.width, world.height, false, Image.FORMAT_RGB8, bytes)


## Wraps an Image in an ImageTexture.
static func texture(image: Image) -> ImageTexture:
	return ImageTexture.create_from_image(image)


## Samples a Gradient into LUT_SIZE RGB triplets.
static func ramp_lut(ramp: Gradient) -> PackedByteArray:
	var lut := PackedByteArray()
	lut.resize(LUT_SIZE * 3)
	for k in LUT_SIZE:
		var c: Color = ramp.sample(float(k) / float(LUT_SIZE - 1))
		lut[k * 3] = c.r8
		lut[k * 3 + 1] = c.g8
		lut[k * 3 + 2] = c.b8
	return lut


static func _put(bytes: PackedByteArray, i: int, c: Color) -> void:
	bytes[i * 3] = clampi(int(c.r * 255.0), 0, 255)
	bytes[i * 3 + 1] = clampi(int(c.g * 255.0), 0, 255)
	bytes[i * 3 + 2] = clampi(int(c.b * 255.0), 0, 255)
