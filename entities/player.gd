# Player - Movement, Aging, Combat, Health, third-person camera
extends CharacterBody3D
class_name Player

# --- Aging System ---
@export var current_age: float = Constants.STARTING_AGE
var previous_age: float = Constants.STARTING_AGE
var _respawning := false

# Growth gates combat. A child can scuffle with rookies but cannot swing a
# greatsword with an adult's force or challenge apex beasts. The bands widen
# with each birthday until the character comes of age at 18.
const MATURITY_STAGES := [
	{"min": 5.0, "name": "Childhood", "damage": 0.35, "taken": 1.4, "max_level": 6, "boss_age": 99.0},
	{"min": 8.0, "name": "Apprentice", "damage": 0.55, "taken": 1.25, "max_level": 14, "boss_age": 99.0},
	{"min": 13.0, "name": "Youth", "damage": 0.75, "taken": 1.12, "max_level": 24, "boss_age": 16.0},
	{"min": 16.0, "name": "Young Adult", "damage": 0.9, "taken": 1.0, "max_level": 36, "boss_age": 16.0},
	{"min": 18.0, "name": "Adult", "damage": 1.0, "taken": 1.0, "max_level": 70, "boss_age": 16.0},
	{"min": 60.0, "name": "Elder", "damage": 0.92, "taken": 1.08, "max_level": 70, "boss_age": 16.0},
]

func maturity_stage() -> Dictionary:
	var chosen: Dictionary = MATURITY_STAGES[0]
	for stage_variant in MATURITY_STAGES:
		var stage: Dictionary = stage_variant
		if current_age >= float(stage.get("min", 0.0)):
			chosen = stage
	return chosen

func maturity_stage_name() -> String:
	return str(maturity_stage().get("name", "Adult"))

func combat_power_mult() -> float:
	return float(maturity_stage().get("damage", 1.0))

func maturity_vulnerability() -> float:
	return float(maturity_stage().get("taken", 1.0))

## Apex creatures are a hard wall for the young: the danger allowance grows
## with age, and bosses/colossi only accept a challenger who has reached 16.
func can_challenge(target: Monster) -> bool:
	if target == null or not is_instance_valid(target):
		return true
	var stage: Dictionary = maturity_stage()
	if (target.is_boss or target.is_in_group("colossal_beast")) and current_age < float(stage.get("boss_age", 16.0)):
		return false
	if target.level <= 0:
		return true
	# Age caps strength, not player level: a gifted child still cannot fell an adult-tier beast.
	return target.level <= int(stage.get("max_level", 4))

# --- Movement ---
@export var walk_speed: float = Constants.PLAYER_WALK_SPEED
@export var jump_velocity: float = Constants.PLAYER_JUMP_VELOCITY
var gravity: float = Constants.PLAYER_GRAVITY
var is_running: bool = false
var is_swimming: bool = false
var dungeon_water_factor: float = 1.0
# Fall damage: heights above FALL_SAFE_HEIGHT hurt unless agility/constitution
# carry the landing.
const FALL_SAFE_HEIGHT: float = 4.2
const FALL_DAMAGE_PER_METER: float = 0.05
var _airborne: bool = false
var _fall_from_y: float = 0.0
var is_stealthed: bool = false
var _stealth_training_clock: float = 0.0
var _stealth_strike_pending: bool = false
var selected_element: String = "fire"
var _selected_element_index: int = 0
var _spell_cooldown: float = 0.0

# --- Combat ---
@export var attack_damage: float = Constants.BASE_MELEE_DAMAGE
var can_attack: bool = true
var _combat_combo_count: int = 0
var _combat_combo_timer: float = 0.0
var _attack_buffer: float = 0.0
var attack_cooldown: float = Constants.ATTACK_COOLDOWN
var _heavy_cooldown: float = 0.0
var _heavy_buffer: float = 0.0
var _heavy_swing_pending: bool = false
var _kick_cooldown: float = 0.0
var _sanctuary_warn_cd: float = 0.0
var _attack_held: bool = false
var _attack_hold_t: float = 0.0
var _attack_style_current: String = "slash"
var _pending_technique: String = ""
const HEAVY_CHARGE_MIN: float = 0.3
const HEAVY_CHARGE_MAX: float = 0.85
var _dodge_cooldown: float = 0.0
var _dodge_window: float = 0.0
var _dodge_direction: Vector3 = Vector3.ZERO
var guarding: bool = false
var guard_stamina: float = 100.0
var _guard_time: float = 0.0
# Seconds of combat readiness left. Settles back to a relaxed stance when the
# player stops fighting, which is what townsfolk and gate guards react to.
var _weapon_ready_t: float = 0.0
var _riposte_ready: bool = false
# How the last incoming hit was met. apply_knockback reads this so a guard,
# parry or dodge actually keeps the player planted instead of being shoved.
var _last_hit_outcome: String = "hit"
var _stagger_t: float = 0.0
var _shake_strength: float = 0.0
var _shake_clock: float = 0.0
var _weak_hint_clock: float = 0.0

# --- Nodes ---
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var model: CharacterModel = $Model
@onready var collision: CollisionShape3D = $CollisionShape3D
@onready var health: HealthComponent = $HealthComponent
@onready var skills: SkillSystem = $SkillSystem

# Mouse look
var mouse_sensitivity: float = 0.0025
var pitch: float = -0.15
var focus_target: Node = null
var _focus_prompt: String = ""

var _cam_dist: float = 4.6
var _kb: Vector3 = Vector3.ZERO
var _invuln: float = 0.0
var _since_damage: float = 99.0
var _swing_side: float = 1.0
var _attack_impact_generation: int = 0
var _attack_impact_resolved: bool = false
var _noise: TerrainNoise = null
var _push_sphere: SphereShape3D = null
var _push_query: PhysicsShapeQueryParameters3D = null

# --- Cached scene lookups ---
# The environment root, dungeon system and interaction scan used to be resolved
# from scene groups several times per physics tick. These caches keep the same
# behaviour while avoiding repeated tree scans and string hashes every frame.
var _env_world: Node = null
var _dungeon_node: Node = null
var _dungeon_probe_ms: int = 0
var _focus_clock: float = 0.0
var _framing_clock: float = 0.0
var _colossal_presence: float = 0.0
var _landmark_presence: float = 0.0

# --- Gathering ---
var gather_ratio: float = -1.0           # 0..1 while gathering, -1 otherwise (HUD reads this)
var gather_text: String = ""
var _gather_node: Node = null
var _gather_t: float = 0.0

# --- Zones / exploration ---
var current_zone: String = ""
var _zone_timer: float = 0.0
var _walked: float = 0.0
var _last_pos: Vector3 = Vector3.ZERO
var _step_distance: float = 0.0
var _camera_bob_clock: float = 0.0
var _camera_base_y: float = 1.55
var _scale_fov_bonus: float = 0.0

# Internal energy is cultivated through stillness and controlled circulation.
var spiritual_energy: float = 30.0
var max_spiritual_energy: float = 30.0
var _cultivation_clock: float = 0.0
var _cultivating: bool = false
var _cultivation_ring: MeshInstance3D
var _network_cultivation_clock: float = 0.0

const DAMAGE_NUMBER_SCENE = preload("res://ui/damage_number.tscn")

func _ready() -> void:
	add_to_group("player")
	GameManager.register_player(self)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	health.died.connect(_on_died)
	model.build({
		"asset": "elf",
		"skin": CharacterModel.SKIN_TONES[1],
		"hair": Color(0.22, 0.14, 0.09),
		"hair_style": "short",
		"shirt": Color(0.16, 0.48, 0.60),
		"pants": Color(0.36, 0.26, 0.18),
		"boots": Color(0.22, 0.14, 0.09),
		"accent": Color(0.90, 0.72, 0.28),
		"held": _held_visual_for_equipment(),
	})
	model.attack_impact.connect(_on_attack_impact)
	model.gather_strike.connect(_on_gather_strike)
	spring_arm.spring_length = _cam_dist
	spring_arm.collision_mask = Constants.LAYER_WORLD
	var sphere := SphereShape3D.new()
	sphere.radius = 0.25
	spring_arm.shape = sphere
	spring_arm.margin = 0.1
	spring_arm.add_excluded_object(get_rid())
	camera_pivot.rotation.x = pitch
	refresh_age_visuals()
	_build_cultivation_visual()
	print("[Player] Spawned at age %.1f with %.0f HP" % [current_age, health.current_health])
	skills.rank_up.connect(_on_rank_up)
	PlayerData.title_changed.connect(refresh_stats)
	PlayerData.equipment_changed.connect(_on_equipment_changed)
	_last_pos = global_position
	await get_tree().process_frame
	for grp in ["game_menu", "station_panel"]:
		var ui: Node = get_tree().get_first_node_in_group(grp)
		if ui and ui.has_method("set_skill_system"):
			ui.set_skill_system(skills)
	refresh_stats()
	health.current_health = health.max_health
	health.health_changed.emit(health.current_health, health.max_health)

func _exit_tree() -> void:
	GameManager.unregister_player(self)

func refresh_age_visuals() -> void:
	var s: float = model.set_age(current_age)
	assert(s > 0.0, "age scaling must stay positive")
	assert(collision.shape is CapsuleShape3D, "player collision must be a capsule")
	var cap: CapsuleShape3D = collision.shape
	cap.radius = 0.35 * s
	cap.height = maxf(1.6 * s, cap.radius * 2.0 + 0.05)
	collision.position.y = cap.height * 0.5
	_camera_base_y = 1.45 * s + 0.1
	camera_pivot.position.y = _camera_base_y

## Max health etc. come from skills (Vitality) and titles.
func refresh_stats() -> void:
	if skills == null or health == null:
		return
	var ratio: float = health.get_health_percent() if health.max_health > 0.0 else 1.0
	health.max_health = skills.max_health()
	health.current_health = clampf(health.max_health * ratio, 0.0, health.max_health) if not health.is_dead else 0.0
	health.health_changed.emit(health.current_health, health.max_health)

func guard_stamina_max() -> float:
	return skills.guard_stamina_max() if skills != null else 100.0

func _on_rank_up(skill_id: String, rank_name: String) -> void:
	if skill_id == "vitality" or skill_id == "constitution":
		refresh_stats()
		if skill_id == "vitality" and rank_name == "Adept":
			PlayerData.grant_title("Unyielding")

func on_level_up(_gained_levels: int = 1) -> void:
	refresh_stats()
	if health != null and not health.is_dead:
		health.current_health = health.max_health
		health.health_changed.emit(health.current_health, health.max_health)
	if skills != null:
		skills.grant_combat_insight(maxi(_gained_levels, 1), "character level %d" % PlayerData.level)
	VFX.impact_ring(self, global_position + Vector3(0, 0.05, 0), Color(1.0, 0.85, 0.4), 2.4)
	VFX.burst(get_parent(), global_position + Vector3(0, 1.0, 0), Color(1.0, 0.84, 0.4), 26, 5.0, 0.08)

# ---------------------------------------------------------------------------
# Input
# ---------------------------------------------------------------------------
func _input(event: InputEvent) -> void:
	if health.is_dead:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not GameManager.input_locked:
		rotate_y(-event.relative.x * mouse_sensitivity)
		pitch = clampf(pitch - event.relative.y * mouse_sensitivity, -1.2, 0.9)
		camera_pivot.rotation.x = pitch

	if event is InputEventMouseButton and event.pressed and not GameManager.input_locked:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cam_dist = clampf(_cam_dist - 0.4, 1.8, 9.0)
			spring_arm.spring_length = _cam_dist
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cam_dist = clampf(_cam_dist + 0.4, 1.8, 9.0)
			spring_arm.spring_length = _cam_dist

	if event.is_action_pressed("ui_cancel") and not GameManager.input_locked and not _fishing_busy():
		# Free-cursor toggle only when no panel owns the UI lock.
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	# Quick actions — InputMap first, physical key fallback
	if event.is_pressed() and not event.is_echo() and not GameManager.input_locked and not _fishing_busy():
		if event.is_action_pressed("quick_potion") or (event is InputEventKey and UIKit.event_key(event) == KEY_Q):
			PlayerData.use_first_potion()
		elif event.is_action_pressed("quick_fish") or (event is InputEventKey and UIKit.event_key(event) == KEY_B):
			_try_fish()
		elif (event.is_action_pressed("stealth") or (event is InputEventKey and UIKit.event_key(event) == KEY_V)) and not is_swimming and not (event is InputEventKey and event.shift_pressed):
			_toggle_stealth()
		elif event.is_action_pressed("cast_spell") or (event is InputEventKey and UIKit.event_key(event) == KEY_Z):
			_cast_elemental_spell()
		elif event.is_action_pressed("cycle_element") or (event is InputEventKey and UIKit.event_key(event) == KEY_X):
			_cycle_element()
		elif event.is_action_pressed("cycle_path") or (event is InputEventKey and UIKit.event_key(event) == KEY_Y):
			_cycle_cultivation_path()
		elif event.is_action_pressed("breakthrough") or (event is InputEventKey and UIKit.event_key(event) == KEY_O):
			_attempt_cultivation_breakthrough()
		elif event is InputEventKey and UIKit.event_key(event) == KEY_F5:
			SaveSystem.save_game()
		elif event is InputEventKey and UIKit.event_key(event) == KEY_F9:
			SaveSystem.load_game()

