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

# --- Movement constants ---
const ACCELERATION_TIME: float = 0.18   # seconds to reach full speed
const DECELERATION_TIME: float = 0.32   # seconds to come to a stop
const SPRINT_SPEED_MULT: float = 1.55
const SPRINT_STAMINA_DRAIN: float = 22.0  # units per second
const DODGE_DISTANCE: float = 6.0
const DODGE_COOLDOWN: float = 0.9
const AIR_DAMPING: float = 0.15   # fraction of X/Z velocity lost per second airborne
# Fall damage: heights above FALL_SAFE_HEIGHT hurt unless agility/constitution
# carry the landing.
const FALL_SAFE_HEIGHT: float = 4.2
const FALL_DAMAGE_PER_METER: float = 0.05
var _airborne: bool = false
var _fall_from_y: float = 0.0
var is_stealthed: bool = false
var _stealth_training_clock: float = 0.0
var _stealth_strike_pending: bool = false
var is_dodging: bool = false
var _dodge_timer: float = 0.0
var _dodge_input_dir: Vector3 = Vector3.ZERO
var _sprint_stamina: float = 100.0

@export var selected_element: String = "fire"
var _selected_element_index: int = 0
var _spell_cooldown: float = 0.0

# --- Movement ---
@export var walk_speed: float = Constants.PLAYER_WALK_SPEED
@export var jump_velocity: float = Constants.PLAYER_JUMP_VELOCITY
var gravity: float = Constants.PLAYER_GRAVITY
var is_swimming: bool = false
var speed_mod: float = 1.0
var dungeon_water_factor: float = 1.0

# --- Combat ---
@export var attack_damage: float = Constants.BASE_MELEE_DAMAGE
var can_attack: bool = true
var _combat_combo_count: int = 0

# --- UI & World ---
@export var ui_score: int = 0
var _ui_score_clock: float = 0.0

# --- Skills ---
enum SkillGroup {
	Combat,
	Crafting,
	Gathering,
	Social,
	Movement,
}

# --- Combat ---
var _kb: Vector3 = Vector3.ZERO

func _process_input(event) -> void:
	# Sprint: Shift enables speed boost at stamina cost
	if event.is_action_pressed("sprint") and not is_swimming and not is_dodging and not is_stealthed and not guarding and _sprint_stamina > 0.0:
		pass  # Handled in _physics_process via Input.is_action_pressed

	# Dodge roll
	if event.is_action_just_pressed("dodge") and _dodge_timer <= 0.0 and not is_swimming and not is_dodging and is_on_floor() and not GameManager.input_locked:
		_dodge_input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if _dodge_input_dir.length() < 0.1:
			_dodge_input_dir = Vector3(0.0, 0.0, 1.0)
		is_dodging = true
		_dodge_timer = DODGE_COOLDOWN
		var evade_mastery: float = skills.get_value("evasion")
		var dodge_speed: float = 10.5 + minf(evade_mastery * 0.025, 2.0)
		velocity.x = transform.basis.x.dot(_dodge_input_dir) * dodge_speed
		velocity.z = transform.basis.z.dot(_dodge_input_dir) * dodge_speed
		var invuln: float = minf(0.38, 0.28 + evade_mastery * 0.0015)
		_dodge_window = invuln

	# PvP flag toggle
	if event.is_action_just_pressed("ui_accept") and is_on_floor():
		pvp_flag = !pvp_flag

