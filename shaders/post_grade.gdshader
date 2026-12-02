// Cinematic grade overlay — vignette, film grain and a faint split-tone wash.
//
// Runs as a full-screen multiply pass under the HUD (CanvasLayer layer 0). It never
// samples the screen texture, so it costs one cheap fill pass instead of a
// back-buffer copy, which matters on integrated GPUs. DayNightCycle drives the
// uniforms so the grade breathes with the time of day: cooler and heavier at night,
// warmer and lighter at golden hour.
shader_type canvas_item;
render_mode unshaded, blend_mul;

uniform vec3 tint : source_color = vec3(1.0, 0.98, 0.94);
uniform float tint_strength : hint_range(0.0, 0.5) = 0.055;
uniform float vignette_strength : hint_range(0.0, 1.2) = 0.42;
uniform float vignette_start : hint_range(0.0, 1.5) = 0.42;
uniform float vignette_end : hint_range(0.5, 2.2) = 1.18;
uniform float grain_strength : hint_range(0.0, 0.25) = 0.05;
uniform float grain_scale : hint_range(0.5, 4.0) = 1.15;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 res = 1.0 / max(SCREEN_PIXEL_SIZE, vec2(0.00001));
	vec2 uv = SCREEN_UV;
	// Aspect-correct radial distance from the screen centre.
	vec2 centered = (uv - 0.5) * vec2(res.x / max(res.y, 1.0), 1.0);
	float d = length(centered) * 1.35;
	float vig = smoothstep(vignette_start, vignette_end, d);

	vec3 grade = mix(vec3(1.0), tint, tint_strength);
	grade *= 1.0 - clamp(vig * vignette_strength, 0.0, 0.85);

	// 24 Hz film grain, sized in screen pixels so it survives the FSR upscale.
	vec2 gp = floor(uv * res * grain_scale);
	float frame = floor(TIME * 24.0);
	float n = hash12(gp + vec2(frame * 37.0, frame * 17.0)) - 0.5;
	grade *= 1.0 - max(n, 0.0) * grain_strength * 2.0;

	COLOR = vec4(max(grade, vec3(0.0)), 1.0);
}