func _toggle_stealth() -> void:
	is_stealthed = not is_stealthed
	if model:
		model.set_stealth_stance(is_stealthed)
	if is_stealthed:
		EventBus.toast.emit("You lower your stance and move quietly — reduced noise and detection", "info")
	else:
		_stealth_training_clock = 0.0
		EventBus.toast.emit("You rise from your crouch", "info")

func _cycle_element() -> void:
	var elements: Array[String] = SkillSystem.ELEMENTS
	if elements.is_empty():
		return
	_selected_element_index = posmod(_selected_element_index + 1, elements.size())
	selected_element = elements[_selected_element_index]
	EventBus.toast.emit("Attuned element: %s — %s" % [selected_element.capitalize(), skills.get_elemental_form(selected_element)], "info")

func _cycle_cultivation_path() -> void:
	if not CultivationDiscovery.is_cultivation_unlocked():
		EventBus.toast.emit("Cultivation is not a selectable discipline. Discover a method and earn recognition first.", "info")
		return
	var path_name: String = skills.cycle_cultivation_path(1)
	if path_name == "":
		EventBus.toast.emit("Cultivation paths reveal themselves through practice. Train a discipline first.", "info")
	else:
		EventBus.toast.emit("Active cultivation path: %s" % path_name, "levelup")

func _attempt_cultivation_breakthrough() -> void:
	if not CultivationDiscovery.is_cultivation_unlocked():
		EventBus.toast.emit("You have not discovered a legitimate cultivation method.", "warning")
		return
	if not is_on_floor() or is_swimming or Vector2(velocity.x, velocity.z).length() > 0.35:
		EventBus.toast.emit("A breakthrough requires stillness. Hold C to settle your circulation.", "warning")
		return
	var requirement: Dictionary = skills.breakthrough_requirement()
	if not bool(requirement.get("available", false)):
		EventBus.toast.emit(str(requirement.get("reason", "Your foundation is not ready.")), "warning")
		return
	if spiritual_energy < max_spiritual_energy * 0.8:
		EventBus.toast.emit("The spirit sea must be at least 80% full before a breakthrough.", "warning")
		return
	var cost: float = max_spiritual_energy * 0.65
	spiritual_energy = maxf(spiritual_energy - cost, 0.0)
	var stability: float = clampf(0.68 + skills.get_value("cultivation") * 0.002 + skills.meridian_count() * 0.018, 0.68, 0.94)
	var success: bool = randf() <= stability
	skills.complete_breakthrough(success)
	if success:
		max_spiritual_energy += 8.0 + float(skills.meridian_count()) * 1.5
		spiritual_energy = minf(max_spiritual_energy, spiritual_energy + max_spiritual_energy * 0.28)
		EventBus.toast.emit("突破  ·  Realm advanced: %s" % skills.cultivation_realm_name(), "levelup")
		EventBus.activity.emit("Broke through into %s" % skills.cultivation_realm_name(), "cultivation")
		if skills.cultivation_realm_index() == 1:
			EventBus.toast.emit("Spiritual root awakened: %s" % str(skills.cultivation_state.get("spiritual_root", "Balanced Root")), "levelup")
	else:
		EventBus.toast.emit("The breakthrough faltered. Your realm remains stable; rebuild your spirit and try again.", "warning")

func _cast_elemental_spell() -> void:
	if _sanctuary_blocks_violence():
		return
	if _spell_cooldown > 0.0 or guarding or is_swimming or health.is_dead:
		return
	var element: String = selected_element
	var skill_id: String = str(SkillSystem.ELEMENT_SKILLS.get(element, "fire_affinity"))
	var affinity: float = skills.get_value(skill_id)
	var spell_tier: int = 2 if affinity >= 25.0 else (1 if affinity >= 8.0 else 0)
	var cost: float = 7.5 + minf(affinity * 0.04, 2.0) + float(spell_tier) * 1.2
	if skills.is_cultivation_technique_active("meridian_spiral"):
		cost *= 0.86
	if spiritual_energy < cost:
		EventBus.toast.emit("Insufficient spiritual energy. Hold C while still to cultivate.", "warning")
		return
	var form_name: String = skills.get_elemental_form(element)
	var root_bonus: float = skills.elemental_root_multiplier(element)
	var realm_bonus: float = 1.0 + float(skills.cultivation_realm_index()) * 0.055
	var tier_damage: float = 1.0 + float(spell_tier) * 0.12
	var technique_bonus: float = 1.0
	if skills.is_cultivation_technique_active("meridian_spiral"):
		technique_bonus *= 1.12
	var element_technique: String = str({"fire":"flame_resonance", "water":"tide_recovery", "wind":"gale_footwork", "earth":"stone_heart", "lightning":"storm_chain", "ice":"frost_prison"}.get(element, ""))
	if element_technique != "" and skills.is_cultivation_technique_active(element_technique):
		technique_bonus *= 1.14
	if element == "water" and skills.is_cultivation_technique_active("tide_recovery"):
		technique_bonus *= 1.18
	var damage_value: float = (15.0 + affinity * 0.9 + skills.get_value("elemental_magic") * 0.38 + skills.get_value("cultivation") * 0.32) * root_bonus * realm_bonus * tier_damage * technique_bonus * PlayerData.level_damage_mult()
	var echo_cast: bool = Arcanist.on_element_cast(self, element)
	damage_value *= Arcanist.spell_damage_mult(self)
	if echo_cast:
		EventBus.activity.emit("Attunement at full — the spell will echo", "cultivation")
	var range_value: float = 28.0 + minf(affinity * 0.12, 8.0)
	if model:
		model.play_cast()
	if MMORPGNetwork.is_online() and not multiplayer.is_server():
		MMORPGNetwork.request_elemental_spell(global_position, -global_transform.basis.z.normalized(), range_value, damage_value, cost, skill_id)
		spiritual_energy -= cost
		_spell_cooldown = maxf(0.48, 0.92 - affinity * 0.004)
		is_stealthed = false
		model.set_stealth_stance(false)
		EventBus.toast.emit("%s — %s Form" % [form_name, ["Foundation", "Adept", "Master"][spell_tier]], "info")
		return
	var projectile := Node3D.new()
	projectile.set_script(load("res://entities/projectile.gd"))
	projectile.set("travel_direction", -global_transform.basis.z.normalized())
	projectile.set("source", self)
	projectile.set("damage", damage_value)
	projectile.set("max_distance", range_value)
	projectile.set("projectile_kind", "elemental")
	projectile.set("spell_element", element)
	projectile.set("spell_name", form_name)
	var power_bonus: float = 1.15 if element_technique != "" and skills.is_cultivation_technique_active(element_technique) else 1.0
	projectile.set("spell_power", (1.0 + affinity * 0.012) * power_bonus)
	projectile.set("spell_tier", spell_tier)
	projectile.set("echo_damage_ratio", Arcanist.ECHO_RATIO if echo_cast else 0.0)
	get_tree().current_scene.add_child(projectile)
	projectile.global_position = global_position + Vector3.UP * 1.25 - global_transform.basis.z * 0.85
	spiritual_energy -= cost
	_spell_cooldown = maxf(0.48, 0.92 - affinity * 0.004)
	is_stealthed = false
	model.set_stealth_stance(false)
	VFX.burst(self, global_position + Vector3.UP * 1.0, _element_color(element), 10, 2.4, 0.045)
	skills.train("elemental_magic", 0.16, true)
	skills.train(skill_id, 0.22, true)
	skills.train("cultivation", 0.045, true)
	skills.refresh_meridian_unlocks()
	EventBus.toast.emit("%s — %s Form" % [form_name, ["Foundation", "Adept", "Master"][spell_tier]], "info")
	EventBus.activity.emit("Shaped %s with %s" % [form_name, element.capitalize()], "cultivation")

func _element_color(element: String) -> Color:
	match element:
		"fire": return Color(1.0, 0.32, 0.08)
		"water": return Color(0.18, 0.62, 1.0)
		"wind": return Color(0.6, 0.95, 0.76)
		"earth": return Color(0.72, 0.54, 0.31)
		"lightning": return Color(0.95, 0.86, 0.22)
		"ice": return Color(0.55, 0.88, 1.0)
	return Color(0.72, 0.62, 1.0)

func get_stealth_detection_multiplier() -> float:
	if not is_stealthed:
		return 1.0
	var trained: float = skills.get_value("stealth") if skills and skills.values.has("stealth") else 0.0
	var detection: float = clampf(0.48 - trained * 0.002, 0.2, 0.48)
	if skills.is_cultivation_technique_active("shadow_breath"):
		detection *= 0.78
	return detection

func _try_fish() -> void:
	var fs: Node = get_tree().get_first_node_in_group("fishing")
	if fs and fs.has_method("try_fish"):
		fs.try_fish(self)
	else:
		EventBus.toast.emit("Cannot fish here", "warning")

# UI may consume click events, so the attack action is polled in physics below.
# Keep this event path limited to cursor capture to avoid dispatching one swing twice.
func _fishing_busy() -> bool:
	var session: Node = get_tree().get_first_node_in_group("fishing")
	return session != null and bool(session.get("fishing_active"))

func _unhandled_input(event: InputEvent) -> void:
	if health.is_dead:
		if event.is_action_pressed("respawn") or (event is InputEventKey and event.pressed and not event.echo and UIKit.event_key(event) == KEY_R):
			respawn_at_sanctuary()
			get_viewport().set_input_as_handled()
		return
	if GameManager.input_locked or _fishing_busy():
		return
	if event.is_action_pressed("attack"):
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("interact"):
		if event is InputEventKey and (event as InputEventKey).shift_pressed and _try_interact_alt():
			return
		_try_interact()
	elif event.is_action_pressed("tame_mount"):
		TamingMountSystem.handle_mount_input(self)
	elif event.is_action_pressed("mount_care"):
		TamingMountSystem.care_active()
	elif event.is_action_pressed("mount_saddle"):
		TamingMountSystem.equip_tack("saddle")
	elif event.is_action_pressed("mount_armor"):
		TamingMountSystem.equip_tack("armor")
	elif event.is_action_pressed("mount_breed"):
		TamingMountSystem.breed_active()
	elif event.is_action_pressed("mount_next"):
		TamingMountSystem.select_next_companion()
	elif event.is_action_pressed("appraise") or (event is InputEventKey and event.pressed and not event.echo and UIKit.event_key(event) == KEY_P):
		AppraisalSystem.appraise(self)
	elif event.is_action_pressed("dodge"):
		_try_dodge()
	elif event.is_action_pressed("kick"):
		_try_kick()

