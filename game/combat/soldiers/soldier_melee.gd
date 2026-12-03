extends "res://game/combat/soldiers/soldier_fear.gd"

const STRIKE_RANGE := 2.05
const SEARCH_RANGE := 9.0
const STRIKE_TIME := 0.28
const TEAM_COLORS := [Color(0.43, 0.67, 1.0), Color(1.0, 0.48, 0.39)]

var _homes := PackedVector3Array()
var _rally := PackedVector3Array()
var _targets := PackedInt32Array()
var _positions := PackedVector3Array()
var _left_rally := PackedByteArray()
var _health := PackedFloat32Array()
var _attack_wait := PackedFloat32Array()
var _swing := PackedFloat32Array()
var _search_wait := 0.0
var _living := [0, 0]
var _available := [-1, -1]
var _axis := Vector3.FORWARD
var _ray := PhysicsRayQueryParameters3D.new()
var strikes := 0
var casualties := [0, 0]

func _team(index: int, count: int) -> int:
	return 0 if index < (count + 1) / 2 else 1

func get_team_color(index: int, count: int) -> Color:
	return TEAM_COLORS[_team(index, count)]

func begin_deployment(squad: Node3D) -> void:
	var count: int = squad.selected_count
	_count = count
	strikes = 0
	casualties = [0, 0]
	_search_wait = 0.0
	var half := ceili(count / 2.0)
	_living = [half, count - half]
	_axis = -squad._dragon.global_basis.z
	_axis.y = 0.0
	_axis = _axis.normalized()
	if _axis.is_zero_approx():
		_axis = Vector3.FORWARD
	var right := _axis.cross(Vector3.UP)
	var spacing: float = settings[&"fear_spacing"]
	var columns := ceili(sqrt(float(half)) * 1.4)
	var rows := ceili(float(half) / columns)
	var depth := rows * spacing + 5.0
	var center := _find_field(squad, right, columns * spacing * 0.5 + 3.0, depth + 3.0)
	_homes.resize(count)
	_rally.resize(count)
	_targets.resize(count)
	_targets.fill(-1)
	_positions.resize(count)
	_left_rally.resize(count)
	_left_rally.fill(0)
	_available = [-1, -1]
	_health.resize(count)
	_attack_wait.resize(count)
	_swing.resize(count)
	_swing.fill(0.0)
	_velocities.resize(count)
	_velocities.fill(Vector3.ZERO)
	_ray.collision_mask = 1
	_ray.exclude = [squad._dragon.get_rid(), squad._player.get_rid()]
	for i in count:
		var team := _team(i, count)
		var sign := 1.0 if team == 0 else -1.0
		var slot := i if team == 0 else i - half
		var column := slot % columns - (columns - 1) * 0.5
		var row := floori(float(slot) / columns)
		_homes[i] = center + right * column * spacing - _axis * sign * (5.0 + row * spacing)
		_rally[i] = center + right * column * spacing + _axis * sign * depth
		_health[i] = 3.0 + float((slot * 7 + team * 3) % 5) * 0.22
		_attack_wait[i] = float((slot * 19 + team * 13) % 31) / 40.0

func _find_field(squad: Node3D, right: Vector3, width: float, depth: float) -> Vector3:
	var origin: Vector3 = squad._dragon.global_position
	var seed := origin + _axis * (100.0 + depth)
	var extent := right.abs() * width + _axis.abs() * depth
	var terrain: Node = squad._terrain
	var castle := squad.get_parent().get_node_or_null("DestructibleCastle")
	var best := seed
	var score := INF
	for step in 9:
		for lane in [0, -1, 1, -2, 2]:
			var point: Vector3 = seed + _axis * (step * 27.0) + right * (lane * maxf(42.0, width + 12.0))
			if terrain.has_method("contains_deployment") and not terrain.contains_deployment(point, extent.x, extent.z):
				continue
			if castle != null and castle.enabled:
				var field := AABB(Vector3(point.x - extent.x, -100.0, point.z - extent.z), Vector3(extent.x * 2.0, 800.0, extent.z * 2.0))
				if field.intersects(castle._castle_bounds.grow(5.0)):
					continue
			var low := INF
			var high := -INF
			for x in [-1.0, 0.0, 1.0]:
				for z in [-1.0, 0.0, 1.0]:
					var height: float = squad._ground_height(point + right * x * width + _axis * z * depth)
					low = minf(low, height)
					high = maxf(high, height)
			if high - low < 1.5:
				return point
			if high - low < score:
				best = point
				score = high - low
	if score == INF and terrain.has_method("clamp_deployment"):
		return terrain.clamp_deployment(seed, extent.x, extent.z)
	return best

func get_target(squad: Node3D, index: int) -> Vector3:
	if _count != squad.selected_count:
		begin_deployment(squad)
	return _homes[index]

