# Day / Night Cycle + whole-world look (sky, sun, moon, fog, post-processing)
# Real Coder: one place owns the atmosphere. Time of day drives sun/moon direction, sky colours,
# fog, ambient light, lamp/window glow and fireflies.
extends Node3D
class_name DayNightCycle

@export var day_length_seconds: float = 480.0   # 8 real minutes = full day
@export var start_time: float = 0.32            # 0.0 midnight, 0.25 sunrise, 0.5 noon, 0.75 sunset

var time_of_day: float = 0.32
var is_day: bool = true
var quality: int = 1   # 0 low, 1 medium (boot default, matches VisualQualityDirector), 2 high, 3 cinematic (F10/menu)

@onready var sun: DirectionalLight3D = $Sun
var moon: DirectionalLight3D
var twilight_fill: DirectionalLight3D
var world_env: WorldEnvironment
var env: Environment
var sky_mat: ShaderMaterial
var fireflies: CPUParticles3D
var ambient_pollen: CPUParticles3D
var _terrain: TerrainNoise

var _lamp: float = 0.0
var _light_tick: float = 0.0
var _cloud_shadow_last: float = -1.0
var weather_fog_strength: float = 0.0
var weather_cloud_cover: float = 0.08

# Palettes (sRGB) — muted, misty folk-mythic dark fantasy (Soulframe-inspired):
# cool silver-sage horizons, slate-cerulean zeniths, warm amber twilights, and
# deep moonlit teal-indigo nights rather than bright primary storybook tones.
const TOP_DAY := Color(0.10, 0.24, 0.44)
const MID_DAY := Color(0.34, 0.52, 0.63)
const HOR_DAY := Color(0.68, 0.73, 0.67)
const TOP_TWI := Color(0.12, 0.14, 0.26)
const MID_TWI := Color(0.44, 0.33, 0.37)
const HOR_TWI := Color(0.96, 0.55, 0.29)
const TOP_NIGHT := Color(0.012, 0.028, 0.060)
const MID_NIGHT := Color(0.045, 0.085, 0.140)
const HOR_NIGHT := Color(0.065, 0.105, 0.150)

var _cam_attrs: CameraAttributesPractical
var _lut_tex: ImageTexture3D
var _grade_layer: CanvasLayer
var _grade_rect: ColorRect
var _grade_mat: ShaderMaterial
var _grade_tick: float = 0.0
var _day_w: float = 1.0
var _twi_w: float = 0.0
var _night_w: float = 0.0

func _ready() -> void:
	add_to_group("day_night")
	time_of_day = start_time
	world_env = get_node_or_null("../WorldEnvironment")
	_terrain = TerrainNoise.new(GameManager.world_seed)
	_build_environment()
	_build_moon()
	_build_cinematic_grade()
	fireflies = VFX.fireflies(self)
	ambient_pollen = VFX.ambient_drift(self)
	apply_quality(quality)
	_update_visuals()
	_update_cinematic_grade()
	print("[DayNight] Cycle started")

func _build_environment() -> void:
	env = Environment.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	# Leaving this at 1.0 makes ambient_light_energy a no-op (all ambient comes
	# from the sky radiance). 0.72 keeps most of the sky bounce while letting the
	# energy/colour controls lift shadowed architecture out of pure black.
	env.ambient_light_sky_contribution = 0.72
	env.ambient_light_color = Color(0.62, 0.70, 0.78)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_white = 4.6
	# AgX uses its own white point; 16.29 (default) is very flat. A lower white
	# with a little extra contrast reads painterly without crushing the midtones.
	env.tonemap_agx_white = 6.5
	env.tonemap_agx_contrast = 1.32
	env.glow_enabled = true
	env.glow_intensity = 0.78
	env.glow_bloom = 0.13
	env.glow_hdr_threshold = 0.95
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 45.0
	env.fog_depth_end = 340.0
	env.fog_depth_curve = 1.5
	env.fog_density = 0.70
	env.fog_sky_affect = 0.30
	env.fog_aerial_perspective = 0.62
	env.fog_light_energy = 1.10
	env.fog_height = 3.5
	env.fog_height_density = 0.10
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.02
	env.adjustment_contrast = 1.09
	env.adjustment_saturation = 0.90
	_lut_tex = _build_soulframe_lut()
	if _lut_tex != null:
		env.adjustment_color_correction = _lut_tex
	_cam_attrs = CameraAttributesPractical.new()
	_cam_attrs.auto_exposure_enabled = false
	_cam_attrs.dof_blur_far_enabled = false
	_cam_attrs.dof_blur_far_distance = 85.0
	_cam_attrs.dof_blur_far_transition = 70.0
	_cam_attrs.dof_blur_amount = 0.042
	if world_env == null:
		world_env = WorldEnvironment.new()
		world_env.name = "WorldEnvironment"
		get_parent().add_child.call_deferred(world_env)
	world_env.environment = env
	world_env.camera_attributes = _cam_attrs