# ---------------------------------------------------------------------------
# Physics
# ---------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	# Poll the action as the single attack path. This also preserves clicks consumed
	# by full-screen HUD Controls; the UI lock prevents attacks inside menus/dialogue.
	# A live fishing session owns the mouse button for reeling.
	var fighting_locked: bool = GameManager.input_locked or _fishing_busy()
	if not fighting_locked and Input.is_action_just_pressed("attack"):
		_try_attack()
	gravity = PhysicalWorldSystem.gravity_at(global_position)
	_invuln = maxf(_invuln - delta, 0.0)
	_spell_cooldown = maxf(_spell_cooldown - delta, 0.0)
	_dodge_window = maxf(_dodge_window - delta, 0.0)
	_dodge_cooldown = maxf(_dodge_cooldown - delta, 0.0)
	_combat_combo_timer = maxf(_combat_combo_timer - delta, 0.0)
	_attack_buffer = maxf(_attack_buffer - delta, 0.0)
	_heavy_cooldown = maxf(_heavy_cooldown - delta, 0.0)
	_heavy_buffer = maxf(_heavy_buffer - delta, 0.0)
	_kick_cooldown = maxf(_kick_cooldown - delta, 0.0)
	_sanctuary_warn_cd = maxf(_sanctuary_warn_cd - delta, 0.0)
	_weapon_ready_t = maxf(_weapon_ready_t - delta, 0.0)
	_stagger_t = maxf(_stagger_t - delta, 0.0)
	# A quick click swings immediately; holding the attack a moment and releasing
	# adds a committed heavy blow. Overshooting the charge window cancels it so
	# resting a finger on the button never fires by accident.
	var attack_held_now: bool = not fighting_locked and not health.is_dead and not guarding and Input.is_action_pressed("attack")
	if attack_held_now:
		_attack_hold_t += delta
	elif _attack_held:
		if _attack_hold_t >= HEAVY_CHARGE_MIN and _attack_hold_t <= HEAVY_CHARGE_MAX:
			_heavy_buffer = 0.9
		_attack_hold_t = 0.0
	_attack_held = attack_held_now
	if _heavy_buffer > 0.0 and can_attack and not guarding and not GameManager.input_locked:
		_heavy_buffer = 0.0
		_try_heavy_attack()
	if _attack_buffer > 0.0 and can_attack and not GameManager.input_locked:
		_attack_buffer = 0.0
		_try_attack()
	guarding = Input.is_action_pressed("guard") and not GameManager.input_locked and not is_swimming and guard_stamina > 0.5
	_guard_time = _guard_time + delta if guarding else 0.0
	if model:
		model.set_guard_stance(guarding)
	if guarding:
		guard_stamina = maxf(guard_stamina - 19.0 * delta, 0.0)
		_weapon_ready_t = maxf(_weapon_ready_t, 1.5)
	else:
		var recovery: float = (12.0 if is_on_floor() else 7.0) * skills.guard_recovery_mult()
		guard_stamina = minf(guard_stamina_max(), guard_stamina + recovery * delta)
	_update_camera_feedback(delta)
	_weak_hint_clock = maxf(_weak_hint_clock - delta, 0.0)
	if _weak_hint_clock <= 0.0:
		_weak_hint_clock = 0.2
		_refresh_weak_spot_hint()
	if _combat_combo_timer <= 0.0:
		_combat_combo_count = 0
	_since_damage += delta
	if health.is_dead:
		velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
		if not is_on_floor():
			velocity.y -= gravity * delta
		move_and_slide()
		return
	_handle_aging(delta)
	_process_cultivation(delta)
	_handle_movement(delta)
	_update_gather(delta)
	_update_focus(delta)
	_update_zone(delta)
	_check_fell_out_of_world()
	if MMORPGNetwork.is_online():
		MMORPGNetwork.publish_local_player(global_position, rotation.y)
	if _since_damage > 6.0 and health.current_health < health.max_health and (not MMORPGNetwork.is_online() or multiplayer.is_server()):
		health.heal(2.0 * delta)

func _handle_aging(_delta: float) -> void:
	var new_age: float = Constants.STARTING_AGE + GameManager.get_game_time_years()
	assert(new_age >= 0.0, "game age cannot go negative")
	if int(new_age) > int(current_age):
		previous_age = current_age
		current_age = new_age
		EventBus.player_aged.emit(current_age, previous_age)
		_on_age_up()
	else:
		current_age = new_age
	if current_age >= skills.lifespan_years() and not health.is_dead:
		PlayerData.stats["death_cause"] = "old_age"
		health.take_damage(health.current_health, null)

func _on_age_up() -> void:
	print("[Player] Birthday! Now age %.0f" % current_age)
	EventBus.toast.emit("Happy birthday! You are now %d" % int(current_age), "levelup")
	_announce_maturity_milestones()
	refresh_age_visuals()
	var decayed: int = skills.apply_ageing(current_age)
	if decayed > 0:
		EventBus.toast.emit("Age has softened %d physical disciplines" % decayed, "info")
		refresh_stats()

func _announce_maturity_milestones() -> void:
	var messages := {
		8: "You can now train with real weapons. Apprentice years begin.",
		13: "Youth: seasoned beasts are no longer beyond your reach.",
		16: "Young adult: the great beasts will now answer your challenge.",
		18: "You have come of age. Full adult strength is yours.",
	}
	for milestone in [8, 13, 16, 18]:
		if previous_age < float(milestone) and current_age >= float(milestone):
			var line: String = str(messages[milestone])
			EventBus.toast.emit(line, "levelup")
			EventBus.activity.emit("Maturity milestone — %s" % line, "life")

## Saved positions and terrain edits (settlement flattening, hydrology erosion)
## can leave the capsule below the current surface, where a trimesh collision
## traps it: vertical motion is blocked and gravity keeps accumulating. Lift the
## player back onto the live ground instead of leaving them stuck.
func _resolve_ground_embedding() -> void:
	var ground: float = GameManager.ground_height(global_position.x, global_position.z)
	if global_position.y < ground - 0.1:
		global_position.y = ground + 0.05
		velocity.y = maxf(velocity.y, 0.0)

## Cached lookup for the persistent environment root (climbing, water, caves).
func environment_world() -> Node:
	if _env_world == null or not is_instance_valid(_env_world):
		_env_world = get_tree().get_first_node_in_group("environment_world")
	return _env_world

## Cached dungeon system lookup. DungeonSystem stays alive for the whole session
## and only joins/leaves the "dungeon_active" group, so its group bit is read
## directly instead of scanning the tree every physics tick.
func active_dungeon() -> Node:
	if _dungeon_node != null and is_instance_valid(_dungeon_node):
		return _dungeon_node if _dungeon_node.is_in_group("dungeon_active") else null
	var now: int = Time.get_ticks_msec()
	if now < _dungeon_probe_ms:
		return null
	_dungeon_probe_ms = now + 250
	_dungeon_node = get_tree().get_first_node_in_group("dungeon")
	if _dungeon_node == null:
		_dungeon_node = get_tree().get_first_node_in_group("dungeon_active")
	if _dungeon_node != null and _dungeon_node.is_in_group("dungeon_active"):
		return _dungeon_node
	return null

func _handle_movement(delta: float) -> void:
	var locked: bool = GameManager.input_locked
	var input_dir := Vector2.ZERO
	if not locked:
		input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction: Vector3 = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	var environment_for_climb := environment_world()
	if environment_for_climb and environment_for_climb.has_method("is_player_climbing") and environment_for_climb.is_player_climbing(self):
		environment_for_climb.update_climbing(self, input_dir, delta)
		# The climb controller owns physics and faces the player away from the
		# trunk; turn only the visual back toward the climbing surface.
		if model:
			model.rotation.y = lerp_angle(model.rotation.y, PI, clampf(delta * 10.0, 0.0, 1.0))
			model.set_motion(absf(input_dir.y), "climb")
		if not locked and Input.is_action_just_pressed("jump"):
			environment_for_climb.end_climbing(self, true)
			model.set_motion(0.0, "fall")
		return

	# Dungeon floors live far below the overworld water plane. Treating their
	# negative Y position as deep water applied buoyancy and made the player float.
	var in_dungeon: bool = active_dungeon() != null
	var inside_cave: bool = bool(get_meta("inside_cave", false))
	if not in_dungeon and not inside_cave:
		_resolve_ground_embedding()
	var surface_level: float = TideSystem.level_at(global_position.x, global_position.z) if is_instance_valid(TideSystem) else Constants.WATER_LEVEL
	var depth: float = 0.0 if in_dungeon or inside_cave else surface_level - global_position.y
	var environment := environment_world()
	var landmark_water: bool = environment != null and environment.has_method("is_in_water") and environment.is_in_water(global_position)
	if landmark_water: depth = maxf(depth, 2.0)
	is_swimming = not in_dungeon and not inside_cave and (depth > 1.0 or landmark_water)
	# Sprint was removed: holding Shift no longer grants unlimited run speed.
	is_running = false
	var speed: float = walk_speed * skills.speed_mult() * TamingMountSystem.movement_multiplier()
	if is_swimming and skills.is_cultivation_technique_active("flowing_breath"):
		speed *= 1.15
	if is_stealthed:
		speed *= 0.52
	if not in_dungeon:
		dungeon_water_factor = 1.0
	speed *= dungeon_water_factor
	if model:
		model.set_stealth_stance(is_stealthed)
		if input_dir.length() > 0.1 and not is_running:
			_stealth_training_clock += delta
			if _stealth_training_clock >= 3.0:
				_stealth_training_clock = 0.0
				skills.train("stealth", 0.08, true)
	if not in_dungeon and depth > 0.25:
		speed *= 0.65 if is_swimming else 0.85
	if _attack_held and _attack_hold_t >= HEAVY_CHARGE_MIN:
		speed *= 0.55

	if is_swimming:
		if skills and randf() < 0.02:
			skills.train("swimming", 0.08, true)

		# Swimmers control buoyancy directly: SPACE ascends and CTRL dives.
		var vertical_input := 0.0
		if not locked:
			if Input.is_action_pressed("jump") or Input.is_key_pressed(KEY_SPACE):
				vertical_input += 1.0
			if Input.is_key_pressed(KEY_CTRL):
				vertical_input -= 1.0
		var target_y: float = vertical_input * speed * 0.78
		if absf(vertical_input) < 0.01:
			target_y = clampf((depth - 1.0) * 0.55, -0.65, 0.9)
		velocity.y = lerpf(velocity.y, target_y, clampf(delta * 2.8, 0.0, 1.0))
	elif not is_on_floor():
		velocity.y -= gravity * delta

	if direction != Vector3.ZERO:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
	else:
		velocity.x = move_toward(velocity.x, 0, speed * 8.0 * delta)
		velocity.z = move_toward(velocity.z, 0, speed * 8.0 * delta)

	# Knockback from enemy hits: a short stumble rather than a long slide, so
	# the player keeps footing and can answer back.
	velocity.x += _kb.x
	velocity.z += _kb.z
	_kb = _kb.move_toward(Vector3.ZERO, 44.0 * delta)

	if not locked and Input.is_action_just_pressed("jump") and is_on_floor() and not is_swimming:
		velocity.y = jump_velocity

	move_and_slide()
	_push_loose_props()
	_track_fall()

	# Small camera movement and surface-aware footsteps sell the weight of travel.
	var grounded_speed: float = Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and grounded_speed > 0.8 and not guarding:
		_camera_bob_clock += delta * (10.5 if is_running else 7.2)
		_step_distance += grounded_speed * delta
		var stride: float = 1.65 if is_running else 2.15
		if _step_distance >= stride:
			_step_distance = 0.0
			_play_footstep()
	else:
		_step_distance = minf(_step_distance, 0.35)
		_camera_bob_clock = lerpf(_camera_bob_clock, 0.0, delta * 5.0)
	camera_pivot.position.y = _camera_base_y + (sin(_camera_bob_clock) * 0.018 if is_on_floor() and grounded_speed > 0.8 else 0.0)

	var moved: float = Vector2(global_position.x - _last_pos.x, global_position.z - _last_pos.z).length()
	_last_pos = global_position
	if moved < 3.0:
		_walked += moved
		if _walked >= 40.0:
			_walked = 0.0
			skills.train("exploration", 0.05, true)

	# Character model: face the direction of travel (or forward while fighting)
	if model.is_attacking():
		model.rotation.y = lerp_angle(model.rotation.y, 0.0, clampf(delta * 14.0, 0.0, 1.0))
	elif input_dir != Vector2.ZERO:
		var target: float = atan2(-input_dir.x, -input_dir.y)
		model.rotation.y = lerp_angle(model.rotation.y, target, clampf(delta * 12.0, 0.0, 1.0))
	var horiz: float = Vector2(velocity.x, velocity.z).length()
	var motion_state: String = "idle"
	if is_swimming:
		motion_state = "swim"
	elif not is_on_floor():
		motion_state = "jump" if velocity.y > 0.5 else "fall"
	elif horiz > 0.15:
		motion_state = "walk"
	model.set_motion(horiz / maxf(walk_speed * skills.speed_mult(), 0.01), motion_state, velocity.y / maxf(jump_velocity, 0.01))

	var target_fov: float = 72.0 + (7.0 if is_running else 0.0) + _scale_fov_bonus
	camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 6.0, 0.0, 1.0))

