// Survey plate: hypsometric or thematic tint, multidirectional hillshade, contours with index contours,
// bathymetric lines, coastline with water lining, lakes and salt flats, on paper with a faint grain.
// One texel of each data texture is one world cell; UV spans the whole map.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D elev_tex : filter_linear, repeat_disable;   // R: elevation (m)
uniform sampler2D coast_tex : filter_linear, repeat_disable;  // R: cells to the coast, + land / - sea
uniform sampler2D mask_tex : filter_linear, repeat_disable;   // R: lake water, G: dry lake bed
uniform sampler2D tint_tex : filter_linear, repeat_disable;   // land colour of the thematic views
uniform sampler2D land_ramp : filter_linear, repeat_disable;  // hypsometric tints, 0 m .. max_elev
uniform sampler2D sea_ramp : filter_linear, repeat_disable;   // bathymetric tints, 0 m .. ocean_depth

uniform vec2 grid = vec2(512.0, 512.0);
uniform float cell_m = 4687.5;
uniform float max_elev = 4200.0;
uniform float ocean_depth = 4800.0;
uniform float px_per_cell = 1.6;

uniform bool use_tint = false;        // land colour from tint_tex instead of the hypsometric ramp
uniform bool quiet_sea = false;       // thematic views: pale sea so the data reads first
uniform bool contours = true;
uniform float contour_interval = 200.0;
uniform float relief_exaggeration = 5.0;
uniform float shade_strength = 1.0;

uniform vec3 paper : source_color = vec3(0.949, 0.925, 0.878);
uniform vec3 ink : source_color = vec3(0.165, 0.149, 0.125);
uniform vec3 contour_ink : source_color = vec3(0.45, 0.32, 0.20);
uniform vec3 water_ink : source_color = vec3(0.20, 0.39, 0.57);
uniform vec3 lake_fill : source_color = vec3(0.74, 0.84, 0.87);
uniform vec3 salt_fill : source_color = vec3(0.925, 0.900, 0.840);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Anti-aliased line of width_px at every integer value of f.
float iso_lines(float f, float width_px) {
	float fw = max(fwidth(f), 1e-6);
	float d = abs(fract(f + 0.5) - 0.5) / fw;
	return 1.0 - smoothstep(width_px * 0.5 - 0.5, width_px * 0.5 + 0.5, d);
}

// Anti-aliased line of width_px where v crosses zero.
float zero_line(float v, float width_px) {
	float fw = max(fwidth(v), 1e-6);
	return 1.0 - smoothstep(width_px * 0.5 - 0.5, width_px * 0.5 + 0.5, abs(v) / fw);
}

// Anti-aliased coverage of v > 0.
float inside(float v) {
	return clamp(v / max(fwidth(v), 1e-6) + 0.5, 0.0, 1.0);
}

// Multidirectional hillshade (north-west key light with west and north fills), 1.0 on flat ground.
float hillshade(vec2 uv) {
	vec2 t = 1.0 / grid;
	float l = max(texture(elev_tex, uv - vec2(t.x, 0.0)).r, 0.0);
	float r = max(texture(elev_tex, uv + vec2(t.x, 0.0)).r, 0.0);
	float u = max(texture(elev_tex, uv - vec2(0.0, t.y)).r, 0.0);
	float d = max(texture(elev_tex, uv + vec2(0.0, t.y)).r, 0.0);
	float k = relief_exaggeration / (2.0 * cell_m);
	vec3 n = normalize(vec3(-(r - l) * k, -(d - u) * k, 1.0));
	float s = 0.60 * dot(n, vec3(-0.5, -0.5, 0.70711));
	s += 0.20 * dot(n, vec3(-0.70711, 0.0, 0.70711));
	s += 0.20 * dot(n, vec3(0.0, -0.70711, 0.70711));
	return s / 0.70711;
}

void fragment() {
	vec2 uv = UV;
	float e = texture(elev_tex, uv).r;
	float coast = texture(coast_tex, uv).r;
	vec2 m = texture(mask_tex, uv).rg;
	float land = inside(coast);

	// Sea: bathymetric tint, depth lines at the shelf edge and every 1000 m.
	float depth = max(-e, 0.0);
	vec3 sea = texture(sea_ramp, vec2(clamp(depth / ocean_depth, 0.0, 1.0), 0.5)).rgb;
	if (quiet_sea) {
		sea = mix(paper, sea, 0.55);
	}
	float bathy = iso_lines(depth / 1000.0, 0.8) * 0.16 * smoothstep(300.0, 700.0, depth);
	bathy = max(bathy, zero_line(depth - 200.0, 0.8) * 0.22);
	sea = mix(sea, water_ink, bathy * (quiet_sea ? 0.6 : 1.0));
	// Water lining: thin lines parallel to the coast, fading seaward (about 3.5 px apart).
	float step_cells = 3.5 / px_per_cell;
	for (int k = 1; k <= 4; k++) {
		float a = 0.30 - 0.065 * float(k);
		sea = mix(sea, water_ink, zero_line(coast + float(k) * step_cells, 0.7) * a);
	}

	// Land: tint times hillshade, cool shadows and warm light.
	vec3 base = use_tint ? texture(tint_tex, uv).rgb : texture(land_ramp, vec2(clamp(e / max_elev, 0.0, 1.0), 0.5)).rgb;
	float s = mix(1.0, hillshade(uv), shade_strength);
	vec3 col_land = base * mix(vec3(0.55, 0.54, 0.61), vec3(1.0), clamp(s, 0.0, 1.0));
	col_land += clamp(s - 1.0, 0.0, 0.6) * vec3(1.0, 0.96, 0.88) * 0.32;
	if (contours) {
		float f = e / contour_interval;
		float fade = 1.0 - smoothstep(0.16, 0.42, fwidth(f));
		float thin = iso_lines(f, 0.85) * 0.30;
		float index = iso_lines(f / 5.0, 1.35) * 0.55;
		float a = max(thin * fade, index * (1.0 - smoothstep(0.05, 0.14, fwidth(f / 5.0))));
		col_land = mix(col_land, contour_ink, a * smoothstep(25.0, 60.0, e));
	}
	// Dry lake beds: pale ground with a fine stipple.
	float salt = inside(m.g - 0.5);
	float dots = step(0.86, hash12(floor(FRAGCOORD.xy / 2.0)));
	col_land = mix(col_land, mix(salt_fill, contour_ink, dots * 0.35), salt * 0.9);
	// Lakes: flat water with an inked shore.
	float lake = inside(m.r - 0.5);
	col_land = mix(col_land, lake_fill, lake);
	col_land = mix(col_land, water_ink, zero_line(m.r - 0.5, 1.0) * 0.85);

	vec3 col = mix(sea, col_land, land);
	// Coastline.
	col = mix(col, mix(water_ink, ink, 0.45), zero_line(coast, 1.25) * 0.9);
	// Paper grain: fine speckle and a soft mottle.
	float grain = (hash12(floor(FRAGCOORD.xy)) - 0.5) * 0.030 + (value_noise(FRAGCOORD.xy / 55.0) - 0.5) * 0.028;
	col *= 1.0 + grain;
	COLOR = vec4(col, 1.0);
}