func _physics_process(delta: float) -> void:
	var locked: bool = GameManager.input_locked
	var input_dir := Vector2.ZERO
	if not locked:
		input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction: Vector3 = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	var environment_for_climb := environment_world()
	if environment_for_climb and environment_for_climb.has_method("is_player_climbing") and environment_for_climb.is_player_climbing(self):
		environment_for_climb.update_climbing(self, input_dir, delta)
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

	# Sprint: holding Shift grants 55% speed at the cost of stamina.
	var is_sprinting: bool = Input.is_action_pressed("sprint") and not locked and not is_swimming and not guarding and _sprint_stamina > 0.0
	if is_sprinting:
		_sprint_stamina = maxf(_sprint_stamina - SPRINT_STAMINA_DRAIN * delta, 0.0)
	speed_mod = 1.0
	if is_sprinting and _sprint_stamina > 0.0:
		speed_mod = SPRINT_SPEED_MULT
	elif not is_sprinting and _sprint_stamina < 100.0:
		_sprint_stamina = minf(100.0, _sprint_stamina + 40.0 * delta)

	var speed: float = walk_speed * skills.speed_mult() * TamingMountSystem.movement_multiplier() * speed_mod
	if is_swimming and skills.is_cultivation_technique_active("flowing_breath"):
		speed *= 1.15
	if is_stealthed:
		speed *= 0.52
	if not in_dungeon:
		dungeon_water_factor = 1.0
	speed *= dungeon_water_factor
	if model:
		model.set_stealth_stance(is_stealthed)
		if input_dir.length() > 0.1 and not is_sprinting:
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
		# Accelerate toward full speed over ACCELERATION_TIME seconds.
		var max_change: float = (speed / ACCELERATION_TIME) * delta
		velocity.x = move_toward(velocity.x, direction.x * speed, max_change)
		velocity.z = move_toward(velocity.z, direction.z * speed, max_change)
	else:
		# Decelerate to a stop over DECELERATION_TIME seconds.
		var max_change: float = (speed / DECELERATION_TIME) * delta
		velocity.x = move_toward(velocity.x, 0, max_change)
		velocity.z = move_toward(velocity.z, 0, max_change)

	# Knockback from enemy hits: a short stumble rather than a long slide, so
	# the player keeps footing and can answer back.
	velocity.x += _kb.x
	velocity.z += _kb.z
	_kb = _kb.move_toward(Vector3.ZERO, 44.0 * delta)

	if not locked and Input.is_action_just_pressed("jump") and is_on_floor() and not is_swimming:
		velocity.y = jump_velocity

	move_and_slide()
	_push_loose_props()

	if is_dodging and _dodge_timer > 0.0:
		_dodge_timer -= delta
		var invuln_mult: float = clampf(_dodge_timer / DODGE_COOLDOWN, 0.0, 1.0)
		# During dodge, grant brief invulnerability
		if has_signal("damage_taken"):
			pass  # Invuln handled by combat component

		if _dodge_timer <= 0.0:
			is_dodging = false

	# Camera bob & FOV tied to sprint
	_camera_bob_clock += delta * (10.5 if is_sprinting else 7.2)
	var stride: float = 1.65 if is_sprinting else 2.15
	var target_fov: float = 60.0 + (5.5 if is_sprinting else 0.0) + _scale_fov_bonus

	# PvP flag visual indicator
	if is_on_floor() and not is_swimming and not is_dodging:
		if pvp_flag:
			# Brief flash when PvP toggled on - handled by UI/material
		 pass

# --- Combat ---
func _try_attack() -> void:
	if _spell_cooldown > 0.0 or guarding or is_swimming or is_dodging or health.is_dead: return
	# ... existing attack logic

func _try_heavy_attack() -> void:
	if _heavy_cooldown > 0.0 or health.is_dead or guarding or is_swimming or is_dodging: return
	# ... existing heavy attack logic

# --- Dodge integration with duelist flow ---
func _enter_flow_state() -> void:
	# When PvP flag is on and player lands consecutive hits, enter Flow state
	if pvp_flag and _combat_combo_count >= 3:
		# Flow: next successful guard/dodge grants a decisive counter-strike
		# This is the "Flowing Reprise" mechanic from duelist.gd
		_flow_active = true
		_flow_timer = 3.0  # 3 second window

func _on_flow_expire() -> void:
	_flow_active = false

# --- UI ---
func _ready() -> void:
	_camera_bob_clock = 0.0
	_stealth_training_clock = 0.0
	_attack_hold_t = 0.0
	_ui_score_clock = 0.0
	pvp_flag = false  # Start with PvP disabled
	_scale_fov_bonus = 0.0

func _notification(what: int) -> void:
	if what == NOTIFICATION_POST_ENTITY:
		# Subscribe to damage events for PvP flow tracking
		if has_signal("damage_taken"):
		 pass  # Connected in combat component

# --- Age-based combat gates ---
func get_damage_multiplier() -> float:
	return maturity_stage().get("damage", 1.0)

func get_vulnerability_multiplier() -> float:
	return maturity_stage().get("taken", 1.0)