# Shouldering into loose stock moves it. The shove scales with walking speed and
# the body's own mass, so a full barrel resists while a hay bale gives way.
func _push_loose_props() -> void:
	var speed: float = Vector2(velocity.x, velocity.z).length()
	if speed < 0.6 or is_swimming:
		return
	var dir := Vector3(velocity.x, 0.0, velocity.z).normalized()
	if _push_sphere == null:
		_push_sphere = SphereShape3D.new()
		_push_sphere.radius = 0.6
		_push_query = PhysicsShapeQueryParameters3D.new()
		_push_query.shape = _push_sphere
		_push_query.collision_mask = Constants.LAYER_WORLD
	_push_query.exclude = [get_rid()]
	_push_query.transform = Transform3D(Basis(), global_position + Vector3(0.0, 0.9, 0.0) + dir * 0.55)
	var hits: Array[Dictionary] = get_world_3d().direct_space_state.intersect_shape(_push_query, 4)
	for hit in hits:
		var body := hit.get("collider") as RigidBody3D
		if body == null or not body.is_in_group("loose_prop"):
			continue
		if body.linear_velocity.dot(dir) >= speed * 0.9:
			continue
		body.apply_force(dir * clampf(speed, 0.0, 6.0) * 90.0, Vector3(0.0, 0.35, 0.0))


func _has_clear_attack_path(target: Node3D) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	# Trace through the torso rather than down toward the enemy's feet. This avoids
	# the terrain collider falsely eating swings against low creatures such as slimes.
	var from: Vector3 = global_position + Vector3.UP * 1.15
	var to: Vector3 = target.global_position + Vector3.UP * 0.9
	var query := PhysicsRayQueryParameters3D.create(from, to, Constants.LAYER_WORLD, [get_rid()])
	query.collide_with_areas = false
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	# A collision immediately beside the target is usually a floor lip, foliage,
	# or the target's own terrain contact. A wall farther along still blocks damage.
	var hit_position: Vector3 = hit.get("position", to)
	return hit_position.distance_to(to) <= 0.85 or global_position.distance_to(target.global_position) <= 1.55

func _spawn_combat_projectile(weapon_class: String, direction: Vector3, damage_value: float, max_range: float, impact_radius: float = 0.0, stagger_duration: float = 0.0, bonus_crit: float = 0.0) -> void:
	var projectile := Node3D.new()
	projectile.set_script(load("res://entities/projectile.gd"))
	projectile.set("travel_direction", direction.normalized())
	projectile.set("source", self)
	projectile.set("damage", damage_value)
	projectile.set("max_distance", max_range)
	projectile.set("projectile_kind", weapon_class)
	projectile.set("impact_radius", impact_radius)
	projectile.set("impact_damage_ratio", 0.42 if impact_radius > 0.0 else 0.0)
	projectile.set("stagger_duration", stagger_duration)
	projectile.set("bonus_crit", bonus_crit)
	get_tree().current_scene.add_child(projectile)
	projectile.global_position = global_position + Vector3.UP * 1.15 + direction * 0.75
	skills.train("archery" if weapon_class == "bow" else "elemental_magic", 0.16, true)
	if weapon_class in ["staff", "wand"]:
		skills.train("cultivation", 0.08, true)

func _build_cultivation_visual() -> void:
	_cultivation_ring = MeshInstance3D.new()
	_cultivation_ring.name = "CultivationCirculationAura"
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.48
	ring_mesh.outer_radius = 0.56
	ring_mesh.rings = 8
	ring_mesh.ring_segments = 24
	_cultivation_ring.mesh = ring_mesh
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.35, 0.62, 1.0, 0.34)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.28, 0.55, 1.0)
	ring_mat.emission_energy_multiplier = 1.35
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cultivation_ring.material_override = ring_mat
	_cultivation_ring.position = Vector3(0, 0.88, 0)
	_cultivation_ring.rotation.x = PI * 0.5
	_cultivation_ring.visible = false
	add_child(_cultivation_ring)

func _process_cultivation(delta: float) -> void:
	if not CultivationDiscovery.is_cultivation_unlocked():
		_cultivating = false
		_cultivation_clock = 0.0
		if _cultivation_ring:
			_cultivation_ring.visible = false
		return
	if MMORPGNetwork.is_online():
		var network_holding: bool = Input.is_key_pressed(KEY_C) and not GameManager.input_locked and not health.is_dead and is_on_floor() and Vector2(velocity.x, velocity.z).length() < 0.35 and not is_swimming
		_cultivating = network_holding
		if _cultivation_ring:
			_cultivation_ring.visible = network_holding
			if network_holding:
				cultivation_ring_rotate(delta)
		_network_cultivation_clock += delta
		if _network_cultivation_clock >= 0.35:
			_network_cultivation_clock = 0.0
			MMORPGNetwork.submit_cultivation_intent(global_position, network_holding)
		return
	var holding: bool = Input.is_key_pressed(KEY_C) and not GameManager.input_locked and not health.is_dead
	if holding and is_on_floor() and Vector2(velocity.x, velocity.z).length() < 0.35 and not is_swimming:
		_cultivating = true
		if _cultivation_ring:
			_cultivation_ring.visible = true
			cultivation_ring_rotate(delta)
		max_spiritual_energy = 30.0 + skills.get_value("cultivation") * 0.45
		var breathing_bonus: float = 1.16 if skills.is_cultivation_technique_active("still_mind") else 1.0
		spiritual_energy = minf(max_spiritual_energy, spiritual_energy + (1.8 + skills.get_value("cultivation") * 0.018) * breathing_bonus * delta)
		_cultivation_clock += delta
		if _cultivation_clock >= 2.5:
			_cultivation_clock = 0.0
			skills.train("cultivation", 0.12, true)
			skills.train("arcane_attunement", 0.06, true)
			skills.refresh_meridian_unlocks()
		var realm_capacity: float = float(SkillSystem.CULTIVATION_REALMS[skills.cultivation_realm_index()].get("capacity", 0.0))
		max_spiritual_energy = 30.0 + skills.get_value("cultivation") * 0.45 + skills.meridian_count() * 3.0 + realm_capacity
		spiritual_energy = minf(spiritual_energy, max_spiritual_energy)
	else:
		_cultivating = false
		_cultivation_clock = 0.0
		if _cultivation_ring:
			_cultivation_ring.visible = false

func cultivation_ring_rotate(delta: float) -> void:
	if _cultivation_ring:
		_cultivation_ring.rotate_y(delta * 0.85)

func _play_footstep() -> void:
	var audio = get_tree().get_first_node_in_group("audio")
	var foot_position: Vector3 = global_position + Vector3(0.0, 0.08, 0.0)
	var volume: float = -17.0 if is_stealthed else -13.0
	if is_swimming:
		if audio and audio.has_method("play_surface_sfx"):
			audio.play_surface_sfx("water", volume - 4.0, foot_position)
		return
	var surface := "grass"
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.35, global_position - Vector3.UP * 1.1, Constants.LAYER_WORLD, [get_rid()])
	query.collide_with_areas = false
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var collider: Object = hit.get("collider")
		if collider is Node:
			var node: Node = collider
			surface = str(node.get_meta("footstep_surface", ""))
			var identity: String = node.name.to_lower()
			if surface.is_empty():
				if "wood" in identity or "timber" in identity or "tree" in identity or "crop" in identity:
					surface = "wood" if "tree" not in identity else "wood"
				elif "stone" in identity or "rock" in identity or "wall" in identity or "masonry" in identity:
					surface = "stone"
				elif "metal" in identity or "ore" in identity:
					surface = "metal"
				elif "soil" in identity or "farm" in identity or "path" in identity or "road" in identity:
					surface = "soil"
		if surface.is_empty() or surface == "grass":
			var coast := current_zone in ["Mirror Pond", "Lonely Lake"] or global_position.x > 30.0 and global_position.z > -35.0
			surface = "soil" if coast or active_dungeon() != null else "grass"
	if audio and audio.has_method("play_surface_sfx"):
		audio.play_surface_sfx(surface, volume, foot_position)

func _update_camera_feedback(delta: float) -> void:
	_shake_strength = move_toward(_shake_strength, 0.0, delta * 1.8)
	_shake_clock += delta * 34.0
	if camera:
		camera.h_offset = sin(_shake_clock) * _shake_strength
		camera.v_offset = cos(_shake_clock * 1.37) * _shake_strength * 0.65
	# Give colossal creatures room in frame so their scale reads clearly. The
	# survey only needs a few samples a second; the camera still lerps toward the
	# cached presence every frame, so framing feels identical.
	_framing_clock -= delta
	if _framing_clock <= 0.0:
		_framing_clock = 0.25
		_colossal_presence = 0.0
		for beast in get_tree().get_nodes_in_group("colossal_beast"):
			if is_instance_valid(beast):
				var d := global_position.distance_to(beast.global_position)
				_colossal_presence = maxf(_colossal_presence, 1.0 - clampf(d / 34.0, 0.0, 1.0))
		_landmark_presence = 0.0
		for tree in get_tree().get_nodes_in_group("hero_tree"):
			if is_instance_valid(tree):
				var td := global_position.distance_to(tree.global_position)
				_landmark_presence = maxf(_landmark_presence, 1.0 - clampf(td / 18.0, 0.0, 1.0))
	if spring_arm:
		var framing_distance := _cam_dist + _colossal_presence * 3.0 + _landmark_presence * 0.8
		spring_arm.spring_length = lerpf(spring_arm.spring_length, framing_distance, clampf(delta * 2.2, 0.0, 1.0))
	_scale_fov_bonus = lerpf(_scale_fov_bonus, _colossal_presence * 5.0, clampf(delta * 1.8, 0.0, 1.0))

func _check_fell_out_of_world() -> void:
	# Dungeon floors are intentionally built far below the overworld. Do not let
	# the overworld fall-rescue teleport dungeon players back onto the surface.
	var active_dungeon_node: Node3D = active_dungeon() as Node3D
	if active_dungeon_node != null:
		var floor_index: int = int(active_dungeon_node.get("current_floor"))
		var floor_y: float = active_dungeon_node.global_position.y - float(floor_index) * DungeonSystem.FLOOR_VERTICAL_SPACING
		# Safety recovery only if the player actually falls through this dungeon floor.
		if global_position.y < floor_y - 12.0:
			# Room slab top is +0.30 from its origin; player root is at the feet.
			global_position = Vector3(active_dungeon_node.global_position.x, floor_y + 0.34, active_dungeon_node.global_position.z + 6.0)
			velocity = Vector3.ZERO
		return
	if global_position.y < -60.0:
		global_position = GameManager.spawn_position(2.0)
		velocity = Vector3.ZERO

# ---------------------------------------------------------------------------
# Interaction
# ---------------------------------------------------------------------------
func _update_focus(delta: float = 0.0) -> void:
	# This scan touches every interactable in the loaded chunks. Ten surveys a
	# second reads as instant to the player, so the other frames skip the scan.
	# A manual call (delta 0) always scans so tooling gets an immediate answer.
	if delta > 0.0:
		_focus_clock -= delta
		if _focus_clock > 0.0:
			return
		_focus_clock = 0.1
	var best: Node = null
	var best_score: float = INF
	var player_forward: Vector3 = -global_transform.basis.z
	player_forward.y = 0.0
	player_forward = player_forward.normalized()
	if not GameManager.input_locked and _gather_node == null:
		for node in get_tree().get_nodes_in_group("interactable"):
			if not is_instance_valid(node) or not node.has_method("can_interact") or not node.can_interact():
				continue
			var to_target: Vector3 = node.global_position - global_position
			var d: float = to_target.length()
			var rng: float = interaction_range_for(node)
			if d >= rng:
				continue
			var target_direction: Vector3 = Vector3(to_target.x, 0.0, to_target.z).normalized()
			var facing: float = player_forward.dot(target_direction) if target_direction.length_squared() > 0.0 else 1.0
			if facing < -0.15:
				continue
			if not _has_clear_interaction_path(node):
				continue
			var score: float = d + (1.0 - facing) * 0.45
			if score < best_score:
				best_score = score
				best = node
	if best != focus_target:
		focus_target = best
		_focus_prompt = str(best.call("get_prompt")) if best != null and best.has_method("get_prompt") else ""
		if focus_target:
			EventBus.interaction_available.emit(focus_target)
		else:
			EventBus.interaction_cleared.emit()
	elif best != null and best.has_method("get_prompt"):
		# Prompts can change while the target stays focused (a boss falls, a plot is planted).
		var prompt_now: String = str(best.call("get_prompt"))
		if prompt_now != _focus_prompt:
			_focus_prompt = prompt_now
			EventBus.interaction_available.emit(best)

