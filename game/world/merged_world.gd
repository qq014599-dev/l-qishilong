extends Node
## Builds the playable world around the imported terrain and owns debug travel.

enum Location { MOUNTAIN = 1, CASTLE = 2 }

const Grassland := preload("res://game/world/merged_grassland.gd")
const MountainOutpost := preload("res://game/world/mountain/mountain_outpost.gd")
const MOUNTAIN_SPAWN := Vector3(223.143, 0, -1833.08)
const CASTLE_OFFSET := Vector3(125, 0, 0)
const RIDER_OFFSET := Vector3(0, 0.1, 14)

var ground: Grassland
var current_location: Location = Location.MOUNTAIN
var _pending_destination: int = -1

@onready var _terrain: Terrain3D = $"../Terrain3D"
@onready var _dragon: CharacterBody3D = $"../Dragon"
@onready var _player: CharacterBody3D = $"../Player"
@onready var _flow = $"../CharacterDragonFlow"
@onready var _squad = $"../NPCSquad"
@onready var _castle = $"../DestructibleCastle"


func _ready() -> void:
	set_process(false)
	call_deferred("_setup")


func _setup() -> void:
	var bounds := _terrain_bounds()
	ground = Grassland.new()
	ground.name = "MergedGrassland"
	ground.terrain = _terrain
	ground.mountain = bounds
	get_parent().add_child(ground)
	_squad.set_terrain_source(ground)

	_castle.position = Vector3(bounds.position.x - 250, 0, -1833)
	_castle.set_size_multiplier(3.0)
	_castle.rebuild()

	var outpost := MountainOutpost.new()
	outpost.name = "MountainOutpost"
	outpost.terrain = _terrain
	outpost.origin = MOUNTAIN_SPAWN
	outpost.playable_bounds = bounds.grow(Grassland.OUTER)
	get_parent().add_child(outpost)

	# Shorter grass reveals the small-scale stonework and the mountain trails.
	var grass: ShaderMaterial = _terrain.get_node("Terrain3DParticles").process_material
	grass.set_shader_parameter(&"min_scale", Vector3(0.088, 0.42, 0.088))
	grass.set_shader_parameter(&"max_scale", Vector3(0.11, 0.85, 0.11))
	grass.set_shader_parameter(&"clod_scale_boost", 0.72)
	grass.set_shader_parameter(&"position_offset", Vector3(0.0, 0.31, 0.0))


func _terrain_bounds() -> Rect2:
	var region_size: float = _terrain.region_size * _terrain.vertex_spacing
	var low := Vector2(INF, INF)
	var high := -low
	var regions: PackedVector2Array = _terrain.data.get_region_locations()
	for region in regions:
		low = low.min(region * region_size)
		high = high.max((region + Vector2.ONE) * region_size)
	return Rect2(low, high - low)


func travel_to(destination: int) -> void:
	if destination not in [Location.MOUNTAIN, Location.CASTLE]:
		return
	_pending_destination = destination
	if _can_travel():
		_finish_travel()
	else:
		set_process(true)


func _process(_delta: float) -> void:
	if _can_travel():
		_finish_travel()


func _can_travel() -> bool:
	return ground != null and _flow.mount_state in [
		_flow.MountState.ON_FOOT,
		_flow.MountState.MOUNTED,
	]


func _finish_travel() -> void:
	var destination := _pending_destination
	_pending_destination = -1
	set_process(false)

	var point: Vector3 = MOUNTAIN_SPAWN if destination == Location.MOUNTAIN else _castle.position + CASTLE_OFFSET
	point.y = ground.get_ground_height(point) + 0.15
	_dragon.global_position = point
	_dragon.velocity = Vector3.ZERO
	_player.global_position = point + RIDER_OFFSET
	_player.velocity = Vector3.ZERO
	_squad.configure(_squad.enabled, _squad.selected_count)
	_squad.reset_dragon_motion()
	current_location = destination as Location
