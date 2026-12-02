extends Node
## Keeps its parent light breathing like a real flame, layered on top of the
## dungeon quality baseline so menu-driven quality changes stay authoritative.

@export var amount: float = 0.16

var _seed: float = 0.0

func _ready() -> void:
	_seed = float(get_instance_id() % 97)

func _process(_delta: float) -> void:
	var light := get_parent() as OmniLight3D
	if light == null:
		return
	var base: float = float(light.get_meta("quality_base_energy", light.light_energy))
	var t: float = Time.get_ticks_msec() * 0.001
	light.light_energy = base * (1.0 + amount * (sin(t * 7.0 + _seed) * 0.55 + sin(t * 19.0 + _seed * 1.7) * 0.45))
