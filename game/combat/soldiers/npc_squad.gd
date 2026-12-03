extends Node3D
signal deployment_reset
## Ground formations use one instanced draw and pooled, frozen box bodies.
## Only dragon-struck soldiers enter full rigid-body simulation.

const PRESETS := [10, 100, 500]
const MAX_COUNT := 500
const SOLDIER_LAYER := 4
const CUBE_SIZE := 1.3
const SPACING := 2.1
const ORBIT_SPEED := 0.04
const COLORS := [Color(0.18,0.5,0.95), Color(0.95,0.35,0.12), Color(0.25,0.8,0.48), Color(0.7,0.35,0.95), Color(0.95,0.7,0.15)]

var enabled := false
var selected_count := 100
var bodies: Array[RigidBody3D] = []
var visuals: MultiMeshInstance3D
var last_tick_ms := 0.0
var tick_stages := Vector3.ZERO
var total_knockbacks := 0
var _dragon: CharacterBody3D
var _player: CharacterBody3D
var _terrain: Node
var _shape := BoxShape3D.new()
var _knocked: Dictionary = {}
var melee_down: Dictionary = {}
var fire_down: Dictionary = {}
var _orbit := 0.0
var _previous_dragon := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _neighbours: Dictionary = {}
var _model_transform := Transform3D.IDENTITY
## Optional formation strategy. Null retains the original rectangular squads.
var formation_behavior: Node

func _ready() -> void:
	process_physics_priority = 200
	_dragon = get_parent().get_node("Dragon")
	_player = get_parent().get_node("Player")
	_terrain = get_parent().get_node_or_null("Terrain3D")
	_rng.randomize()
	_shape.size = Vector3.ONE * CUBE_SIZE
	visuals = MultiMeshInstance3D.new()
	visuals.name = "PaladinSoldiers"
	var model := (load("res://assets/soldiers/paladin.glb") as PackedScene).instantiate()
	var source := model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var mesh := source.mesh.duplicate() as ArrayMesh
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/soldiers/paladin_albedo.jpeg")
	material.roughness = 0.8
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for surface in mesh.get_surface_count():
		mesh.surface_set_material(surface, material)
	var bounds := mesh.get_aabb()
	var model_scale := 1.85 / bounds.size.y
	_model_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * model_scale), Vector3(0, -bounds.position.y * model_scale - CUBE_SIZE * 0.5, 0))
	model.free()
	visuals.multimesh = MultiMesh.new()
	visuals.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	visuals.multimesh.use_colors = true
	visuals.multimesh.mesh = mesh
	visuals.multimesh.instance_count = MAX_COUNT
	visuals.multimesh.visible_instance_count = 0
	add_child(visuals)
	reset_dragon_motion()

func set_terrain_source(terrain: Node) -> void:
	_terrain = terrain

func get_active_count() -> int:
	return selected_count if enabled else 0

func get_march_speed() -> float:
	return maxf(0.0, float(_player.get("walk_speed")))

func get_knocked_count() -> int:
	return _knocked.size()

func reset_dragon_motion() -> void:
	_previous_dragon = _dragon.collision_shape.global_position

func configure(show_soldiers: bool, count: int) -> void:
	if count not in PRESETS:
		return
	selected_count = count
	enabled = show_soldiers
	melee_down.clear()
	if enabled and is_instance_valid(formation_behavior) and formation_behavior.has_method("begin_deployment"):
		formation_behavior.begin_deployment(self)
	_knocked.clear()
	while enabled and bodies.size() < count:
		var body := RigidBody3D.new()
		body.name = "Soldier_%03d" % bodies.size()
		body.mass = 1.0
		body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		body.freeze = true
		body.collision_layer = 0
		body.collision_mask = 0
		body.continuous_cd = true
		body.linear_damp = 0.18
		var collision := CollisionShape3D.new()
		collision.name = "Collision"
		collision.shape = _shape
		body.add_child(collision)
		# Register newly pooled physics bodies at their formation positions,
		# rather than briefly registering all of them inside a dragon at origin.
		body.position = get_formation_target(bodies.size())
		body.position.y = _ground_height(body.position) + CUBE_SIZE * 0.5 + 0.025
		add_child(body)
		body.add_collision_exception_with(_dragon)
		bodies.append(body)
	for i in bodies.size():
		var body := bodies[i]
		body.freeze = true
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
		body.collision_layer = SOLDIER_LAYER if enabled and i < count else 0
		body.collision_mask = 1 if enabled and i < count else 0
		if enabled and i < count:
			var target := get_formation_target(i)
			target.y = _ground_height(target) + CUBE_SIZE * 0.5 + 0.025
			body.global_transform = Transform3D(Basis.IDENTITY, target)
			set_soldier_tint(i, Color.WHITE)
	visuals.multimesh.visible_instance_count = get_active_count()
	reset_dragon_motion()
	_update_visuals()
	deployment_reset.emit()

