// Local-camera underwater colour treatment. Deliberately uses no screen texture:
// geometry stays visible while depth absorption and moving surface light add mood.
shader_type canvas_item;
render_mode unshaded;

uniform float water_depth : hint_range(0.0, 80.0) = 0.0;
uniform float daylight : hint_range(0.0, 1.0) = 1.0;
uniform float visibility : hint_range(0.4, 1.2) = 1.0;
uniform float detail : hint_range(0.0, 1.0) = 1.0;
uniform float quality_intensity : hint_range(0.5, 1.0) = 1.0;
uniform float strength : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float effective_depth = max(water_depth - 0.35, 0.0) / max(visibility, 0.4);
	float depth_mix = 1.0 - exp(-effective_depth * 0.075);
	vec3 shallow_tint = vec3(0.035, 0.32, 0.30);
	vec3 deep_tint = vec3(0.015, 0.09, 0.22);
	vec3 tint = mix(shallow_tint, deep_tint, depth_mix);

	vec2 centered = UV - vec2(0.5);
	float aspect = max(SCREEN_PIXEL_SIZE.x / max(SCREEN_PIXEL_SIZE.y, 0.0001), 0.5);
	centered.x *= aspect;
	float vignette = smoothstep(0.08, 0.58, dot(centered, centered));

	float t = TIME * 0.45;
	vec2 flow = UV * vec2(10.0, 14.0) + vec2(sin(TIME * 0.11), cos(TIME * 0.09) * 0.4);
	float wave_a = sin(flow.x * 1.6 + sin(flow.y * 1.15 + t) + t);
	float wave_b = sin(flow.y * 1.45 - sin(flow.x * 0.85 - t * 0.8) - t * 0.7);
	float caustic = smoothstep(0.25, 0.95, 0.5 + 0.5 * wave_a * wave_b);
	if (detail > 0.5) {
		vec2 fine_flow = UV * vec2(17.0, 22.0) - vec2(t * 0.35, t * 0.22);
		float fine_wave = sin(fine_flow.x + sin(fine_flow.y * 0.7 + t * 0.6));
		fine_wave *= sin(fine_flow.y * 1.1 - sin(fine_flow.x * 0.8 - t * 0.5));
		caustic = mix(caustic, smoothstep(0.45, 0.98, 0.5 + 0.5 * fine_wave), 0.32);
	}
	caustic *= daylight * (1.0 - depth_mix * 0.72) * (0.3 + detail * 0.7);
	float broad_light = 0.5 + 0.5 * sin(UV.x * 5.0 + sin(UV.y * 4.0 + TIME * 0.13) + TIME * 0.17);

	float absorption = (0.15 + depth_mix * 0.15) * mix(0.62, 1.0, daylight);
	absorption *= clamp(1.1 / visibility, 0.85, 1.6);
	vec3 overlay_color = mix(tint, vec3(0.008, 0.035, 0.08), vignette * 0.45);
	overlay_color = mix(overlay_color, vec3(0.11, 0.42, 0.38), caustic * 0.22);
	float alpha = absorption + vignette * 0.085 + caustic * 0.026 + broad_light * daylight * 0.012;
	alpha = clamp(alpha, 0.0, 0.46) * strength * quality_intensity;
	COLOR = vec4(overlay_color, alpha);
}