## Procedural 16^3 filmic split-tone LUT: gently cools deep shadows toward mossy
## slate-teal and warms highlights toward parchment gold. Godot samples
## adjustment_color_correction with a sampler3D (a plain 2D image is treated as a
## 1D LUT), so the table is uploaded as a real 16x16x16 Texture3D.
func _build_soulframe_lut() -> ImageTexture3D:
	var size := 16
	var slices: Array[Image] = []
	for b in range(size):
		var fb := float(b) / 15.0
		var slice := Image.create(size, size, false, Image.FORMAT_RGBA8)
		for g in range(size):
			var fg := float(g) / 15.0
			for r in range(size):
				var fr := float(r) / 15.0
				var luma := fr * 0.2126 + fg * 0.7152 + fb * 0.0722
				var shadow_w := clampf(1.0 - luma * 2.2, 0.0, 1.0)
				var high_w := clampf((luma - 0.55) / 0.45, 0.0, 1.0)
				# Subtle S-curve on luminance
				var sc := clampf(luma * luma * (3.0 - 2.0 * luma), 0.0, 1.0)
				var lift := (sc - luma) * 0.14
				var rr := clampf(fr + lift - shadow_w * 0.022 + high_w * 0.024, 0.0, 1.0)
				var gg := clampf(fg + lift + shadow_w * 0.004 + high_w * 0.012, 0.0, 1.0)
				var bb := clampf(fb + lift + shadow_w * 0.014 - high_w * 0.018, 0.0, 1.0)
				slice.set_pixel(r, g, Color(rr, gg, bb))
		slices.append(slice)
	var lut := ImageTexture3D.new()
	lut.create(Image.FORMAT_RGBA8, size, size, size, false, slices)
	return lut

func _build_moon() -> void:
	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color(0.62, 0.74, 1.0)
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 80.0
	add_child(moon)

	# Warm low-angle fill for dawn/dusk. Without it the sky's mauve ambient
	# lights every surface uniformly and the whole world turns violet.
	twilight_fill = DirectionalLight3D.new()
	twilight_fill.name = "TwilightFill"
	twilight_fill.light_color = Color(1.0, 0.62, 0.38)
	twilight_fill.shadow_enabled = false
	twilight_fill.light_energy = 0.0
	add_child(twilight_fill)

## Full-screen multiply grade that lives below every HUD layer. Vignette, grain
## and a faint warm/cool tint are what make flat screenshots read as painted film.
## No screen-texture read, so it is one cheap fill pass rather than a back-buffer copy.
func _build_cinematic_grade() -> void:
	_grade_layer = CanvasLayer.new()
	_grade_layer.name = "CinematicGrade"
	_grade_layer.layer = 0
	add_child(_grade_layer)
	_grade_rect = ColorRect.new()
	_grade_rect.name = "Grade"
	_grade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grade_rect.color = Color(1, 1, 1, 1)
	_grade_mat = ShaderMaterial.new()
	_grade_mat.shader = load("res://shaders/post_grade.gdshader")
	_grade_rect.material = _grade_mat
	_grade_layer.add_child(_grade_rect)
	_grade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## 0 = low, 1 = medium, 2 = high, 3 = cinematic. Cinematic is intentionally optional.
