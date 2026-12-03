extends Node

const DRAGON_WORKSHOP = preload("res://game/ui/dragon_workshop.gd")

@export var alternate_dragon_model: PackedScene
@export var alternate_dragon_name: String


func _enter_tree() -> void:
	if alternate_dragon_model == null:
		return
	# Keep the Dragon actor in its authored order so siblings can use its ready
	# components during startup. Only its visual child is pluggable.
	var visual_root := $Dragon/VisualRoot
	var original := visual_root.get_child(0)
	visual_root.remove_child(original)
	original.free()
	visual_root.add_child(alternate_dragon_model.instantiate())
	$Dragon.set_meta(&"workshop_name", alternate_dragon_name)
	$Dragon.set_meta(&"workshop_model", alternate_dragon_model)
	var model_name := alternate_dragon_model.resource_path.get_file().get_basename()
	$Dragon.set_meta(&"workshop_profile", "user://%s_shape.cfg" % model_name)


func _ready() -> void:
	$UI.player = $Player
	var workshop := DRAGON_WORKSHOP.new()
	workshop.name = "DragonWorkshop"
	workshop.dragon = $Dragon
	add_child(workshop)