func advance(squad: Node3D, delta: float) -> void:
	var started := Time.get_ticks_usec()
	squad._detect_dragon_contacts(delta)
	squad._build_neighbour_grid()
	_search_wait -= delta
	if _search_wait <= 0.0:
		_refresh_targets(squad)
		_search_wait = 0.16
	var speed: float = squad.get_march_speed()
	var mouth: Transform3D = squad._dragon.lava_breath.get_mouth_transform()
	var breathing: bool = squad._dragon.lava_breath.is_active() and squad._dragon.lava_breath._delay <= 0.0
	var keep := get_keep_radius(squad)
	var response := 1.0 - exp(-float(settings[&"fear_reaction"]) * delta)
	var damage := {}
	for i in _count:
		if squad.melee_down.has(i):
			continue
		var body: RigidBody3D = squad.bodies[i]
		_swing[i] = maxf(0.0, _swing[i] - delta)
		if squad._knocked.has(i):
			_swing[i] = 0.0
			_velocities[i] = Vector3.ZERO
			squad._update_knocked(i, body, delta)
			continue
		_attack_wait[i] = maxf(0.0, _attack_wait[i] - delta)
		var point := body.global_position
		var enemy := _targets[i]
		var target := _rally[i]
		var enemy_team := 1 - _team(i, _count)
		var engaged: bool = enemy >= 0 and not squad.melee_down.has(enemy) and not squad._knocked.has(enemy)
		if engaged:
			target = squad.bodies[enemy].global_position
		elif _available[enemy_team] >= 0:
			var gap := Vector2(target.x - point.x, target.z - point.z)
			if gap.length_squared() < 4.0:
				_left_rally[i] = 1
			if _left_rally[i] != 0:
				target = squad.bodies[_available[enemy_team]].global_position
		var facing := target - point
		var height_gap := absf(facing.y)
		facing.y = 0.0
		var distance := facing.length()
		var wanted := Vector3.ZERO
		var flee := point - Vector3(squad._dragon.global_position)
		var close_to_dragon := absf(flee.y) < 12.0
		flee.y = 0.0
		var dodge := get_breath_avoidance(point, mouth, float(i)) if breathing else Vector3.ZERO
		if not dodge.is_zero_approx() or (close_to_dragon and flee.length() < keep):
			facing = (dodge * 2.0 + flee.normalized()).normalized()
			wanted = facing * speed
		elif _living[enemy_team] > 0:
			if engaged and distance <= STRIKE_RANGE and height_gap < 1.7:
				if _attack_wait[i] <= 0.0 and _clear_strike(squad, point, target):
					damage[enemy] = float(damage.get(enemy, 0.0)) + 1.0
					_attack_wait[i] = 0.68 + float((i * 7 + strikes) % 23) * 0.016
					_swing[i] = STRIKE_TIME
					strikes += 1
			elif distance > 0.5:
				wanted = facing.limit_length(speed)
		wanted += squad._separation(i) * 1.7
		_velocities[i] = _velocities[i].lerp(wanted.limit_length(speed), response).limit_length(speed)
		var next := point + _velocities[i] * delta
		next.y = squad._ground_height(next) + squad.CUBE_SIZE * 0.5 + 0.025
		body.global_position = next
		if facing.length_squared() > 0.01:
			var yaw := atan2(-facing.x, -facing.z)
			body.rotation.y = rotate_toward(body.rotation.y, yaw, 4.0 * delta)
	# Resolve after both sides act so simultaneous blows can defeat both units.
	for i in damage:
		_health[i] -= damage[i]
		if _health[i] <= 0.0:
			_fall(squad, i)
	squad._update_visuals()
	squad.last_tick_ms = (Time.get_ticks_usec() - started) / 1000.0

func _clear_strike(squad: Node3D, from: Vector3, to: Vector3) -> bool:
	_ray.from = from + Vector3.UP * 0.45
	_ray.to = to + Vector3.UP * 0.45
	return squad.get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()

func _refresh_targets(squad: Node3D) -> void:
	var grids := [{}, {}]
	_living = [0, 0]
	_available = [-1, -1]
	for i in _count:
		if squad.melee_down.has(i) or squad.fire_down.has(i):
			continue
		var team := _team(i, _count)
		_living[team] += 1
		if squad._knocked.has(i):
			continue
		if _available[team] < 0:
			_available[team] = i
		_positions[i] = squad.bodies[i].global_position
		var cell := _search_cell(_positions[i])
		if not grids[team].has(cell):
			grids[team][cell] = []
		grids[team][cell].append(i)
	for i in _count:
		_targets[i] = -1
		if squad.melee_down.has(i) or squad._knocked.has(i):
			continue
		var point := _positions[i]
		var cell := _search_cell(point)
		var grid: Dictionary = grids[1 - _team(i, _count)]
		if grid.is_empty():
			continue
		var best := SEARCH_RANGE * SEARCH_RANGE
		for x in range(-1, 2):
			for z in range(-1, 2):
				var bucket: Variant = grid.get(cell + Vector2i(x, z))
				if bucket == null:
					continue
				for j in bucket:
					var other := _positions[j]
					if absf(other.y - point.y) > 2.0:
						continue
					var distance := point.distance_squared_to(other)
					if distance < best:
						best = distance
						_targets[i] = j

func _search_cell(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / SEARCH_RANGE), floori(point.z / SEARCH_RANGE))

func _fall(squad: Node3D, index: int) -> void:
	var team := _team(index, _count)
	casualties[team] += 1
	_living[team] -= 1
	squad.melee_down[index] = true
	_swing[index] = 0.0
	var body: RigidBody3D = squad.bodies[index]
	body.collision_layer = 0
	body.collision_mask = 0
	body.rotation.z = PI * (0.49 if index % 2 == 0 else -0.49)
	body.global_position.y = squad._ground_height(body.global_position) + 0.28

func get_fighting_pose(index: int, pose: Transform3D) -> Transform3D:
	if _swing[index] > 0.0:
		var lunge := sin(PI * _swing[index] / STRIKE_TIME)
		pose.origin -= pose.basis.z * lunge * 0.33
		pose.basis = pose.basis.rotated(pose.basis.x.normalized(), -lunge * 0.23)
	return pose