## Low is the boot tier and must still read as a lit world: sun contact shadows,
## SSAO, bloom, depth fog and the full-screen grade stay on at every tier. FSR2
## replaces MSAA in the project settings, so the 3D buffer can be smaller than
## native without turning to mush.
func apply_quality(q: int) -> void:
	quality = clampi(q, 0, 3)
	# Keep contact SSAO and soft sun penumbra even at Low so ground cover, rocks
	# and architecture never collapse into flat clay.
	env.ssao_enabled = true
	env.ssao_radius = [1.25, 1.55, 1.75, 1.95][quality]
	env.ssao_intensity = [1.45, 1.80, 2.05, 2.30][quality]
	env.ssao_power = 1.55
	env.ssao_detail = 0.55 if quality >= 1 else 0.35
	env.ssao_horizon = 0.09
	env.ssao_sharpness = 0.97
	env.ssao_light_affect = 0.24
	env.ssil_enabled = quality >= 3
	env.ssil_radius = 6.0
	env.ssil_intensity = 0.80
	env.ssr_enabled = quality >= 3
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.18
	env.ssr_fade_out = 2.2
	env.ssr_depth_tolerance = 0.22
	env.glow_enabled = true
	env.glow_intensity = [0.62, 0.72, 0.80, 0.90][quality]
	env.volumetric_fog_enabled = quality >= 1
	env.volumetric_fog_density = [0.0, 0.0042, 0.0070, 0.0100][quality]
	env.volumetric_fog_length = [90.0, 115.0, 150.0, 190.0][quality]
	env.volumetric_fog_anisotropy = 0.84 if quality >= 2 else 0.76
	env.volumetric_fog_ambient_inject = 0.40 if quality >= 3 else 0.30
	env.volumetric_fog_gi_inject = 0.30 if quality >= 3 else 0.0
	env.volumetric_fog_sky_affect = 0.0
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.volumetric_fog_temporal_reprojection_amount = 0.90
	if _cam_attrs:
		_cam_attrs.dof_blur_far_enabled = quality >= 2
		_cam_attrs.dof_blur_amount = 0.05 if quality >= 3 else 0.038
	sun.shadow_enabled = true
	moon.shadow_enabled = quality >= 2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if quality >= 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = [140.0, 190.0, 260.0, 340.0][quality]
	sun.directional_shadow_blend_splits = true
	sun.shadow_blur = [1.35, 1.5, 1.75, 2.0][quality]
	sun.light_angular_distance = [0.35, 0.50, 0.70, 0.90][quality]
	sun.shadow_normal_bias = 1.4
	# FSR2 (set in project settings) replaces MSAA and FXAA: it reconstructs a
	# clean, stable image from the governor's reduced 3D buffer far more cheaply
	# than 4x MSAA did. Setting it here keeps it applied after scene reloads.
	var vp: Viewport = get_viewport()
	if vp:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	# The dungeon replaces the active WorldEnvironment; keep its post effects in sync too.
	if world_env and world_env.environment and world_env.environment != env:
		var active_environment: Environment = world_env.environment
		active_environment.glow_enabled = true
		active_environment.glow_intensity = 0.68 if quality < 3 else 0.86
		active_environment.volumetric_fog_enabled = quality >= 2
		active_environment.volumetric_fog_density = 0.0075 if quality < 3 else 0.011
	_apply_dungeon_light_quality()
	var water_mat: ShaderMaterial = ChunkManager.shared_water_material
	if water_mat:
		var caustic_levels: Array[float] = [0.28, 0.36, 0.46, 0.58]
		water_mat.set_shader_parameter("caustic_strength", caustic_levels[quality])
	var terrain_mat: ShaderMaterial = GameManager.chunk_manager.terrain_material if GameManager.chunk_manager != null else null
	if terrain_mat:
		terrain_mat.set_shader_parameter("water_caustic_strength", [0.14, 0.20, 0.26, 0.34][quality])
	print("[DayNight] Graphics quality: ", ["LOW", "MEDIUM", "HIGH", "CINEMATIC"][quality])

