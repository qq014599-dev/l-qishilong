extends Node3D

@export var active_on_start := false
@export var map_origin := Vector3(719.6658, 3731.164, 1946.551)

@onready var map_model: Node3D = $MapModel
@onready var player_spawn: Marker3D = $PlayerSpawn
@onready var dragon_spawn: Marker3D = $DragonSpawn

var collision_shape_count := 0
var collision_build_complete := false


func _ready() -> void:
	map_model.position = -map_origin
	_collect_imported_collision()
	set_scene_active(active_on_start)


func set_scene_active(enabled: bool) -> void:
	visible = enabled
	for node in find_children("*", "CollisionShape3D", true, false):
		(node as CollisionShape3D).disabled = not enabled


func get_player_spawn_position() -> Vector3:
	return player_spawn.global_position


func get_dragon_spawn_position() -> Vector3:
	return dragon_spawn.global_position


func _collect_imported_collision() -> void:
	collision_shape_count = find_children("*", "CollisionShape3D", true, false).size()
	collision_build_complete = collision_shape_count > 0
	if not collision_build_complete:
		push_error("Scene2 has no baked collision shapes. Reimport Map_SFR_Demo_1.fbx.")
	else:
		print("Scene2 baked collision ready: ", collision_shape_count, " shapes")