func set_soldier_tint(index: int, tint: Color) -> void:
	var color := Color.WHITE
	if is_instance_valid(formation_behavior) and formation_behavior.has_method("get_team_color"):
		color = formation_behavior.get_team_color(index, selected_count)
	visuals.multimesh.set_instance_color(index, color * tint)

func _layout() -> Vector3i:
	if selected_count == 10:
		return Vector3i(1, 5, 2)
	if selected_count == 100:
		return Vector3i(4, 5, 5)
	return Vector3i(5, 10, 10)

func _formation_group(index: int) -> int:
	var layout := _layout()
	return index / (layout.y * layout.z)

func get_formation_target(index: int) -> Vector3:
	if is_instance_valid(formation_behavior):
		return formation_behavior.get_target(self,index)
	var layout := _layout()
	var per_group := layout.y * layout.z
	var group := index / per_group
	var slot := index % per_group
	var phase := _orbit + group * TAU / layout.x
	var radial := Vector3(sin(phase), 0, cos(phase))
	var tangent := Vector3(cos(phase), 0, -sin(phase))
	var capsule := _dragon.collision_shape.shape as CapsuleShape3D
	var radius := 14.0 + float(maxi(layout.y, layout.z)) * SPACING * 0.55 + capsule.radius
	var column := slot % layout.y
	var row := slot / layout.y
	return _dragon.global_position + radial * (radius + (row - (layout.z - 1) * 0.5) * SPACING) + tangent * (column - (layout.y - 1) * 0.5) * SPACING