func _apply_dungeon_light_quality() -> void:
	var range_scales: Array[float] = [0.78, 0.90, 1.0, 1.0]
	for light_node in get_tree().get_nodes_in_group("dungeon_quality_light"):
		if not light_node is OmniLight3D:
			continue
		var light: OmniLight3D = light_node
		light.light_energy = float(light.get_meta("quality_base_energy", light.light_energy))
		light.omni_range = float(light.get_meta("quality_base_range", light.omni_range)) * range_scales[quality]
		light.shadow_enabled = bool(light.get_meta("quality_cinematic_shadow", false)) and quality >= 3
	for fill_node in get_tree().get_nodes_in_group("dungeon_corridor_fill_light"):
		if fill_node is OmniLight3D:
			fill_node.visible = quality >= 1

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F10:
		apply_quality((quality + 1) % 4)
		EventBus.toast.emit("Graphics: %s" % ["Low", "Medium", "High", "Cinematic"][quality], "info")

func _process(delta: float) -> void:
	time_of_day = fmod(time_of_day + delta / day_length_seconds, 1.0)
	_update_visuals()
	var player: Node3D = GameManager.player
	if player and fireflies:
		fireflies.global_position = player.global_position + Vector3(0, 2.0, 0)
	if player and ambient_pollen:
		ambient_pollen.global_position = player.global_position + Vector3(0, 3.0, 0)
		ambient_pollen.emitting = quality >= 1 and _day_w > 0.10
	_grade_tick -= delta
	if _grade_tick <= 0.0:
		_grade_tick = 0.25
		_update_cinematic_grade()
	_light_tick -= delta
	if _light_tick <= 0.0:
		_light_tick = 0.1
		_update_night_lights()
	_flicker_lights()

func get_sun_direction() -> Vector3:
	var a: float = (time_of_day - 0.25) * TAU
	return Vector3(cos(a) * 0.85, sin(a), 0.35).normalized()

