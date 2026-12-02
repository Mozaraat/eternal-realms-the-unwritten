// Dungeon pool - stylised still water. Slow rings of cold sheen keep the
// surface readable under torchlight without needing real refraction.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;

uniform vec3 water_color : source_color = vec3(0.035, 0.115, 0.135);
uniform vec3 sheen_color : source_color = vec3(0.30, 0.62, 0.68);
uniform float ripple_scale = 3.0;
uniform float ripple_speed = 0.55;
uniform float glow_strength = 0.55;

void fragment() {
	vec2 p = UV * ripple_scale;
	float t = TIME * ripple_speed;
	float rings = sin(length(p - vec2(1.5)) * 6.0 - t * 2.0 + sin(p.x * 1.7) * 1.2);
	float cross_wave = sin(p.x * 2.1 + t) * sin(p.y * 1.6 - t * 0.7);
	float ripple = smoothstep(0.55, 1.35, rings * 0.65 + cross_wave * 0.6 + 0.5);
	ALBEDO = mix(water_color, sheen_color, 0.18 + ripple * 0.42);
	EMISSION = sheen_color * (0.06 + ripple * glow_strength);
	ROUGHNESS = 0.05;
	METALLIC = 0.25;
	SPECULAR = 0.7;
	ALPHA = 0.94;
}
