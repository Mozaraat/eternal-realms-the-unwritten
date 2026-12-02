# OnboardingGuide — first-session prompts so a new player knows what to do.
# Lightweight: uses EventBus toasts/activity, never blocks gameplay.
extends Node

const TIP_ORDER := [
	"move",
	"look",
	"attack",
	"inventory",
	"interact",
	"map",
	"save",
]

var _shown: Dictionary = {}
var _clock: float = 0.0
var _session_started: bool = false
var _attack_seen: bool = false
var _moved: bool = false

func _ready() -> void:
	add_to_group("onboarding")
	set_process(true)
	if not EventBus.entity_damaged.is_connected(_on_damaged):
		EventBus.entity_damaged.connect(_on_damaged)
	call_deferred("_begin_if_new")

func _begin_if_new() -> void:
	var flags: Dictionary = PlayerData.stats.get("onboarding", {}) if PlayerData.stats.get("onboarding", null) is Dictionary else {}
	_shown = flags.duplicate(true)
	if bool(_shown.get("complete", false)):
		_session_started = false
		set_process(false)
		return
	_session_started = true
	await get_tree().create_timer(1.2).timeout
	if not is_inside_tree() or GameManager.current_state != GameManager.GameState.PLAYING:
		return
	_tip("move", "WASD to walk · mouse to look", "info")
	await get_tree().create_timer(5.0).timeout
	_tip("attack", "%s to attack · hold then release for a heavy strike · %s to kick · %s to guard · %s to dodge" % [UIKit.binding_text("attack"), UIKit.binding_text("kick"), UIKit.binding_text("guard"), UIKit.binding_text("dodge")], "info")
	await get_tree().create_timer(6.0).timeout
	_tip("inventory", "Press %s for inventory · %s for quest goals · %s for your field journal · %s to talk, gather, or use a station" % [UIKit.binding_text("menu_inventory"), UIKit.binding_text("menu_quests"), UIKit.binding_text("menu_journal"), UIKit.binding_text("interact")], "info")
	await get_tree().create_timer(7.0).timeout
	_tip("chronicle", "Press %s for the Chronicle · every deed leaves ink, and the world remembers" % UIKit.binding_text("menu_chronicle"), "story")
	await get_tree().create_timer(7.0).timeout
	_tip("map", "Press %s for the world map · %s for local chat" % [UIKit.binding_text("menu_map"), UIKit.binding_text("menu_chat")], "info")
	await get_tree().create_timer(8.0).timeout
	_tip("save", "F5 quick-saves · progress also saves when you quit", "info")

func _process(delta: float) -> void:
	if not _session_started or GameManager.current_state != GameManager.GameState.PLAYING:
		return
	_clock += delta
	var player = GameManager.player
	if player == null:
		return
	if not _moved and player is CharacterBody3D:
		var v: Vector3 = (player as CharacterBody3D).velocity
		if Vector2(v.x, v.z).length() > 0.8:
			_moved = true
			_mark("moved")
	# Complete after enough play or all core tips shown
	if _clock > 180.0 or (_shown.has("save") and _shown.has("attack") and _moved):
		_mark("complete")
		_session_started = false
		set_process(false)

func _on_damaged(target: Node, _amount: float, source: Node) -> void:
	if source == GameManager.player and not _attack_seen:
		_attack_seen = true
		_tip("first_hit", "Good strike — chain hits for flow techniques", "combat")

func _tip(id: String, text: String, kind: String = "info") -> void:
	if bool(_shown.get(id, false)):
		return
	_mark(id)
	EventBus.toast.emit(text, kind)
	EventBus.activity.emit(text, "world")

func _mark(id: String) -> void:
	_shown[id] = true
	PlayerData.stats["onboarding"] = _shown.duplicate(true)