func _update_visuals() -> void:
	var sd: Vector3 = get_sun_direction()
	var el: float = sd.y

	var day_w: float = smoothstep(0.02, 0.42, el)
	var night_w: float = 1.0 - smoothstep(-0.20, 0.0, el)
	var twi_w: float = clampf(1.0 - day_w - night_w, 0.0, 1.0)
	var norm: float = maxf(day_w + night_w + twi_w, 0.001)
	day_w /= norm
	night_w /= norm
	twi_w /= norm
	_day_w = day_w
	_night_w = night_w
	_twi_w = twi_w

	var top: Color = TOP_DAY * day_w + TOP_TWI * twi_w + TOP_NIGHT * night_w
	var mid: Color = MID_DAY * day_w + MID_TWI * twi_w + MID_NIGHT * night_w
	var hor: Color = HOR_DAY * day_w + HOR_TWI * twi_w + HOR_NIGHT * night_w
	top.a = 1.0
	mid.a = 1.0
	hor.a = 1.0

	# --- Lights ---
	var sun_w: float = smoothstep(-0.03, 0.22, el)
	sun.global_transform = Transform3D(Basis.looking_at(-sd, Vector3.UP), Vector3.ZERO)
	sun.light_energy = 1.85 * sun_w * (1.0 - weather_cloud_cover * 0.48)
	sun.light_color = Color(1.0, 0.46, 0.19).lerp(Color(1.0, 0.90, 0.74), smoothstep(0.0, 0.48, el))
	sun.shadow_enabled = sun_w > 0.02
	sun.visible = sun_w > 0.005
	moon.global_transform = Transform3D(Basis.looking_at(sd, Vector3.UP), Vector3.ZERO)
	moon.light_energy = 0.58 * night_w
	moon.visible = night_w > 0.05
	twilight_fill.global_transform = sun.global_transform
	twilight_fill.light_energy = 0.44 * twi_w
	twilight_fill.light_color = Color(0.96, 0.52, 0.28).lerp(Color(0.98, 0.76, 0.54), smoothstep(0.0, 0.30, el))
	twilight_fill.visible = twi_w > 0.02

	# --- Sky ---
	sky_mat.set_shader_parameter("top_color", top)
	sky_mat.set_shader_parameter("mid_color", mid)
	sky_mat.set_shader_parameter("horizon_color", hor)
	sky_mat.set_shader_parameter("ground_color", hor.darkened(0.40))
	sky_mat.set_shader_parameter("sun_dir", sd)
	sky_mat.set_shader_parameter("sun_color", sun.light_color)
	sky_mat.set_shader_parameter("sun_strength", sun_w)
	sky_mat.set_shader_parameter("twilight_amount", twi_w)
	sky_mat.set_shader_parameter("night_amount", night_w)
	# Faint ritual-green aurora only on clear nights; cloud cover swallows it.
	sky_mat.set_shader_parameter("aurora_strength", clampf(night_w * (1.0 - weather_cloud_cover * 1.8), 0.0, 0.62) * 0.55)
	var cl_lit: Color = Color(0.94, 0.95, 0.91).lerp(Color(0.99, 0.66, 0.44), twi_w).lerp(Color(0.10, 0.13, 0.20), night_w)
	var cl_dark: Color = Color(0.44, 0.50, 0.55).lerp(Color(0.34, 0.24, 0.28), twi_w).lerp(Color(0.030, 0.043, 0.075), night_w)
	sky_mat.set_shader_parameter("cloud_lit", cl_lit)
	sky_mat.set_shader_parameter("cloud_dark", cl_dark)

	# --- Atmosphere ---
	var regional_haze: Color = _get_regional_haze_color()
	# Keep the shared time-of-day sky, while atmospheric perspective picks up a
	# restrained hue from the current territory for stronger regional identity.
	var fog_base: Color = hor.lerp(mid, 0.22).lerp(regional_haze, 0.20)
	env.fog_light_color = fog_base.lerp(sun.light_color, 0.30 * sun_w)
	env.fog_sun_scatter = 0.72 * sun_w
	env.fog_density = lerpf(lerpf(0.58, 0.72, day_w), 1.85, weather_fog_strength)
	# Dawn mist pools low in the valleys; noon lifts it and opens the distance.
	env.fog_height_density = lerpf(0.115, 0.078, day_w) + twi_w * 0.028
	env.fog_aerial_perspective = lerpf(0.55, 0.72, day_w)
	# Restrained ambient floor lets directional key light sculpt terrain and ruins.
	env.ambient_light_color = hor.lerp(mid, 0.30).darkened(0.12)
	env.ambient_light_energy = lerpf(0.56, 0.84, day_w) - twi_w * 0.06 + weather_cloud_cover * 0.08
	env.volumetric_fog_albedo = Color(0.92, 0.94, 0.90).lerp(regional_haze, 0.26).lerp(Color(0.50, 0.62, 0.86), night_w)
	env.volumetric_fog_emission = Color(0, 0, 0)
	env.tonemap_exposure = lerpf(1.32, 0.98, day_w) - twi_w * 0.10
	# Painterly dark-fantasy grade: desaturated natural midtones with gentle dawn/dusk warmth.
	env.adjustment_saturation = lerpf(0.86, 0.92, day_w) + twi_w * 0.08
	env.adjustment_contrast = lerpf(1.08, 1.12, day_w) + twi_w * 0.04
	sky_mat.set_shader_parameter("haze", lerpf(0.34, 0.22, day_w))
	sky_mat.set_shader_parameter("cloud_cover", clampf(0.40 + twi_w * 0.10 - night_w * 0.05 + weather_cloud_cover, 0.0, 0.98))

	# Warm translucent leaf edges whenever the sun sits low in the sky.
	var golden: float = clampf(1.0 - absf(el - 0.11) / 0.30, 0.0, 1.0) * smoothstep(-0.05, 0.02, el)
	var golden_value: float = golden * (1.0 - weather_cloud_cover * 0.8)
	VegetationKit.apply_golden_light(golden_value)
	var chunk_mgr: ChunkManager = GameManager.chunk_manager
	if chunk_mgr != null and chunk_mgr.terrain_material != null:
		chunk_mgr.terrain_material.set_shader_parameter("golden_light", golden_value)

	var water_mat: ShaderMaterial = ChunkManager.shared_water_material
	if water_mat:
		water_mat.set_shader_parameter("day_light", clampf(day_w + twi_w * 0.55, 0.0, 1.0))
		water_mat.set_shader_parameter("sun_dir", sd)
		water_mat.set_shader_parameter("sun_color", sun.light_color)
		water_mat.set_shader_parameter("sun_energy", sun_w)
		water_mat.set_shader_parameter("clarity", lerpf(0.7, 1.15, day_w))

	_update_cloud_shadow()

	_lamp = 1.0 - smoothstep(-0.02, 0.14, el)
	if fireflies:
		fireflies.emitting = _lamp > 0.6 and quality >= 1

	var was_day: bool = is_day
	is_day = el > 0.0
	if was_day != is_day:
		EventBus.day_night_changed.emit(is_day)
		print("[DayNight] Now it is ", "Day" if is_day else "Night")

