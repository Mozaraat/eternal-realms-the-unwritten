// Terrain - physically grounded, procedural grass / dirt path / sand / rock / snow.
//
// The vertex colour carries the biome tint and the painted path mask in alpha.
// Repeating soil maps use world-space projection, so chunks tile without UVs.
// Fine soil relief fades with distance to keep the image stable (no shimmer).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float water_level = 0.0;
uniform float tide_offset = 0.0;
uniform float snow_height = 68.0;
uniform float detail_strength = 1.0;
uniform float cobble_scale = 5.8;
uniform float grass_detail = 1.0;
uniform sampler2D terrain_micro_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float terrain_micro_normal_scale = 0.32;
uniform float terrain_micro_normal_strength = 0.18;
uniform sampler2D soil_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D soil_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float soil_texture_scale = 0.23;
uniform float soil_normal_strength = 0.32;
uniform float rain_wetness = 0.0;
uniform float season_winter = 0.0;
uniform float season_autumn = 0.0;
uniform float season_summer = 0.0;
uniform float water_caustic_strength = 0.38;
uniform float cloud_shadow_strength = 0.12;
// Driven by DayNightCycle so low sun glows through meadow tips and bracken.
uniform float golden_light : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world;
varying vec3 v_nrm;
varying vec4 v_col;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(17.3, 9.1);
		a *= 0.5;
	}
	return v;
}

float fbm2_fast(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.07 + 4.3) * 0.30 + vnoise(p * 4.31 + 9.7) * 0.15;
}

float caustic_web(vec2 p, float t) {
	vec2 q = p * 1.55;
	float warp_a = sin(q.y * 1.31 + t * 0.58) * 0.72;
	float warp_b = sin(q.x * 1.17 - t * 0.43) * 0.68;
	float a = sin(q.x * 2.05 + warp_a + t * 0.34);
	float b = sin(q.y * 1.91 + warp_b - t * 0.29);
	float web = pow(clamp(1.0 - abs(a - b), 0.0, 1.0), 9.0);
	vec2 q2 = p * 2.65 + vec2(7.3, -4.1);
	float c = sin(q2.x * 1.73 - sin(q2.y * 1.21 + t * 0.39) * 1.15);
	float d = sin(q2.y * 1.57 + sin(q2.x * 1.09 - t * 0.31) * 1.05);
	return clamp(web * 0.78 + pow(clamp(1.0 - abs(c - d), 0.0, 1.0), 12.0) * 0.42, 0.0, 1.0);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// Vertex colours are authored in sRGB; work in linear space from here on.
	v_col = vec4(pow(COLOR.rgb, vec3(2.2)), COLOR.a);
}