## Interaction prompts use the same solid-world mask as camera collision and
## combat. Trace at chest height so walls and closed doors cannot be targeted
## through, while waist-high terrain does not hide a reachable object.
func _has_clear_interaction_path(target: Node3D) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var body_scale: float = maxf(scale.y, 0.1)
	var from: Vector3 = global_position + Vector3.UP * 1.15 * body_scale
	var to: Vector3 = target.global_position + Vector3.UP * 0.7 * body_scale
	if from.distance_squared_to(to) < 0.01:
		return true
	var query := PhysicsRayQueryParameters3D.create(from, to, Constants.LAYER_WORLD, [get_rid()])
	query.collide_with_areas = false
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	# Permit small contact geometry at the target (a doorstep or low stump), but
	# not a wall that merely sits near the endpoint.
	return (hit.get("position", from) as Vector3).distance_to(to) <= 0.35

func interaction_range_for(node: Node) -> float:
	# World content declares reach either as a script property or as metadata.
	var declared: Variant = node.get("interact_range")
	if declared != null:
		return float(declared)
	if node.has_meta("interact_range"):
		return float(node.get_meta("interact_range"))
	return 3.2

## Shift+E: the second action of whatever is in focus (odd jobs, trading,
## rumours). Returns true when something answered so plain E does not also fire.
func _try_interact_alt() -> bool:
	_update_focus()
	if focus_target == null or not is_instance_valid(focus_target) or not focus_target.has_method("interact_alt"):
		return false
	return bool(focus_target.interact_alt(self))

func _try_interact() -> void:
	# Recheck immediately: the cached focus can be up to a survey interval old
	# when the player turns away or steps behind a wall.
	_update_focus()
	var environment := environment_world()
	if environment and environment.has_method("try_interact") and environment.try_interact(self):
		focus_target = null
		EventBus.interaction_cleared.emit()
		return
	if focus_target and is_instance_valid(focus_target):
		var t: Node = focus_target
		EventBus.interaction_cleared.emit()
		t.interact(self)

# ---------------------------------------------------------------------------
# Gathering
# ---------------------------------------------------------------------------
func begin_gather(node: Node) -> void:
	if _gather_node != null or health.is_dead:
		return
	_gather_node = node
	_gather_t = 0.0
	gather_ratio = 0.0
	gather_text = node.get_prompt() + "..."
	focus_target = null
	EventBus.interaction_cleared.emit()
	if model:
		model.begin_gather_action(_gather_style_for(node))
		model.set_held_weapon(_held_visual_for_gather(node))

func cancel_gather(msg: String = "") -> void:
	if _gather_node == null:
		return
	_gather_node = null
	gather_ratio = -1.0
	if model:
		model.end_gather_action()
		model.set_held_weapon(_held_visual_for_equipment())
	if msg != "":
		EventBus.toast.emit(msg, "info")

func _update_gather(delta: float) -> void:
	if _gather_node == null:
		return
	if not is_instance_valid(_gather_node) or not _gather_node.can_interact():
		cancel_gather()
		return
	if global_position.distance_to(_gather_node.global_position) > 4.2:
		cancel_gather("Too far away")
		return
	if not GameManager.input_locked and Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.3:
		cancel_gather("Gathering cancelled")
		return
	_gather_t += delta
	var total: float = float(_gather_node.harvest_time)
	if skills.is_cultivation_technique_active("living_root"):
		total *= 0.88
	gather_ratio = clampf(_gather_t / total, 0.0, 1.0)
	# face the node while the model runs its own tool loop
	var d: Vector3 = global_transform.basis.inverse() * (_gather_node.global_position - global_position)
	model.rotation.y = lerp_angle(model.rotation.y, atan2(-d.x, -d.z), clampf(delta * 14.0, 0.0, 1.0))
	if _gather_t >= total:
		var n: Node = _gather_node
		_gather_node = null
		gather_ratio = -1.0
		model.end_gather_action()
		model.set_held_weapon(_held_visual_for_equipment())
		n.attempt(skills)

## Each tool swing reaches the node from the model, so dust, sparks and chips
## land on the frame the tool bites instead of on an unrelated timer.
func _on_gather_strike() -> void:
	if _gather_node == null or not is_instance_valid(_gather_node):
		return
	var node_pos: Vector3 = _gather_node.global_position
	var tint: Color = Color(0.9, 0.8, 0.5)
	match str(_gather_node.get("skill_id")):
		"mining":
			tint = Color(0.78, 0.74, 0.66)
		"woodcutting":
			tint = Color(0.68, 0.5, 0.28)
		"herbalism":
			tint = Color(0.55, 0.85, 0.5)
	VFX.burst(self, node_pos + Vector3(0, 0.8, 0), tint, 6, 2.5, 0.04)

func _gather_style_for(node: Node) -> String:
	match str(node.get("skill_id")):
		"woodcutting":
			return "chop"
		"herbalism":
			return "pick"
		_:
			return "mine"

## Show the tool that actually satisfies the node (pick/axe/sickle) while the
## character works, then restore the equipped weapon afterwards.
func _held_visual_for_gather(node: Node) -> String:
	match str(node.get("tool_class")):
		"pickaxe":
			return "pickaxe"
		"axe":
			return "axe"
		"sickle":
			return "sickle"
		_:
			return _held_visual_for_equipment()

func model_swing_side() -> float:
	_swing_side = -_swing_side
	return _swing_side

# ---------------------------------------------------------------------------
# Zones & discovery
# ---------------------------------------------------------------------------
func _update_zone(delta: float) -> void:
	_zone_timer -= delta
	if _zone_timer > 0.0:
		return
	_zone_timer = 0.5
	var p := Vector2(global_position.x, global_position.z)
	var found: String = ""
	var best: float = 99999.0
	for z in QuestDB.ZONES:
		var d: float = p.distance_to(z["pos"])
		if d < float(z["radius"]) and d < best:
			best = d
			found = z["name"]
	if found != current_zone:
		current_zone = found
		if found != "":
			if WorldDeploymentGuard.is_production_session() and MMORPGNetwork.is_online():
				MMORPGNetwork.request_zone_discovery(found)
			var first: bool = PlayerData.discover_zone(found)
			EventBus.zone_entered.emit(found, first)
			if first:
				var gain: float = skills.train("exploration", 1.5)
				EventBus.activity.emit("Discovered: %s" % found, "quest")
				var danger: Dictionary = WorldGeography.difficulty_at(p.x, p.y)
				PlayerData.add_xp(30.0 + 15.0 * float(danger.get("tier", 1)), "exploration")
				if PlayerData.zones.size() >= QuestDB.ZONES.size():
					PlayerData.grant_title("Pathfinder")

# ---------------------------------------------------------------------------
func _held_visual_for_equipment() -> String:
	var equipped: Dictionary = PlayerData.equipment.get("weapon", {})
	var weapon_id: String = str(equipped.get("id", ""))
	if weapon_id == "":
		return "none"
	var weapon_class: String = str(ItemDB.def(weapon_id).get("weapon_class", "sword"))
	match weapon_class:
		"axe": return "axe"
		"dagger": return "daggers" if weapon_id in ["paired_fang_daggers", "moonshadow_stilettos", "packlord_fang"] else "dagger"
		"spear": return "spear"
		"blunt": return "hammer"
		"bow": return "bow"
		"staff": return "staff"
		"wand": return "wand"
		_: return "sword"

func _on_equipment_changed() -> void:
	refresh_stats()
	if model:
		# Do not yank the working tool out of the hand mid-swing; gear changes
		# take effect visually once the gathering action ends.
		if _gather_node != null and is_instance_valid(_gather_node):
			model.set_held_weapon(_held_visual_for_gather(_gather_node))
		else:
			model.set_held_weapon(_held_visual_for_equipment())

# Combat stance is visible to the world: guards and townsfolk read whether the
# player is still in a fighting posture, not just what is hanging on their belt.
func is_weapon_drawn() -> bool:
	return not health.is_dead and (guarding or _weapon_ready_t > 0.0)

func sheathe_weapon() -> void:
	_weapon_ready_t = 0.0

func equipped_weapon_class() -> String:
	var equipped: Dictionary = PlayerData.equipment.get("weapon", {})
	if str(equipped.get("id", "")) == "":
		return "unarmed"
	return str(ItemDB.def(str(equipped.get("id", ""))).get("weapon_class", "sword"))

# Combat
# ---------------------------------------------------------------------------
func _try_dodge() -> void:
	if _dodge_cooldown > 0.0 or is_swimming or not is_on_floor() or GameManager.input_locked:
		return
	if _gather_node != null:
		cancel_gather("Gathering interrupted")
	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var local_dir: Vector3 = Vector3(input_dir.x, 0.0, input_dir.y)
	if local_dir.length() < 0.1:
		local_dir = Vector3(0.0, 0.0, 1.0)
	if is_stealthed:
		is_stealthed = false
		model.set_stealth_stance(false)
		EventBus.toast.emit("You break cover with a sudden dodge", "info")
	_dodge_direction = (transform.basis * local_dir).normalized()
	var evade_mastery: float = skills.get_value("evasion")
	var dodge_speed: float = 10.5 + minf(evade_mastery * 0.025, 2.0)
	velocity.x = _dodge_direction.x * dodge_speed
	velocity.z = _dodge_direction.z * dodge_speed
	_invuln = minf(0.38, 0.28 + evade_mastery * 0.0015)
	_dodge_window = _invuln
	_dodge_cooldown = maxf(0.65, 1.15 - evade_mastery * 0.006)
	_combat_combo_timer = maxf(_combat_combo_timer, 1.0)
	model.rotation.y = atan2(-_dodge_direction.x, -_dodge_direction.z)
	model.play_roll()
	VFX.burst(self, global_position + Vector3(0, 0.12, 0), Color(0.72, 0.72, 0.68, 0.65), 8, 2.4, 0.07)
	EventBus.activity.emit("Evaded — reposition and keep the pressure", "combat")

func _try_attack() -> void:
	if _sanctuary_blocks_violence():
		return
	if guarding:
		return
	if not can_attack:
		# Buffer the click so an early press still swings the moment the weapon
		# recovers. Beginner-friendly cadence without changing the netcode.
		_attack_buffer = 0.3
		return
	if _gather_node != null:
		cancel_gather("Gathering interrupted")
	var equipped_for_opening: Dictionary = PlayerData.equipment.get("weapon", {})
	var opening_weapon: String = equipped_weapon_class()
	_stealth_strike_pending = is_stealthed and opening_weapon == "dagger"
	is_stealthed = false
	if model:
		model.set_stealth_stance(false)
	can_attack = false
	_heavy_swing_pending = false
	_weapon_ready_t = 6.0
	_swing_side = -_swing_side
	var equipped: Dictionary = PlayerData.equipment.get("weapon", {})
	var weapon_id: String = str(equipped.get("id", ""))
	var weapon_def: Dictionary = ItemDB.def(weapon_id)
	var weapon_class: String = opening_weapon
	if weapon_class == "dagger":
		model.attack_duration = 0.28 if _stealth_strike_pending else 0.34
	elif weapon_class in ["axe", "blunt"]:
		model.attack_duration = 0.58
	elif weapon_class in ["bow", "staff", "wand"]:
		model.attack_duration = 0.5
	elif weapon_class == "unarmed":
		model.attack_duration = 0.34
	else:
		model.attack_duration = 0.45
	_attack_style_current = attack_style_for(weapon_class, false)
	# Light chains vary their shape so sword/dagger work reads as cuts and
	# thrusts, and spears sweep between point work and wide arcs.
	if _combat_combo_count % 2 == 1:
		if weapon_class in ["sword", "dagger"]:
			_attack_style_current = "thrust"
		elif weapon_class == "spear":
			_attack_style_current = "slash"
	# Techniques are chosen at the swing, not the impact, so the body can take
	# the right stance for the form that is about to land.
	_pending_technique = ""
	if _combat_combo_count >= 2:
		_pending_technique = skills.try_flow_technique(weapon_class, _combat_combo_count + 1)
		var tech_style: String = skills.technique_style(_pending_technique)
		if tech_style != "":
			_attack_style_current = tech_style
	if _riposte_ready:
		_attack_style_current = "riposte"
	match _attack_style_current:
		"riposte": model.attack_duration = 0.42
		"sweep": model.attack_duration = 0.62
		"breaker": model.attack_duration = 0.72
		"worldsplitter": model.attack_duration = 0.95
		"hamstring": model.attack_duration = 0.5
		"guard_thrust": model.attack_duration = 0.55
		"line_thrust": model.attack_duration = 0.55
		"draw": model.attack_duration = 0.6
		"volley": model.attack_duration = 0.7
		"skyfall": model.attack_duration = 0.8
	_attack_impact_generation += 1
	_attack_impact_resolved = false
	model.play_attack(_swing_side, _stealth_strike_pending, _attack_style_current)
	var _audio = get_tree().get_first_node_in_group("audio")
	if _audio and _audio.has_method("play_sfx"):
		_audio.play_sfx("swing", -14.0, global_position + Vector3.UP * 1.1)
	# Safety net: if a model animation is interrupted or its impact event is missed,
	# the attack still resolves once. The generation prevents an old timer hitting
	# during a newer swing, and the resolved flag prevents double damage.
	var impact_generation: int = _attack_impact_generation
	var fallback_delay: float = maxf(model.attack_duration * 0.68, 0.24)
	get_tree().create_timer(fallback_delay).timeout.connect(func() -> void:
		if impact_generation == _attack_impact_generation and not _attack_impact_resolved and _gather_node == null:
			_on_attack_impact())
	var speed: float = float(weapon_def.get("attack_speed", 1.0))
	get_tree().create_timer(attack_cooldown / maxf(speed, 0.5)).timeout.connect(func() -> void: can_attack = true)

