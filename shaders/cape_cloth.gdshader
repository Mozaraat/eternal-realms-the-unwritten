// Animated woven cloth shader for capes and cloaks.
// Pins the collar (VERTEX.y ~ 0) and displaces the lower hem with layered wind
// gusts, sprint drag, and weave normal relief.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 cloth_color : source_color = vec4(0.14, 0.17, 0.15, 1.0);
uniform float move_speed = 0.0;
uniform float wind_strength = 1.0;
uniform float sway_bias = 0.0;
uniform sampler2D weave_normal : hint_normal, repeat_enable, filter_linear_mipmap;

varying float v_pin;

void vertex() {
	// _cape_mesh spans y = 0 (collar) down to y = -length (~ -0.98).
	float pin = clamp(-VERTEX.y / 0.98, 0.0, 1.0);
	v_pin = pin;
	float w = pow(pin, 1.45);
	vec3 world_origin = MODEL_MATRIX[3].xyz;
	float phase = dot(world_origin.xz, vec2(0.41, 0.33));
	float t = TIME;

	float wave_main = sin(t * (2.6 + move_speed * 3.8) + VERTEX.y * 4.5 + VERTEX.x * 5.0 + phase);
	float wave_ripple = sin(t * (5.4 + move_speed * 5.2) + VERTEX.y * 8.5 - VERTEX.x * 6.5 + phase * 1.7);
	float lift = clamp(move_speed * 0.28, 0.0, 0.42);

	VERTEX.z += (lift + (wave_main * 0.045 + wave_ripple * 0.018) * (wind_strength + move_speed * 1.6)) * w;
	VERTEX.x += (sway_bias * 0.16 + wave_ripple * 0.022 * (1.0 + move_speed)) * w;
	VERTEX.y += lift * 0.18 * w;
}

void fragment() {
	vec3 col = cloth_color.rgb;
	// Subtle darkening toward the hem (ground mud/weathering) and collar fold AO.
	col *= mix(1.0, 0.78, pow(v_pin, 1.8) * 0.45);
	ALBEDO = col;
	ROUGHNESS = 0.92;
	SPECULAR = 0.22;
	BACKLIGHT = col * 0.18;
	AO = mix(0.84, 1.0, v_pin);
	NORMAL_MAP = texture(weave_normal, UV * vec2(4.0, 6.0)).rgb;
	NORMAL_MAP_DEPTH = 0.45;
}
