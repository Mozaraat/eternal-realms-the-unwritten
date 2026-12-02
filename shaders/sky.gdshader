// Sky — layered painterly atmosphere: four-stop gradient, warm horizon scattering,
// two drifting cloud decks with silver linings, a soft sun disc, twinkling stars,
// a faint milky way and an optional night aurora.
//
// DayNightCycle drives every colour uniform each frame, so dawn, noon, dusk and
// night all read distinctly without any baked sky textures. Everything is procedural
// and resolution-independent; the expensive noise is confined to the sky pixels.
shader_type sky;

uniform vec3 top_color : source_color = vec3(0.12, 0.27, 0.46);
uniform vec3 mid_color : source_color = vec3(0.36, 0.53, 0.63);
uniform vec3 horizon_color : source_color = vec3(0.66, 0.72, 0.67);
uniform vec3 ground_color : source_color = vec3(0.28, 0.31, 0.33);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);       // direction toward the sun
uniform vec3 sun_color : source_color = vec3(1.0, 0.92, 0.75);
uniform float sun_strength = 1.0;
uniform vec3 twilight_color : source_color = vec3(1.0, 0.47, 0.20);
uniform float twilight_amount = 0.0;
uniform float night_amount = 0.0;
uniform float aurora_strength = 0.0;
uniform float cloud_cover = 0.52;
uniform vec3 cloud_lit : source_color = vec3(1.0);
uniform vec3 cloud_dark : source_color = vec3(0.55, 0.62, 0.75);
uniform float cloud_speed = 0.006;
uniform float haze = 0.35;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), u.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = p * 2.07 + vec2(11.7, 5.3);
		a *= 0.5;
	}
	return v;
}
float fbm3(vec2 p) {
	return vnoise(p) * 0.58 + vnoise(p * 2.11 + 5.1) * 0.28 + vnoise(p * 4.37 + 9.4) * 0.14;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun_v = normalize(sun_dir);
	float up = dir.y;
	float sd = clamp(dot(dir, sun_v), 0.0, 1.0);

	// ---- base atmosphere --------------------------------------------------
	vec3 col;
	if (up >= 0.0) {
		// horizon -> mid -> zenith, with a gentle deep-sky darkening near the top
		float g = pow(clamp(up, 0.0, 1.0), 0.46);
		col = mix(horizon_color, mid_color, smoothstep(0.0, 0.30, g));
		col = mix(col, top_color, smoothstep(0.26, 0.92, g));
		col = mix(col, top_color * 0.88, smoothstep(0.80, 1.0, g) * 0.45);
	} else {
		col = mix(horizon_color, ground_color, smoothstep(0.0, 0.22, -up));
	}

	float horizon_band = exp(-abs(up) * 5.2);
	vec3 scatter = sun_color * sun_strength;

	// Broad forward scattering around the sun, strongest near the horizon.
	col += scatter * (0.10 * pow(sd, 5.0) + 0.22 * pow(sd, 26.0) + 0.55 * pow(sd, 170.0));

	// Dusk/dawn warm amber belt on the sun side; cool slate on the anti-solar side.
	col += twilight_color * twilight_amount * horizon_band * (1.25 * pow(sd, 1.6) + 0.18);
	col += vec3(0.10, 0.14, 0.21) * twilight_amount * horizon_band * (1.0 - sd) * 0.55;

	// ---- stars + milky way ------------------------------------------------
	float star_fade = smoothstep(0.01, 0.26, up) * night_amount;
	if (star_fade > 0.001) {
		vec3 sp = dir * 300.0;
		float h = hash13(floor(sp));
		float star = step(0.9972, h);
		float tw = 0.62 + 0.38 * sin(TIME * (1.4 + h * 7.0) + h * 40.0);
		vec3 sc = mix(vec3(1.0, 0.90, 0.78), vec3(0.78, 0.88, 1.0), hash13(floor(sp) + 7.3));
		col += sc * star * tw * star_fade * 1.55;
		// A sparse brighter layer stops the field reading as uniform dust.
		float bright = step(0.99955, hash13(floor(sp * 0.37) + 3.1));
		col += vec3(1.0, 0.96, 0.88) * bright * tw * star_fade * 2.2;
		// Faint galactic band.
		float band = exp(-pow((dir.y + dir.x * 0.55 + 0.12) * 3.4, 2.0));
		col += vec3(0.24, 0.30, 0.42) * band * star_fade * 0.070;
	}

	// ---- aurora -----------------------------------------------------------
	if (night_amount > 0.01 && aurora_strength > 0.001) {
		float band = exp(-pow((up - 0.30) * 3.4, 2.0)) * smoothstep(0.02, 0.18, up);
		vec2 auv = vec2(atan(dir.z, dir.x) * 1.8, up * 2.2);
		float n = fbm3(auv * 1.3 + vec2(TIME * 0.011, TIME * 0.006));
		float curtain = smoothstep(0.50, 0.86, n);
		vec3 ac = mix(vec3(0.05, 0.34, 0.30), vec3(0.30, 0.14, 0.46), smoothstep(0.5, 1.0, n));
		col += ac * band * curtain * aurora_strength * night_amount * 0.55;
	}

	// ---- sun --------------------------------------------------------------
	col += scatter * pow(sd, 380.0) * 0.85;
	float disc = smoothstep(0.99945, 0.99982, sd) + smoothstep(0.99986, 0.99995, sd) * 2.5;
	col += scatter * disc * 9.0;
	// Thin anamorphic flare bar keeps the disc from looking pasted on.
	float flare_band = exp(-abs(up - sun_v.y) * 130.0) * pow(sd, 10.0);
	col += scatter * flare_band * 0.10;

	// ---- moon -------------------------------------------------------------
	vec3 moon_dir = -sun_v;
	float md = clamp(dot(dir, moon_dir), 0.0, 1.0);
	float moon_disc = smoothstep(0.99935, 0.99962, md);
	float moon_craters = 1.0 - smoothstep(0.0, 0.5, abs(hash13(floor(dir * 900.0)) - 0.5));
	col += vec3(0.82, 0.88, 1.0) * moon_disc * (1.7 + moon_craters * 0.4) * night_amount;
	col += vec3(0.24, 0.32, 0.52) * pow(md, 120.0) * 0.30 * night_amount;

	// ---- clouds -----------------------------------------------------------
	if (up > 0.006) {
		vec2 cuv = dir.xz / (up + 0.16);
		vec2 drift = vec2(TIME * cloud_speed, TIME * cloud_speed * 0.38);
		// Main cumulus deck plus a cheap offset sample for self-shadowing.
		float c = fbm(cuv * 0.74 + drift);
		float c2 = fbm3(cuv * 0.74 + drift + sun_v.xz * 0.055 + vec2(3.1, 1.7));
		float detail = vnoise(cuv * 3.4 + drift * 2.1);
		float thresh = 1.0 - cloud_cover;
		float density = smoothstep(thresh - 0.045, thresh + 0.28, c + (detail - 0.5) * 0.09);
		// High wispy cirrus veil.
		float cirrus = fbm3(cuv * 2.5 + drift * 1.9 + vec2(19.0, 6.0));
		float wisps = smoothstep(0.58, 0.90, cirrus) * 0.26 * (1.0 - density * 0.75);
		float lit = clamp(0.46 + (c - c2) * 5.2 + (detail - 0.5) * 0.55, 0.0, 1.0);
		lit = mix(lit, 1.0, smoothstep(0.40, 0.88, c) * 0.30);
		vec3 ccol = mix(cloud_dark, cloud_lit, lit);
		ccol += twilight_color * twilight_amount * 0.50 * pow(sd, 2.0);
		float edge = clamp(density * (1.0 - density) * 4.4, 0.0, 1.0);
		ccol += scatter * edge * pow(sd, 4.0) * 0.55;
		ccol *= 1.0 - smoothstep(0.0, 0.65, -sd) * 0.20;
		float fade = smoothstep(0.006, 0.20, up);
		col = mix(col, mix(horizon_color, ccol, fade), density * 0.90);
		col = mix(col, mix(horizon_color, ccol * 1.06, fade), wisps);
		// Soft sun break through thin cloud.
		col += scatter * (1.0 - density) * pow(sd, 3.0) * 0.06;
	}

	// ---- horizon haze ----------------------------------------------------
	// Rich low-lying atmospheric veil blending distant silhouettes into the sky.
	float haze_band = exp(-abs(up + 0.01) * 13.0);
	col = mix(col, mix(horizon_color, sun_color, 0.18 * sun_strength), haze_band * clamp(haze * 1.4, 0.0, 0.95) * 0.50);

	// Direction-based dither removes gradient banding without a texture lookup.
	col += (hash12(dir.xy * 913.7 + dir.z * 71.3) - 0.5) * 0.0035;

	COLOR = col;
}