func attack_style_for(weapon_class: String, heavy: bool) -> String:
	if heavy:
		if weapon_class == "spear":
			return "thrust"
		if weapon_class in ["bow", "staff", "wand"]:
			return "ranged"
		return "heavy"
	match weapon_class:
		"spear":
			return "thrust"
		"unarmed":
			return "unarmed"
		"bow", "staff", "wand":
			return "ranged"
		"axe", "blunt":
			return "overhead"
		_:
			return "slash"

## Hold the attack for a beat, then release: a committed finisher that hits
## harder, reaches further and staggers what it connects with.
func _try_heavy_attack() -> void:
	if _heavy_cooldown > 0.0 or health.is_dead or is_swimming or guarding or GameManager.input_locked:
		return
	if not can_attack:
		_heavy_buffer = 0.35
		return
	if _gather_node != null:
		cancel_gather("Gathering interrupted")
	var weapon_class: String = equipped_weapon_class()
	_stealth_strike_pending = false
	if is_stealthed:
		is_stealthed = false
		if model:
			model.set_stealth_stance(false)
	can_attack = false
	_heavy_cooldown = 1.7
	_weapon_ready_t = 6.0
	_swing_side = -_swing_side
	_heavy_swing_pending = true
	_attack_style_current = attack_style_for(weapon_class, true)
	model.attack_duration = 0.72 if weapon_class == "spear" else 0.82
	_attack_impact_generation += 1
	_attack_impact_resolved = false
	model.play_attack(_swing_side, false, _attack_style_current)
	var _audio = get_tree().get_first_node_in_group("audio")
	if _audio and _audio.has_method("play_sfx"):
		_audio.play_sfx("swing", -12.0, global_position + Vector3.UP * 1.1)
	var impact_generation: int = _attack_impact_generation
	get_tree().create_timer(maxf(model.attack_duration * 0.66, 0.4)).timeout.connect(func() -> void:
		if impact_generation == _attack_impact_generation and not _attack_impact_resolved and _gather_node == null:
			_on_attack_impact())
	get_tree().create_timer(1.05).timeout.connect(func() -> void: can_attack = true)
	EventBus.activity.emit("Heavy strike — committed and powerful", "combat")

## A short kick: cheap crowd control that interrupts wind-ups and shoves the
## target back, paid for out of guard stamina so it can't be spammed.
func _try_kick() -> void:
	if _sanctuary_blocks_violence():
		return
	if _kick_cooldown > 0.0 or health.is_dead or is_swimming or guarding or GameManager.input_locked:
		return
	if guard_stamina < 14.0:
		EventBus.toast.emit("Too winded to kick — catch your breath", "warning")
		return
	if _gather_node != null:
		cancel_gather("Gathering interrupted")
	if is_stealthed:
		is_stealthed = false
		if model:
			model.set_stealth_stance(false)
	guard_stamina = maxf(guard_stamina - 14.0, 0.0)
	_kick_cooldown = 2.8
	_weapon_ready_t = maxf(_weapon_ready_t, 2.0)
	_swing_side = -_swing_side
	if model:
		model.play_kick()
	var fwd: Vector3 = _visual_attack_forward()
	var unarmed: float = skills.get_value("unarmed")
	var weapon_bonus: float = maxf(PlayerData.weapon_damage() - 4.0, 0.0) * 0.35
	var damage_value: float = (7.0 + unarmed * 0.85 + weapon_bonus) * PlayerData.level_damage_mult() * skills.melee_power_mult()
	var hit_any: bool = false
	var kick_targets: Array = get_tree().get_nodes_in_group("enemy") + get_tree().get_nodes_in_group("hostile_wildlife")
	var aimed: Dictionary = _aimed_weak_spot(kick_targets, 2.9)
	for e in kick_targets:
		if not is_instance_valid(e) or not e.has_method("take_damage"):
			continue
		var to: Vector3 = e.global_position - global_position
		to.y = 0.0
		var dist: float = to.length()
		if dist > 2.9:
			continue
		if dist > 0.4 and fwd.dot(to.normalized()) < 0.2:
			continue
		if not _has_clear_attack_path(e):
			continue
		var kick_damage: float = damage_value
		var weak_spot: Dictionary = {}
		if not aimed.is_empty() and aimed["monster"] == e:
			weak_spot = aimed["spot"]
			# A boot is less precise than a blade: it still finds the joint but
			# converts less of that advantage into raw damage.
			kick_damage *= 1.0 + (float(weak_spot.get("mult", 1.0)) - 1.0) * 0.5
		e.take_damage(kick_damage, self, false)
		if not weak_spot.is_empty() and e.has_method("register_weak_spot_hit"):
			e.register_weak_spot_hit(str(weak_spot["id"]), kick_damage, self)
		if e.has_method("apply_stagger"):
			e.apply_stagger(0.95, self, 7.0)
		hit_any = true
	skills.train("unarmed", 0.22, true)
	skills.train("precision", 0.05, true)
	hit_any = DestructibleWorld.melee_hit(self, damage_value * 155.0, 2.9, fwd) or hit_any
	if hit_any:
		skills.train("strength", 0.16, true)
	VFX.burst(self, global_position + fwd * 1.1 + Vector3.UP * 0.85, Color(0.95, 0.82, 0.55), 12 if hit_any else 6, 3.0, 0.06)
	if hit_any:
		VFX.dust_puff(self, global_position + fwd * 1.2, 0.9)
		_shake_strength = maxf(_shake_strength, 0.1)
		_combat_combo_count = mini(_combat_combo_count + 1, 8)
		_combat_combo_timer = 2.0
		EventBus.activity.emit("Kicked an enemy off balance", "combat")
	else:
		EventBus.activity.emit("Kick — opens space and breaks attacks", "combat")
	PlayerData.wear("weapon", 0.15)

## Crosshair aiming: the nearest exposed weak spot on a monster that is
## actually within striking distance. Aiming at a leg is a different choice
## from aiming at a skull, so the crosshair decides which one connects.
func _aimed_weak_spot(enemies: Array, max_distance: float) -> Dictionary:
	if camera == null or enemies.is_empty():
		return {}
	var center: Vector2 = get_viewport().get_visible_rect().size * 0.5
	var best: Dictionary = {}
	var best_px: float = 120.0
	for e in enemies:
		if not is_instance_valid(e) or not e is Monster:
			continue
		var m := e as Monster
		if m.health == null or m.health.is_dead or m.state == Monster.State.DEAD:
			continue
		if global_position.distance_to(m.global_position) > max_distance + 1.8:
			continue
		for spot_variant in m.available_weak_spots():
			var spot: Dictionary = spot_variant
			for anchor_variant in (spot["anchors"] as Array):
				var world: Vector3 = m.to_global(anchor_variant as Vector3)
				if camera.is_position_behind(world):
					continue
				var px: Vector2 = camera.unproject_position(world)
				var d: float = px.distance_to(center)
				if d < best_px:
					best_px = d
					best = {"monster": m, "spot": spot, "world": world}
	return best

func _refresh_weak_spot_hint() -> void:
	var hud := get_tree().get_first_node_in_group("player_hud")
	if hud == null or not hud.has_method("set_weak_spot_ready"):
		return
	var ready := false
	if not GameManager.input_locked and not health.is_dead:
		var targets: Array = get_tree().get_nodes_in_group("enemy") + get_tree().get_nodes_in_group("hostile_wildlife")
		var reachable: Array = []
		for target in targets:
			if target is Monster and can_challenge(target):
				reachable.append(target)
		ready = not _aimed_weak_spot(reachable, 3.4).is_empty()
	hud.call("set_weak_spot_ready", ready)

func _is_backstab_target(target: Node) -> bool:
	if not target is Node3D or not is_instance_valid(target):
		return false
	var target_node: Node3D = target as Node3D
	var visual_value: Variant = target.get("_visual")
	var facing_node: Node3D = visual_value as Node3D if visual_value is Node3D else target_node
	var to_player: Vector3 = global_position - target_node.global_position
	to_player.y = 0.0
	if to_player.length_squared() < 0.01:
		return false
	var target_forward: Vector3 = -facing_node.global_transform.basis.z
	target_forward.y = 0.0
	if target_forward.length_squared() < 0.01:
		return false
	return target_forward.normalized().dot(to_player.normalized()) < -0.45

## Damage and projectiles follow the visible swing, not the camera rig's root.
## Otherwise moving while attacking makes the model hit something beside the
## actual combat arc. Falling back to root facing keeps headless tests safe.
func _visual_attack_forward() -> Vector3:
	if model != null and is_instance_valid(model):
		return -model.global_transform.basis.z.normalized()
	return -global_transform.basis.z.normalized()