func _ground_height(point: Vector3) -> float:
	if is_instance_valid(_terrain) and _terrain.has_method("get_ground_height"):
		return _terrain.get_ground_height(point)
	if is_instance_valid(_terrain) and _terrain.get("data") != null:
		var height: float = _terrain.data.get_height(point)
		if is_finite(height):
			return height
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 160.0, point - Vector3.UP * 600.0, 1, [_dragon.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return float(hit.position.y) if not hit.is_empty() else point.y - CUBE_SIZE * 0.5

func _physics_process(delta: float) -> void:
	if not enabled:
		return
	if is_instance_valid(formation_behavior):
		formation_behavior.advance(self,delta)
		return
	var started := Time.get_ticks_usec()
	var march_speed := get_march_speed()
	var layout := _layout()
	var capsule := _dragon.collision_shape.shape as CapsuleShape3D
	# Conservative outer-corner radius keeps every formation slot within the
	# same walking limit, including large formations and low debug speeds.
	var outer_radius := 14.0 + maxi(layout.y,layout.z) * SPACING * 0.55 + capsule.radius + (layout.y + layout.z - 2) * SPACING * 0.5
	var orbit_speed := minf(ORBIT_SPEED, march_speed / outer_radius)
	_orbit = fposmod(_orbit + orbit_speed * delta, TAU)
	_detect_dragon_contacts(delta)
	_build_neighbour_grid()
	var march_started := Time.get_ticks_usec()
	for i in selected_count:
		var body := bodies[i]
		if _knocked.has(i):
			_update_knocked(i, body, delta)
			continue
		var target := get_formation_target(i)
		var desired := target - body.global_position
		desired.y = 0.0
		var velocity := desired.limit_length(march_speed) + _separation(i) * 2.0
		var next := body.global_position + velocity.limit_length(march_speed) * delta
		next.y = _ground_height(next) + CUBE_SIZE * 0.5 + 0.025
		# March along sampled terrain. Full motion tests against Terrain3D for
		# every cube are costly; real box volumes remain queryable for dragon
		# sweeps, and struck units switch to physical world collision below.
		body.global_position = next
		if desired.length_squared() > 0.01:
			body.rotation = Vector3(0, atan2(-desired.x, -desired.z), 0)
	var draw_started := Time.get_ticks_usec()
	_update_visuals()
	tick_stages = Vector3(march_started - started, draw_started - march_started, Time.get_ticks_usec() - draw_started) / 1000.0
	last_tick_ms = (Time.get_ticks_usec() - started) / 1000.0

func _build_neighbour_grid() -> void:
	_neighbours.clear()
	for i in selected_count:
		if _knocked.has(i) or melee_down.has(i):
			continue
		var p := bodies[i].global_position
		var key := Vector2i(floori(p.x / SPACING), floori(p.z / SPACING))
		if not _neighbours.has(key):
			_neighbours[key] = []
		_neighbours[key].append(i)

func _separation(index: int) -> Vector3:
	var p := bodies[index].global_position
	var cell := Vector2i(floori(p.x / SPACING), floori(p.z / SPACING))
	var repel := Vector3.ZERO
	for x in range(-1, 2):
		for z in range(-1, 2):
			for other in _neighbours.get(cell + Vector2i(x,z), []):
				if other == index:
					continue
				var offset := p - bodies[other].global_position
				offset.y = 0.0
				var distance := offset.length()
				if distance > 0.001 and distance < CUBE_SIZE * 1.3:
					repel += offset / distance * (CUBE_SIZE * 1.3 - distance)
	return repel.limit_length(2.0)

func _detect_dragon_contacts(delta: float) -> void:
	var collision: CollisionShape3D = _dragon.collision_shape
	var center := collision.global_position
	var motion := center - _previous_dragon
	var speed := motion.length() / maxf(delta, 0.001)
	var radius: float = (collision.shape as CapsuleShape3D).radius
	var steps := clampi(ceili(motion.length() / maxf(0.5, radius * 0.6)), 1, 32)
	# R/reset or loading a distant checkpoint is a teleport, not a charge.
	if motion.length() > 80.0:
		steps = 1
		_previous_dragon = center
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = collision.shape
	query.collision_mask = SOLDIER_LAYER
	var space := get_world_3d().direct_space_state
	for step in range(steps + 1):
		query.transform = collision.global_transform
		query.transform.origin = _previous_dragon.lerp(center, float(step) / steps)
		for hit in space.intersect_shape(query, MAX_COUNT):
			var body := hit.collider as RigidBody3D
			var index := bodies.find(body)
			if index < 0 or _knocked.has(index) or melee_down.has(index):
				continue
			var away := body.global_position - query.transform.origin
			away.y = 0.0
			if away.length_squared() < 0.01:
				away = Vector3.RIGHT
			var charge := Vector3(motion.x, 0, motion.z).normalized()
			var direction := (away.normalized() * 0.55 + charge * 0.8).normalized()
			body.freeze = false
			body.sleeping = false
			body.apply_central_impulse(direction * clampf(speed * 0.7 + 7.0, 8.0, 30.0) + Vector3.UP * clampf(speed * 0.16 + 5.0, 5.0, 13.0))
			body.angular_velocity = Vector3(_rng.randf_range(-5,5), _rng.randf_range(-3,3), _rng.randf_range(-5,5))
			_knocked[index] = 0.0
			total_knockbacks += 1
	_previous_dragon = center

func _update_knocked(index: int, body: RigidBody3D, delta: float) -> void:
	_knocked[index] += delta
	var floor_y := _ground_height(body.global_position) + CUBE_SIZE * 0.5
	# Terrain3D creates collision patches near the player. Keep ejected cubes
	# above the sampled terrain even when they leave that physics patch.
	if body.global_position.y < floor_y:
		body.global_position.y = floor_y + 0.02
		body.linear_velocity.y = maxf(0.0, body.linear_velocity.y)
	if _knocked[index] > 2.0 and (body.sleeping or (body.global_position.y < floor_y + 0.3 and body.linear_velocity.length() < 2.5)):
		body.freeze = true
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
		body.rotation = Vector3.ZERO
		_knocked.erase(index)

func _update_visuals() -> void:
	if not enabled:
		return
	var bounds := AABB(bodies[0].global_position, Vector3.ZERO)
	var poses := is_instance_valid(formation_behavior) and formation_behavior.has_method("get_fighting_pose")
	for i in selected_count:
		var pose := bodies[i].global_transform
		if poses:
			pose = formation_behavior.get_fighting_pose(i, pose)
		visuals.multimesh.set_instance_transform(i, pose * _model_transform)
		bounds = bounds.expand(bodies[i].global_position)
	visuals.multimesh.custom_aabb = bounds.grow(CUBE_SIZE * 2.0)