## Full-screen grade follows the light: warm and gentle by day, cooler and
## deeper-vignetted at night, with a little more grain in the dark.
func _update_cinematic_grade() -> void:
	if _grade_mat == null:
		return
	var warm := Color(1.0, 0.965, 0.905)
	var cool := Color(0.86, 0.93, 1.0)
	var tint: Color = warm.lerp(cool, clampf(_night_w * 0.85 + _twi_w * 0.15, 0.0, 1.0))
	_grade_mat.set_shader_parameter("tint", tint)
	_grade_mat.set_shader_parameter("tint_strength", 0.048 + _twi_w * 0.035 + _night_w * 0.022)
	_grade_mat.set_shader_parameter("vignette_strength", 0.34 + _twi_w * 0.06 + _night_w * 0.16)
	_grade_mat.set_shader_parameter("grain_strength", 0.044 + _night_w * 0.020)

## Ground cloud shade tracks cover: nearly clear skies keep a faint drift,
## overcast and storms deepen the contrast between sunlit and shaded ground.
func _update_cloud_shadow() -> void:
	var value: float = 0.06 + weather_cloud_cover * 0.30
	if absf(value - _cloud_shadow_last) < 0.02:
		return
	_cloud_shadow_last = value
	var chunks: ChunkManager = GameManager.chunk_manager
	if chunks == null or chunks.terrain_material == null:
		return
	chunks.terrain_material.set_shader_parameter("cloud_shadow_strength", value)

func _get_regional_haze_color() -> Color:
	var player: Node3D = GameManager.player
	if player == null or _terrain == null:
		return Color(0.72, 0.80, 0.83)
	var region: String = _terrain.get_region_name(player.global_position.x, player.global_position.z)
	match region:
		"Elyndor Heartlands": return Color(0.55, 0.63, 0.54)
		"Whispering Woods": return Color(0.36, 0.52, 0.45)
		"Mirrorwater Basin": return Color(0.42, 0.58, 0.63)
		"Amberleaf Glade": return Color(0.68, 0.54, 0.36)
		"Ironback Range": return Color(0.52, 0.58, 0.64)
		"Mirefen Wetlands": return Color(0.38, 0.51, 0.46)
		"Sunscorch Expanse": return Color(0.72, 0.60, 0.44)
		"Emberfall Reach": return Color(0.62, 0.42, 0.34)
		"Frostveil Continent": return Color(0.54, 0.64, 0.74)
		_: return Color(0.56, 0.62, 0.62)

func _update_night_lights() -> void:
	BuildingKit.set_night_glow(_lamp)
	for l in get_tree().get_nodes_in_group("night_lights"):
		var light: Light3D = l
		var base: float = light.get_meta("base_energy", 1.5)
		light.light_energy = base * _lamp
		light.visible = _lamp > 0.02

func _flicker_lights() -> void:
	if _lamp < 0.02:
		return
	var t: float = Time.get_ticks_msec() * 0.001
	for l in get_tree().get_nodes_in_group("night_lights"):
		var light: Light3D = l
		var f: float = light.get_meta("flicker", 0.0)
		if f > 0.0:
			var base: float = light.get_meta("base_energy", 1.5)
			var seed_v: float = float(light.get_instance_id() % 97)
			light.light_energy = base * _lamp * (1.0 + f * (sin(t * 9.0 + seed_v) * 0.5 + sin(t * 23.0 + seed_v * 2.0) * 0.5))

func get_time_string() -> String:
	var hours: int = int(time_of_day * 24.0)
	var mins: int = int(fmod(time_of_day * 24.0 * 60.0, 60.0))
	return "%02d:%02d" % [hours, mins]
