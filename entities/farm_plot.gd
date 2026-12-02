# A garden bed the player can work with the normal E interaction.
extends Node3D
class_name FarmPlot

var plot_index: int = -1
var interact_range: float = 3.6

func _ready() -> void:
	add_to_group("interactable")

func can_interact() -> bool:
	return plot_index >= 0 and plot_index < FarmingSystem.plots.size()

func get_prompt() -> String:
	return FarmingSystem.plot_prompt(plot_index)

func interact(player: Node3D = null) -> void:
	FarmingSystem.interact_plot(plot_index, player)