func _on_attack_impact() -> void:
	if _gather_node != null or _attack_impact_resolved:
		return
	_attack_impact_resolved = true
	var heavy: bool = _heavy_swing_pending
	_heavy_swing_pending = false
	var fwd: Vector3 = _visual_attack_forward()
	var weapon_class: String = equipped_weapon_class()
	var weapon_def: Dictionary = ItemDB.def(str(PlayerData.equipment.get("weapon", {}).get("id", "")))
	var skill_id: String = skills.weapon_skill_id(weapon_class)
	var reach: float = float(weapon_def.get("reach", Constants.ATTACK_RANGE + 0.7))
	if weapon_class == "sword":
		reach = maxf(reach, 3.35)
	elif weapon_class == "dagger":
		reach = maxf(reach, 3.0)
	if weapon_class == "spear":
		reach = maxf(reach, 3.8)
	elif weapon_class == "bow":
		reach = maxf(reach, 15.0)
	elif weapon_class in ["staff", "wand"]:
		reach = maxf(reach, 13.0)
	elif weapon_class == "unarmed":
		reach = 2.6
	if heavy:
		reach += 0.3
	var base: float = PlayerData.weapon_damage() * skills.weapon_damage_mult(skill_id)
	if weapon_class in ["sword", "dagger", "spear"] and skills.is_cultivation_technique_active("blade_intent"):
		base *= 1.08
	base *= _set_bonus_mult()
	if _riposte_ready:
		base *= 1.85
	if heavy:
		base *= 2.0
	if not (weapon_class in ["bow", "staff", "wand"]):
		base *= skills.melee_power_mult()
	var ability: String = _pending_technique
	_pending_technique = ""
	if heavy:
		ability = ""
	if ability != "":
		base *= skills.technique_power_mult(ability)
	var radius_bonus: float = 0.0
	match ability:
		"heavy_strike": base *= 2.35
		"cleave":
			base *= 1.35
			radius_bonus = 1.5
		"shadow_flurry": base *= 1.65
		"sundering_chop": base *= 2.0
		"piercing_thrust":
			base *= 1.8
			reach += 1.5
		"groundbreaker":
			base *= 1.9
			radius_bonus = 2.4
		"piercing_shot": base *= 2.25
		"arcane_burst":
			base *= 1.65
			radius_bonus = 2.8
		"eclipse_counter":
			base *= 2.65
			radius_bonus = 0.85
		"dragon_piercer":
			base *= 2.45
			reach += 2.6
		"starfall_burst":
			base *= 2.15
			radius_bonus = 3.6
		"void_step": base *= 2.1
		"riposte_cut":
			base *= 1.9
			radius_bonus = 0.5
		"reprise_guard":
			base *= 2.2
			radius_bonus = 0.6
		"cleaving_arc":
			base *= 1.55
			radius_bonus = 1.8
		"breakers_cadence":
			base *= 2.1
			radius_bonus = 1.0
		"worldsplitter":
			base *= 2.9
			radius_bonus = 2.0
		"hamstring": base *= 1.7
		"measured_guard": base *= 1.45
		"skewering_line":
			base *= 2.0
			reach += 2.2
		"steady_draw": base *= 1.85
		"pinning_volley": base *= 2.15
		"skyfall_arrow":
			base *= 2.75
			reach += 1.5

	var reprise_strike: bool = false
	if not (weapon_class in ["bow", "staff", "wand"]):
		base *= Duelist.damage_mult(self)
		if Duelist.consume_reprise(self):
			base *= Duelist.REPRISE_MULT
			reprise_strike = true
	elif weapon_class == "bow":
		base *= Ranger.damage_mult(self)

	if heavy:
		radius_bonus = maxf(radius_bonus, 1.05)
	var hit_any: bool = false
	var enemy_hit: bool = false
	var is_ranged: bool = weapon_class in ["bow", "staff", "wand"]
	if MMORPGNetwork.is_online() and not multiplayer.is_server():
		MMORPGNetwork.request_combat_action(global_position, fwd, reach + radius_bonus, base, skill_id)
		if not is_ranged:
			DestructibleWorld.melee_hit(self, base * 150.0, reach, fwd, radius_bonus)
		_stealth_strike_pending = false
		if is_ranged:
			if weapon_class == "bow":
				Ranger.on_shot(self)
			_spawn_combat_projectile(weapon_class, fwd, base, reach, 0.0, 0.85 if ability == "skyfall_arrow" else 0.0, Ranger.crit_bonus(self) if weapon_class == "bow" else 0.0)
		else:
			_spawn_slash_fx(false)
		PlayerData.wear("weapon", 0.5)
		return
	if is_ranged:
		var energy_cost: float = 5.0 if weapon_class == "bow" else 8.0
		if weapon_class in ["staff", "wand"] and spiritual_energy < energy_cost:
			if ability != "":
				skills.refund_flow_technique(ability)
			EventBus.toast.emit("Your spiritual energy is too low. Cultivate with C.", "warning")
			return
		if weapon_class in ["staff", "wand"]:
			spiritual_energy -= energy_cost
		var ranger_crit: float = 0.0
		if weapon_class == "bow":
			Ranger.on_shot(self)
			ranger_crit = Ranger.crit_bonus(self)
		var projectile_damage: float = base * (1.0 + skills.get_value("cultivation") * 0.0025 if weapon_class in ["staff", "wand"] else 1.0)
		if ability == "pinning_volley" and weapon_class == "bow":
			# Three arrows in one rhythm: a narrow spread rewards holding the
			# aim line rather than replacing the form with a generic explosion.
			for spread in [-0.11, 0.0, 0.11]:
				_spawn_combat_projectile(weapon_class, fwd.rotated(Vector3.UP, spread), projectile_damage * 0.7, reach, 0.0, 0.0, ranger_crit)
		else:
			_spawn_combat_projectile(weapon_class, fwd, projectile_damage, reach, 3.6 if ability == "starfall_burst" else (3.0 if ability == "skyfall_arrow" else (2.8 if ability == "arcane_burst" else 0.0)), 0.85 if ability == "skyfall_arrow" else 0.0, ranger_crit)
	var attack_targets: Array = get_tree().get_nodes_in_group("enemy") + get_tree().get_nodes_in_group("hostile_wildlife") if not is_ranged else []
	var aimed: Dictionary = {} if is_ranged else _aimed_weak_spot(attack_targets, reach + radius_bonus)
	for e in attack_targets:
		if not is_instance_valid(e) or not e.has_method("take_damage"):
			continue
		var to: Vector3 = e.global_position - global_position
		var dist: float
		if is_swimming and e.is_in_group("marine_hostile"):
			dist = global_position.distance_to(e.global_position)
			to.y = 0.0 # Facing remains horizontal; reach is genuinely three-dimensional.
		else:
			to.y = 0.0
			dist = to.length()
		if dist > reach + radius_bonus:
			continue
		if radius_bonus <= 0.0 and dist > 0.6:
			var facing: float = fwd.dot(to.normalized())
			var required_facing: float = 0.62 if weapon_class in ["bow", "staff", "wand"] else (0.08 if weapon_class == "spear" else 0.05)
			if facing < required_facing:
				continue
		# Solid dungeon walls and overworld obstacles block melee reach.
		if not _has_clear_attack_path(e):
			continue
		var crit_chance: float = skills.crit_chance()
		if weapon_class == "dagger":
			crit_chance += minf(skills.get_value("dagger_mastery") * 0.001, 0.12)
		if weapon_class == "bow":
			crit_chance += minf(skills.get_value("archery") * 0.0008, 0.08) + skills.ranged_crit_bonus()
		var crit: bool = randf() < clampf(crit_chance, 0.0, 0.65)
		var dmg: float = base * (1.8 if crit else 1.0) * randf_range(0.92, 1.08)
		var weak_spot: Dictionary = {}
		if not aimed.is_empty() and aimed["monster"] == e:
			weak_spot = aimed["spot"]
			dmg *= float(weak_spot.get("mult", 1.0))
		var backstab: bool = _is_backstab_target(e) if _stealth_strike_pending else false
		if backstab:
			dmg *= 3.0 + minf(skills.get_value("stealth") * 0.012, 0.6)
			if ability == "void_step":
				dmg *= 1.32
			if skills.is_cultivation_technique_active("shadow_breath"):
				dmg *= 1.12
			e.take_damage(dmg, self, true)
			EventBus.toast.emit("BACKSTAB — devastating opening strike", "levelup")
			skills.train("stealth", 0.28, true)
		else:
			e.take_damage(dmg, self, crit)
		if not weak_spot.is_empty() and e.has_method("register_weak_spot_hit"):
			var severed: bool = e.register_weak_spot_hit(str(weak_spot["id"]), dmg, self)
			VFX.burst(self, aimed["world"], Color(1.0, 0.86, 0.45), 20 if severed else 9, 3.2, 0.05)
			skills.train("precision", 0.12, true)
		var stagger_ability: bool = ability in ["hamstring", "breakers_cadence", "worldsplitter", "skyfall_arrow"] or reprise_strike
		if (heavy or stagger_ability) and e.has_method("apply_stagger"):
			e.apply_stagger(1.1 if ability == "worldsplitter" else (1.0 if reprise_strike else 0.85), self, 5.5)
		hit_any = true
		enemy_hit = true
		var rhythm_bonus: float = minf(float(_combat_combo_count) * 0.025, 0.15)
		skills.train(skill_id, 0.12 + rhythm_bonus, true)
		skills.train("precision", 0.18 if crit else 0.06, true)
		if not (weapon_class in ["bow", "staff", "wand"]):
			skills.train("strength", 0.12 if heavy else 0.06, true)
		if weapon_class == "dagger":
			skills.train("dual_wield", 0.025, true)
	if ability in ["measured_guard", "reprise_guard"] and hit_any:
		guard_stamina = minf(100.0, guard_stamina + (10.0 if ability == "reprise_guard" else 7.0))
	_stealth_strike_pending = false
	hit_any = DestructibleWorld.melee_hit(self, base * 150.0, reach, fwd, radius_bonus) or hit_any
	if hit_any:
		if _riposte_ready:
			_riposte_ready = false
			if enemy_hit:
				skills.record_technique_practice("riposte", true)
				EventBus.toast.emit("Riposte! Counterattack landed", "levelup")
				VFX.burst(self, global_position + fwd * 1.2 + Vector3.UP, Color(0.55, 0.88, 1.0), 20, 6.0, 0.055)
				VFX.impact_ring(self, global_position, Color(0.42, 0.78, 1.0), 1.55)
				_shake_strength = maxf(_shake_strength, 0.16)
		if ability != "" and enemy_hit:
			skills.record_technique_practice(ability, true)
		if enemy_hit:
			skills.discover_from_flow(weapon_class, _combat_combo_count + 1)
			if not (weapon_class in ["bow", "staff", "wand"]):
				Duelist.on_hit_landed(self)
		_combat_combo_count = mini(_combat_combo_count + 1, 8)
		_combat_combo_timer = 2.4
		if _combat_combo_count == 2:
			EventBus.toast.emit("Combo building — keep your rhythm!", "skill")
		elif _combat_combo_count >= 4:
			EventBus.activity.emit("%d-hit combat chain" % _combat_combo_count, "skill")
	else:
		_combat_combo_count = 0
		_combat_combo_timer = 0.0
		if ability != "":
			skills.refund_flow_technique(ability)

	if weapon_class in ["bow", "staff", "wand"]:
		var shot_color: Color = Color(0.42, 0.78, 1.0) if weapon_class == "bow" else Color(0.72, 0.48, 1.0)
		VFX.burst(self, global_position + fwd * minf(reach, 7.0) + Vector3.UP * 1.1, shot_color, 8 if hit_any else 4, 3.2, 0.04)
	elif weapon_class == "unarmed":
		VFX.burst(self, global_position + fwd * 0.85 + Vector3.UP * 1.1, Color(0.95, 0.86, 0.68) if hit_any else Color(0.68, 0.68, 0.66), 9 if hit_any else 4, 2.4, 0.05)
	else:
		_spawn_slash_fx(hit_any)
		VFX.weapon_sweep(self, global_position + fwd * 0.95 + Vector3.UP * 1.0, fwd, Color(1.0, 0.82, 0.48) if hit_any else Color(0.72, 0.78, 0.88), hit_any)
	if heavy and hit_any:
		VFX.impact_ring(self, global_position + fwd * 0.8, Color(1.0, 0.76, 0.4), 1.9)
		VFX.dust_puff(self, global_position + fwd * 0.9, 1.2)
		EventBus.activity.emit("Heavy strike staggered the enemy", "combat")
	if hit_any:
		_shake_strength = maxf(_shake_strength, 0.055 if not ability else 0.13)
	if ability != "" and hit_any:
		VFX.dust_puff(self, global_position, 1.15)
		VFX.impact_ring(self, global_position + fwd * 0.75, Color(0.62, 0.78, 1.0) if weapon_class in ["staff", "wand"] else Color(1.0, 0.72, 0.34), 1.7 + radius_bonus * 0.2)
		EventBus.toast.emit("Technique flows: %s" % ability.replace("_", " ").capitalize(), "levelup")
		skills.train(skill_id, 0.6)
		if weapon_class in ["staff", "wand"]:
			skills.train("arcane_attunement", 0.2, true)
	PlayerData.wear("weapon", 0.5)