void fragment() {
	vec3 wp = v_world;
	vec2 xz = wp.xz;
	float slope = 1.0 - clamp(v_nrm.y, 0.0, 1.0);
	float dist = length(wp - CAMERA_POSITION_WORLD);
	float detail_fade = exp(-dist * 0.0085) * detail_strength;
	// Large-scale relief stays visible much farther out than grain. Without it the
	// distant mountain walls read as smooth painted clay against the sky.
	float far_relief = smoothstep(60.0, 190.0, dist) * (1.0 - smoothstep(340.0, 620.0, dist));

	// ---- noise layers -----------------------------------------------------
	float n_macro = fbm2_fast(xz * 0.020);           // biome-scale patchiness
	float n_large = fbm2_fast(xz * 0.085 + 3.7);     // field-scale variation
	float n_mid    = fbm2_fast(xz * 0.42 + 11.3);    // clump-scale
	float n_fine   = vnoise(xz * 3.7);               // grain
	// Micro grain only near camera (saves a noise eval on distant pixels)
	float n_grain  = detail_fade > 0.05 ? vnoise(xz * 17.0 + 7.1) : 0.5;

	// ---- grass ------------------------------------------------------------
	vec3 base = v_col.rgb;
	vec3 grass = base * mix(0.56, 1.24, n_macro);
	grass *= mix(0.74, 1.18, n_large);
	grass *= mix(0.84, 1.12, n_mid);
	// Natural wild meadows: muted moss-olive, warm ochre-russet dry patches and
	// cool deep-clover hollows break up the sheet.
	float patch = smoothstep(0.38, 0.78, fbm2(xz * 0.16 + 23.1));
	grass = mix(grass, grass * vec3(1.08, 0.92, 0.62), patch * 0.42);
	float dark_patch = smoothstep(0.55, 0.90, fbm2(xz * 0.31 + 7.7));
	grass = mix(grass, grass * vec3(0.70, 0.86, 0.82), dark_patch * 0.40);
	// sun-bleached tips and dry ochre bracken patches. A share of them also
	// appears on flat ground so the meadow never reads as one even green sheet.
	vec3 dry = vec3(0.24, 0.21, 0.10) * mix(0.78, 1.16, n_large);
	float dry_w = smoothstep(0.48, 0.86, n_large + n_mid * 0.30) * (0.30 + 0.70 * smoothstep(0.0, 0.35, slope));
	grass = mix(grass, dry, dry_w * 0.46);
	float autumn_tone = season_autumn * (1.0 - season_winter) * smoothstep(0.35, 0.75, n_large);
	grass = mix(grass, grass * vec3(1.30, 0.80, 0.38), autumn_tone * 0.58);
	grass = mix(grass, grass * vec3(0.68, 0.76, 0.66), season_winter * 0.55);
	grass *= mix(1.0, 0.86 + 0.20 * n_large, season_summer * 0.45);
	// a little blade-level speckle (fades out with distance)
	float blades = vnoise(xz * 34.0 + vec2(0.0, xz.x * 1.7));
	grass *= mix(1.0, mix(0.74, 1.22, blades), detail_fade * 0.9);
	grass *= mix(1.0, 0.88 + 0.20 * n_grain, detail_fade * 0.75);
	// Painterly meadow grade: compress raw chroma toward a mossy neutral so broad
	// fields read as painted masses rather than a flat saturated lawn, then nudge
	// the residue toward warm olive. Luminance is preserved, so the tonal shape of
	// the light stays exactly where the sun put it.
	float grass_luma = dot(grass, vec3(0.2126, 0.7152, 0.0722));
	grass = mix(vec3(grass_luma), grass, 0.66);
	grass = mix(grass, grass * vec3(1.06, 1.00, 0.86), 0.40);
	// Broad dappling gives a sunlit lawn warm and cool passages instead of one
	// even tone. Cheap low-frequency noise, ground-only, no extra draw call.
	float dapple = fbm2_fast(xz * 0.045 + 41.7);
	grass *= mix(0.88, 1.12, dapple);
	grass = mix(grass, grass * vec3(1.16, 1.04, 0.72), smoothstep(0.58, 0.86, dapple) * 0.32);

	// ---- rock / cliff (triplanar strata + moss seams) ---------------------
	vec3 tri_w = abs(v_nrm);
	tri_w = pow(tri_w, vec3(4.0));
	tri_w /= max(tri_w.x + tri_w.y + tri_w.z, 0.001);
	vec2 tri_uv_x = wp.zy * 0.18;
	vec2 tri_uv_y = wp.xz * 0.18;
	vec2 tri_uv_z = wp.xy * 0.18;
	vec3 tri_rock_albedo = texture(soil_albedo, tri_uv_x).rgb * tri_w.x
		+ texture(soil_albedo, tri_uv_y).rgb * tri_w.y
		+ texture(soil_albedo, tri_uv_z).rgb * tri_w.z;
	float tri_luma = dot(tri_rock_albedo, vec3(0.2126, 0.7152, 0.0722));
	float strata = fbm2(vec2((xz.x + xz.y) * 0.046, wp.y * 0.22));
	float vert_streak = fbm2(vec2((xz.x - xz.y) * 0.28, wp.y * 0.06));
	float mineral = smoothstep(0.58, 0.90, fbm2(xz * 0.85 + wp.yy * 0.55));
	float crag = smoothstep(0.50, 0.84, fbm2(xz * 0.032 + 27.4) + slope * 0.42);
	vec3 rock_dark = vec3(0.075, 0.080, 0.082);
	vec3 rock_light = vec3(0.275, 0.262, 0.238);
	vec3 rock = mix(rock_dark, rock_light, strata);
	rock *= mix(0.76, 1.16, n_mid);
	rock *= mix(0.84, 1.18, tri_luma * 1.65);
	rock *= mix(0.82, 1.06, vert_streak);
	rock *= mix(1.0, 0.84, mineral * 0.60);
	// Velvety moss on upward ledges and weathered rock seams
	float moss = smoothstep(0.46, 0.88, fbm2(xz * 1.45 + wp.yy * 0.65)) * (1.0 - smoothstep(0.22, 0.66, slope));
	rock = mix(rock, vec3(0.065, 0.125, 0.048), moss * 0.52);

	// ---- sand / shore -----------------------------------------------------
	vec3 sand = mix(vec3(0.42, 0.35, 0.23), vec3(0.64, 0.56, 0.40), n_fine);
	sand *= mix(0.88, 1.08, n_mid);
	float pebbles = smoothstep(0.70, 0.94, vnoise(xz * 8.5));
	sand = mix(sand, sand * vec3(0.58, 0.57, 0.54), pebbles * 0.58);

	// ---- dirt path + cobbles ---------------------------------------------
	vec3 dirt = mix(vec3(0.095, 0.065, 0.040), vec3(0.21, 0.145, 0.088), n_mid);
	dirt *= mix(0.84, 1.12, n_grain);
	vec2 soil_uv = xz * soil_texture_scale;
	vec3 soil_sample = texture(soil_albedo, soil_uv).rgb;
	vec3 soil_normal_tangent = texture(soil_normal, soil_uv).xyz * 2.0 - 1.0;
	float soil_fade = mix(0.42, 1.0, smoothstep(35.0, 110.0, dist));
	vec3 soil_color = soil_sample * 1.32 * mix(0.80, 1.14, n_large);
	soil_color = mix(soil_color, vec3(dot(soil_color, vec3(0.2126, 0.7152, 0.0722))), 0.38);
	dirt = mix(dirt, soil_color, soil_fade * 0.82);

	// Weathered flagstone setts with mossy earth mortar
	vec2 cp = xz * cobble_scale;
	vec2 cip = floor(cp);
	vec2 cfp = fract(cp);
	float cd1 = 8.0;
	float cd2 = 8.0;
	vec2 cid = vec2(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = hash22(cip + g);
			vec2 r = g + o * 0.78 + 0.11 - cfp;
			float d = dot(r, r);
			if (d < cd1) { cd2 = cd1; cd1 = d; cid = cip + g; }
			else if (d < cd2) { cd2 = d; }
		}
	}
	float edge = sqrt(cd2) - sqrt(cd1);
	float cm = smoothstep(0.018, 0.095, edge);
	float stone_rnd = hash12(cid);
	vec3 stone = mix(vec3(0.115, 0.112, 0.105), vec3(0.235, 0.224, 0.204), stone_rnd);
	stone *= mix(0.80, 1.12, vnoise(cid * 3.1 + xz * 1.6));
	stone *= mix(0.88, 1.08, n_grain);
	stone *= mix(vec3(1.0), vec3(1.04, 1.0, 0.92), hash12(cid + 7.3));
	vec3 mortar = vec3(0.062, 0.064, 0.050) * mix(0.9, 1.1, n_grain);
	vec3 cobble = mix(mortar, stone, cm);
	cobble = mix(cobble, vec3(0.075, 0.115, 0.050), (1.0 - cm) * 0.38);
	float path_far = smoothstep(40.0, 95.0, dist);
	vec3 cobble_far = mix(vec3(0.165, 0.155, 0.135), vec3(0.250, 0.232, 0.200), n_large);
	cobble = mix(cobble, cobble_far, path_far);

	// ---- blend masks ------------------------------------------------------
	// Shoreline bands follow the tide only where the bed is deep ocean water.
	float wl = water_level + tide_offset * (1.0 - smoothstep(-2.4, -1.4, wp.y));
	float rock_w = smoothstep(0.20, 0.38, slope + (n_mid - 0.5) * 0.20);
	float sand_w = 1.0 - smoothstep(0.55, 1.9, wp.y - wl + (n_large - 0.5) * 1.2);
	float seasonal_snow_line = mix(68.0, 20.0, season_winter) + season_summer * 9.0;
	float snow_w = smoothstep(seasonal_snow_line - 1.5, seasonal_snow_line + 2.5, wp.y + (n_large - 0.5) * 5.0);
	snow_w *= 1.0 - smoothstep(0.32, 0.58, slope);
	// Snow lingers in hollows and on shaded faces, exposing rock on wind-scoured ridges.
	snow_w *= mix(0.55, 1.15, n_mid);
	float path_w = smoothstep(0.38, 0.72, v_col.a + (n_mid - 0.5) * 0.28);
	float soil_mask = path_w * (1.0 - sand_w) * (1.0 - rock_w) * (1.0 - snow_w);

	vec3 col = grass;
	col = mix(col, sand, sand_w);
	col = mix(col, dirt, path_w * (1.0 - sand_w * 0.65));
	col = mix(col, cobble, smoothstep(0.58, 0.92, v_col.a) * (1.0 - sand_w * 0.5));
	col = mix(col, rock, rock_w);
	// Wind-scoured ridges and steep faces keep their rock even above the snow line.
	// Use the broad crag mask for this, otherwise high peaks get speckled with
	// high-frequency grey flecks that look like television static at distance.
	float bare_ridge = crag * mix(0.45, 1.0, smoothstep(0.30, 0.72, slope));
	float snow_ribs = smoothstep(0.48, 0.78, fbm2(xz * 0.075 + wp.y * 0.26 + 8.3));
	bare_ridge = max(bare_ridge, snow_ribs * smoothstep(0.48, 0.80, slope) * 0.55);
	col = mix(col, rock, snow_w * bare_ridge * 0.82);
	// Snow is never pure white: it picks up cold sky bounce in shadow and warm sun on lit faces.
	vec3 snow = mix(vec3(0.30, 0.36, 0.46), vec3(0.58, 0.62, 0.68), smoothstep(0.25, 0.82, n_mid * 0.55 + strata * 0.45));
	snow *= mix(0.88, 1.03, fbm2(xz * 0.16 + wp.yy * 0.25));
	snow = mix(snow, snow * vec3(0.86, 0.96, 1.10), smoothstep(0.55, 0.95, slope) * 0.55);
	// Wind-scoured sastrugi in the lee of ridges: faint, low-frequency, and only
	// near the camera so it never shimmers on distant peaks.
	snow *= mix(1.0, 0.94 + 0.12 * vnoise(xz * 0.9 + wp.yy * 0.5), detail_fade * 0.55);
	col = mix(col, snow, snow_w);

	// ---- wet shoreline ----------------------------------------------------
	float wet = 1.0 - smoothstep(0.0, 0.55, wp.y - wl);
	col *= mix(1.0, 0.62, wet);
	// Underwater ground reads cold and dim, never black.
	float under = 1.0 - smoothstep(wl - 3.5, wl, wp.y);
	col = mix(col, col * vec3(0.34, 0.52, 0.56) + vec3(0.01, 0.03, 0.045), under);
	if (under > 0.01 && dist < 95.0 && water_caustic_strength > 0.01) {
		float caustics = caustic_web(xz, TIME);
		float caustic_fade = under * (1.0 - smoothstep(25.0, 95.0, dist));
		col += vec3(0.16, 0.34, 0.27) * caustics * caustic_fade * water_caustic_strength * (1.0 - snow_w);
	}
	float rain_wet = rain_wetness * (1.0 - snow_w) * (1.0 - under);
	col *= mix(1.0, 0.72, rain_wet);
	// Standing water after rain: level ground holds a film that reads darker and
	// glossier than wet soil. It follows the live wetness uniform, so it dries
	// out with the weather instead of staying painted on.
	float puddle = rain_wet * smoothstep(0.58, 0.84, fbm2_fast(xz * 0.42 + 5.9)) * (1.0 - smoothstep(0.05, 0.18, slope));
	col *= mix(1.0, 0.80, puddle);

	// A touch of aerial desaturation with distance helps the fog feel real.
	col = mix(col, col * vec3(0.93, 0.97, 1.02), smoothstep(90.0, 280.0, dist) * 0.5);

	// ---- drifting cloud shadow -------------------------------------------
	// Broad, slow-moving shade keeps meadows from reading as one flat sheet of
	// paint. Ground-only (no extra light or draw call); strength follows the
	// live cloud cover, and it fades out where distance would alias it.
	float cloud_field = fbm2_fast(xz * 0.0055 + vec2(TIME * 0.0021, TIME * 0.0009));
	float cloud_shade = smoothstep(0.42, 0.78, cloud_field) * cloud_shadow_strength;
	col *= 1.0 - cloud_shade * (1.0 - smoothstep(280.0, 520.0, dist));

	ALBEDO = col;
	ROUGHNESS = mix(0.96, 0.42, snow_w * 0.7);
	ROUGHNESS = mix(ROUGHNESS, 0.34, wet * 0.65);
	ROUGHNESS = mix(ROUGHNESS, 0.28, rain_wet * 0.7);
	ROUGHNESS = mix(ROUGHNESS, 0.14, puddle * 0.85);
	SPECULAR = mix(0.18, 0.36, wet + snow_w * 0.4);
	SPECULAR = max(SPECULAR, rain_wet * 0.5);
	SPECULAR = max(SPECULAR, puddle * 0.58);
	METALLIC = 0.0;
	// Soft ambient occlusion in the creases of the land.
	AO = mix(1.0, 0.82, smoothstep(0.25, 0.65, slope));
	AO *= mix(1.0, 0.9, (1.0 - cm) * smoothstep(0.55, 0.9, v_col.a));
	BACKLIGHT = grass * (0.08 + 0.09 * n_mid + 0.22 * golden_light) * grass_detail * (1.0 - rock_w);

	// ---- micro relief -----------------------------------------------------
	// Two-scale normal perturbation, faded with distance so it never aliases.
	float e = 0.22;
	float h0 = fbm2_fast(xz * 1.35);
	float hx = fbm2_fast((xz + vec2(e, 0.0)) * 1.35);
	float hz = fbm2_fast((xz + vec2(0.0, e)) * 1.35);
	float fine_e = 0.11;
	float g0 = vnoise(xz * 9.0);
	float gx = vnoise((xz + vec2(fine_e, 0.0)) * 9.0);
	float gz = vnoise((xz + vec2(0.0, fine_e)) * 9.0);
	vec2 grad = vec2((hx - h0), (hz - h0)) / e;
	grad += vec2((gx - g0), (gz - g0)) / fine_e * 0.35;
	float bump = mix(0.32, 1.35, max(rock_w, snow_w * 0.62));
	// A broad, non-aliasing relief term for distant crags and mountain folds.
	float ef = 2.0;
	float f0 = fbm2_fast(xz * 0.052);
	float fx = fbm2_fast((xz + vec2(ef, 0.0)) * 0.052);
	float fz = fbm2_fast((xz + vec2(0.0, ef)) * 0.052);
	vec2 fgrad = vec2(fx - f0, fz - f0) / ef;
	vec3 tangent_x = vec3(1.0, 0.0, 0.0) - v_nrm * dot(v_nrm, vec3(1.0, 0.0, 0.0));
	if (dot(tangent_x, tangent_x) < 0.001) {
		tangent_x = vec3(0.0, 0.0, 1.0) - v_nrm * dot(v_nrm, vec3(0.0, 0.0, 1.0));
	}
	tangent_x = normalize(tangent_x);
	vec3 bitangent_z = normalize(cross(tangent_x, v_nrm));
	vec3 micro_tangent = texture(terrain_micro_normal, wp.xz * terrain_micro_normal_scale).xyz * 2.0 - 1.0;
	vec3 micro_world = normalize(tangent_x * micro_tangent.x + bitangent_z * micro_tangent.y + v_nrm * micro_tangent.z);
	vec3 soil_world = normalize(tangent_x * soil_normal_tangent.x + bitangent_z * soil_normal_tangent.y + v_nrm * soil_normal_tangent.z);
	vec3 nt = normalize(v_nrm
		+ vec3(-grad.x, 0.0, -grad.y) * bump * detail_fade * 0.16
		+ vec3(-fgrad.x, 0.0, -fgrad.y) * far_relief * 1.55
		+ (micro_world - v_nrm) * detail_fade * terrain_micro_normal_strength
		+ (soil_world - v_nrm) * detail_fade * soil_mask * soil_normal_strength);
	NORMAL = normalize((VIEW_MATRIX * vec4(nt, 0.0)).xyz);
}