func _spawn_slash_fx(_hit: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 14
	var r0: float = 0.7
	var r1: float = 1.75
	var a_start: float = -1.15
	var a_end: float = 1.15
	var tilt: Vector3 = Vector3(0.0, 0.0, _swing_side * 0.55)
	match _attack_style_current:
		"thrust":
			# A narrow, long streak sells the spear point rather than a sweep.
			r0 = 0.5
			r1 = 2.3
			a_start = -0.3
			a_end = 0.3
			tilt = Vector3(0.0, 0.0, 0.0)
		"overhead":
			r1 = 2.0
			tilt = Vector3(1.15, 0.0, _swing_side * 0.25)
		"heavy":
			r1 = 2.35
			tilt = Vector3(0.55, 0.0, _swing_side * 0.5)
	for i in range(segs):
		var a0: float = lerpf(a_start, a_end, float(i) / float(segs))
		var a1: float = lerpf(a_start, a_end, float(i + 1) / float(segs))
		var fade0: float = sin(PI * float(i) / float(segs))
		var fade1: float = sin(PI * float(i + 1) / float(segs))
		var in0 := Vector3(sin(a0) * r0, 0, -cos(a0) * r0)
		var in1 := Vector3(sin(a1) * r0, 0, -cos(a1) * r0)
		var out0 := Vector3(sin(a0) * r1, 0, -cos(a0) * r1)
		var out1 := Vector3(sin(a1) * r1, 0, -cos(a1) * r1)
		var c_in := Color(1.0, 0.95, 0.8, 0.0)
		var c0 := Color(1.0, 0.95, 0.8, 0.85 * fade0)
		var c1 := Color(1.0, 0.95, 0.8, 0.85 * fade1)
		MeshKit.tri_core(st, in0, out0, out1, Vector3.UP, Vector3.UP, Vector3.UP, c_in, c0, c1, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		MeshKit.tri_core(st, in0, out1, in1, Vector3.UP, Vector3.UP, Vector3.UP, c_in, c1, c_in, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0, 1.1 * model.scale.y, 0)
	mi.rotation = tilt
	add_child(mi)
	var tw: Tween = create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.18)
	tw.tween_callback(mi.queue_free)

func in_dungeon_sanctuary() -> bool:
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	return dungeon != null and dungeon.has_method("is_in_safe_zone") and bool(dungeon.is_in_safe_zone(global_position))

## A sanctuary protects both ways: no violence may begin inside the ward.
func _sanctuary_blocks_violence() -> bool:
	if not in_dungeon_sanctuary():
		return false
	if _sanctuary_warn_cd <= 0.0:
		_sanctuary_warn_cd = 3.0
		EventBus.toast.emit("The sanctuary ward forbids violence. Leave the ring to fight.", "info")
	return true

func take_damage(amount: float, source: Node = null, bypass_guard: bool = false) -> void:
	if health.is_dead:
		return
	# Floor sanctuaries in the Depths ward off every blow; the ward is the point.
	if in_dungeon_sanctuary():
		_last_hit_outcome = "evaded"
		return
	_last_hit_outcome = "hit"
	# Young bodies cannot shrug off the same blows as adults; age is a real
	# part of survivability rather than a cosmetic number.
	amount *= maturity_vulnerability()
	if not bypass_guard and guarding and guard_stamina > 0.0:
		var perfect_guard: bool = _guard_time <= 0.24
		var guard_cost: float = minf(guard_stamina, amount * (0.55 if perfect_guard else 0.42))
		guard_stamina = maxf(guard_stamina - guard_cost, 0.0)
		var blocked: float = amount if perfect_guard else amount * 0.58
		if guard_stamina <= 0.0:
			# The guard broke under the blow: no more bracing for this hit.
			_last_hit_outcome = "hit"
			EventBus.activity.emit("Guard broken — the blow lands hard", "combat")
		else:
			_last_hit_outcome = "parried" if perfect_guard else "guarded"
		if perfect_guard:
			_riposte_ready = true
			if model:
				model.play_parry()
			skills.train("shield", 0.42)
			skills.train("constitution", 0.12, true)
			skills.discover_technique("riposte")
			if skills.can_learn("riposte_cut"):
				skills.discover_technique("riposte_cut", "perfect guard")
			EventBus.toast.emit("Perfect Guard — Riposte ready", "levelup")
			EventBus.activity.emit("Perfectly timed a guard and opened a counter window", "combat")
			Duelist.on_evade(self)
			VFX.impact_ring(self, global_position, Color(0.55, 0.85, 1.0), 1.25)
			_shake_strength = maxf(_shake_strength, 0.11)
		else:
			skills.train("shield", 0.08, true)
		if blocked >= amount - 0.01:
			return
		amount = maxf(amount - blocked, 1.0)
	if _invuln > 0.0:
		_last_hit_outcome = "evaded"
		if _dodge_window > 0.0:
			_dodge_window = 0.0
			skills.train("evasion", 0.32)
			var perfect: DamageNumber = DAMAGE_NUMBER_SCENE.instantiate()
			get_tree().current_scene.add_child(perfect)
			perfect.global_position = global_position + Vector3(0, 2.0, 0)
			perfect.setup_text("Perfect Evade!", Color(0.55, 0.9, 1.0))
			EventBus.activity.emit("Perfectly evaded an incoming attack", "skill")
			Duelist.on_evade(self)
		return
	if skills.is_cultivation_technique_active("iron_skin_breath"):
		amount *= 0.94
	if is_stealthed:
		is_stealthed = false
		model.set_stealth_stance(false)
	amount *= HeavyKnight.last_stand_factor(self)
	var reduced: float = maxf(amount - PlayerData.armor_value() * HeavyKnight.armor_multiplier(skills) * 0.7, 1.0)
	reduced = maxf(reduced * HeavyKnight.damage_factor(skills), 1.0)
	_invuln = 0.35
	_since_damage = 0.0
	if _gather_node != null:
		cancel_gather("Interrupted!")
	health.take_damage(reduced, source)
	HeavyKnight.on_hit_taken(self, source, amount, reduced)
	Duelist.on_hit_taken(self)
	_shake_strength = maxf(_shake_strength, 0.20)
	skills.train("vitality", 0.10 + minf(reduced, 20.0) * 0.01, true)
	skills.train("constitution", 0.08 + minf(reduced, 20.0) * 0.008, true)
	PlayerData.wear_armor(0.8)
	_spawn_damage_number(reduced)
	model.flash(Color(1.0, 0.2, 0.15))
	EventBus.entity_damaged.emit(self, reduced, source)

func _track_fall() -> void:
	if health.is_dead or is_swimming:
		_airborne = false
		return
	var grounded: bool = is_on_floor()
	if not grounded:
		if not _airborne:
			_airborne = true
			_fall_from_y = global_position.y
		else:
			_fall_from_y = maxf(_fall_from_y, global_position.y)
		return
	if not _airborne:
		return
	_airborne = false
	var drop: float = _fall_from_y - global_position.y
	if drop >= FALL_SAFE_HEIGHT:
		_apply_fall_impact(drop)
	elif drop > 1.4:
		skills.train("agility", 0.03, true)
	if drop > 0.35 and drop < FALL_SAFE_HEIGHT and model:
		# Even a short hop bends the knees; larger drops keep the hard-landing
		# pose above without changing fall damage thresholds.
		model.play_landing(clampf(drop / 8.0, 0.4, 0.75))

func _apply_fall_impact(drop: float) -> void:
	var agility: float = skills.get_value("agility")
	var constitution: float = skills.get_value("constitution")
	var mitigation: float = clampf(agility * 0.0045 + constitution * 0.0035, 0.0, 0.65)
	var raw: float = (drop - FALL_SAFE_HEIGHT) * health.max_health * FALL_DAMAGE_PER_METER
	var damage: float = maxf(raw * (1.0 - mitigation), 1.0)
	var severity: float = clampf(drop / 12.0, 0.4, 1.4)
	skills.train("agility", 0.1, true)
	skills.train("constitution", 0.07, true)
	if model:
		model.play_landing(severity)
	_shake_strength = maxf(_shake_strength, clampf(0.07 + severity * 0.07, 0.07, 0.18))
	VFX.burst(self, global_position + Vector3.UP * 0.15, Color(0.72, 0.67, 0.58), 10, 2.0, 0.06)
	EventBus.toast.emit("Hard landing  ·  %d fall damage" % roundi(damage), "warning")
	take_damage(damage, null, true)

func apply_knockback(impulse: Vector3) -> void:
	var outcome: String = _last_hit_outcome
	_last_hit_outcome = "hit"
	if health.is_dead:
		return
	var flat := Vector3(impulse.x, 0.0, impulse.z)
	if flat.length() < 0.01:
		return
	if outcome == "evaded":
		return
	if outcome == "parried":
		# A perfectly timed guard roots the player: the blow is turned aside.
		_kb = flat * 0.05
		return
	if outcome == "guarded":
		# An ordinary guard still skids a little; the feet brace instead of flying.
		_kb = flat * 0.3
		_stagger_t = maxf(_stagger_t, 0.1)
		VFX.burst(self, global_position + Vector3.UP * 1.0, Color(0.62, 0.82, 1.0), 6, 1.6, 0.05)
		return
	# Unprotected hits are a stumble rather than a shove: strength, constitution
	# and armour decide how much of the impulse the player simply absorbs.
	var poise: float = clampf(0.18 + skills.get_value("constitution") * 0.006 + skills.get_value("strength") * 0.003 + PlayerData.armor_value() * 0.006, 0.18, 0.65)
	var severity: float = flat.length()
	var shove: Vector3 = flat * (1.0 - poise) * 0.72
	if _stagger_t > 0.0:
		# Already off balance: do not stack shoves into a pinball.
		shove *= 0.55
	_kb = shove
	_stagger_t = maxf(_stagger_t, clampf(severity * 0.045, 0.18, 0.45))
	if model and severity >= 4.5:
		model.play_recoil(clampf(severity / 9.0, 0.45, 1.15))
	if severity >= 7.0:
		_shake_strength = maxf(_shake_strength, 0.12)

func _spawn_damage_number(amount: float) -> void:
	var dn: DamageNumber = DAMAGE_NUMBER_SCENE.instantiate()
	get_tree().current_scene.add_child(dn)
	dn.global_position = global_position + Vector3(0, 2.0, 0)
	dn.setup(amount, false, true)

func _on_died(source: Node) -> void:
	if GameManager.current_state == GameManager.GameState.DEAD:
		return
	if not bool(PlayerData.stats.get("death_pending", false)):
		PlayerData.stats["death_pending"] = true
		PlayerData.stats["death_count"] = int(PlayerData.stats.get("death_count", 0)) + 1
		if str(PlayerData.stats.get("death_cause", "")) != "old_age":
			PlayerData.stats["death_cause"] = "combat"
		if MMORPGNetwork.is_authority() and not WorldDeploymentGuard.production_mode:
			var lost_gold := mini(PlayerData.gold, int(ceil(PlayerData.gold * 0.05)))
			PlayerData.spend_gold(lost_gold)
			PlayerData.stats["last_death_gold"] = lost_gold
			for slot in PlayerData.equipment:
				var item: Dictionary = PlayerData.equipment[slot]
				if not item.is_empty():
					PlayerData.wear(str(slot), ItemDB.max_durability(item) * 0.10)
	print("[Player] Died")
	var expedition: Node = get_node_or_null("/root/DungeonExpedition")
	if expedition and expedition.active and active_dungeon():
		expedition.record_death()
		expedition.finish_expedition(false)
	GameManager.set_dead()
	EventBus.player_died.emit(str(PlayerData.stats.get("death_cause", "combat")))
	velocity = Vector3.ZERO
	model.play_death()
	if not MMORPGNetwork.is_online():
		SaveSystem.call_deferred("save_game")

func respawn_at_sanctuary() -> void:
	if _respawning or not health.is_dead or str(PlayerData.stats.get("death_cause", "")) == "old_age":
		return
	if MMORPGNetwork.is_online():
		MMORPGNetwork.request_respawn()
		return
	_respawning = true
	var dungeon := active_dungeon()
	if dungeon:
		await dungeon.exit_dungeon(false)
	var environment := environment_world()
	if environment and bool(get_meta("inside_cave", false)):
		environment.restore_from_save({"inside_cave": -1})
	complete_respawn(GameManager.spawn_position(0.4))
	SaveSystem.save_game()

func complete_respawn(destination: Vector3) -> void:
	_respawning = false
	global_position = destination
	velocity = Vector3.ZERO
	health.is_dead = false
	health.current_health = health.max_health * 0.5
	spiritual_energy = max_spiritual_energy * 0.5
	PlayerData.stats["death_pending"] = false
	PlayerData.stats["death_cause"] = ""
	GameManager.register_player(self)
	model.build(model.cfg.duplicate(true))
	refresh_age_visuals()
	health.health_changed.emit(health.current_health, health.max_health)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	EventBus.toast.emit("Recovered at Elyndor sanctuary. Skills, belongings and age retained.", "info")

func _set_bonus_mult() -> float:
	var w: Dictionary = PlayerData.equipment.get("weapon", {})
	if w.is_empty():
		return 1.0
	var sw: String = str(ItemDB.def(str(w.get("id", ""))).get("set", ""))
	if sw.is_empty():
		return 1.0
	for slot in ItemDB.ARMOR_SLOTS:
		var a: Dictionary = PlayerData.equipment.get(slot, {})
		if a.is_empty():
			continue
		if str(ItemDB.def(str(a.get("id", ""))).get("set", "")) == sw:
			return 1.12  # 12% set bonus for matching weapon + any set piece
	return 1.0
