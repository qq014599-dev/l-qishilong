extends Node
## Opt-in combat layered over NPCSquad, without changing its formation code.
const CELL := 4.0
var states: Dictionary = {}
var total_ignitions := 0
var update_ms := 0.0
var _grid: Dictionary = {}
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()

func get_burning_count() -> int:
	var count := 0
	for state in states.values():
		if state.burn > 0.0:
			count += 1
	return count

func get_down_count() -> int:
	var count := 0
	for state in states.values():
		if state.health <= 0.0:
			count += 1
	return count

func reset(squad: Node3D) -> void:
	for index in states:
		if index >= squad.bodies.size():
			continue
		var body: RigidBody3D = squad.bodies[index]
		if states[index].locked:
			body.freeze = true
			body.linear_velocity = Vector3.ZERO
			body.angular_velocity = Vector3.ZERO
			squad._knocked.erase(index)
			if squad.enabled and index < squad.selected_count:
				var point: Vector3 = squad.get_formation_target(index)
				point.y = squad._ground_height(point)+squad.CUBE_SIZE*0.5+0.025
				body.global_transform = Transform3D(Basis.IDENTITY,point)
		if index < squad.visuals.multimesh.instance_count:
			squad.set_soldier_tint(index, Color.WHITE)
	states.clear()
	squad.fire_down.clear()
	_grid.clear()
	squad._update_visuals()

func advance(delta: float, jet: MultiMeshInstance3D, squad: Node3D, settings: Dictionary) -> void:
	var started := Time.get_ticks_usec()
	if not squad.enabled:
		if not states.is_empty():
			reset(squad)
		return
	# configure() resets all physical knock states, including a same-count reset.
	# Detect that event without requiring a new hook in NPCSquad.
	for index in states.keys():
		if squad.melee_down.has(index):
			states.erase(index)
			continue
		if index >= squad.selected_count or (states[index].locked and not squad._knocked.has(index)):
			reset(squad)
			break
	_grid.clear()
	for i in squad.selected_count:
		if squad.melee_down.has(i) or (states.has(i) and states[i].health <= 0.0):
			continue
		var p: Vector3 = squad.bodies[i].global_position
		var cell := Vector2i(floori(p.x/CELL),floori(p.z/CELL))
		if not _grid.has(cell):
			_grid[cell] = []
		_grid[cell].append(i)
	var hits := {}
	var directions := {}
	var space := squad.get_world_3d().direct_space_state
	var exclude: Array[RID] = [squad._dragon.get_rid()]
	for segment in jet.get_damage_segments():
		var a: Vector3 = segment.from
		var b: Vector3 = segment.to
		var radius: float = segment.radius+squad.CUBE_SIZE*0.5
		var low := a.min(b)-Vector3.ONE*radius
		var high := a.max(b)+Vector3.ONE*radius
		for x in range(floori(low.x/CELL),floori(high.x/CELL)+1):
			for z in range(floori(low.z/CELL),floori(high.z/CELL)+1):
				for index in _grid.get(Vector2i(x,z),[]):
					if hits.has(index):
						continue
					var point: Vector3 = squad.bodies[index].global_position
					if point.y < low.y or point.y > high.y:
						continue
					var closest := Geometry3D.get_closest_point_to_segment(point,a,b)
					if point.distance_squared_to(closest) > radius*radius:
						continue
					# Expanded fire volume must not reach around or through a wall.
					if point.distance_squared_to(closest) > 0.001:
						var obstruction := space.intersect_ray(PhysicsRayQueryParameters3D.create(closest,point,1,exclude))
						if not obstruction.is_empty():
							continue
					hits[index] = true
					directions[index] = segment.direction
	for index in hits:
		if not states.has(index):
			states[index] = {"health":float(settings[&"ref_health"]),"exposure":0.0,"burn":0.0,"locked":false,"time":0.0,"char":0.0}
		var state: Dictionary = states[index]
		state.exposure += delta
		state.health -= float(settings[&"ref_direct_damage"])*delta
		if state.exposure >= float(settings[&"ref_ignite_delay"]):
			state.burn = float(settings[&"ref_burn_time"])
			if not state.locked:
				_topple(index,squad,directions[index],settings)
				state.locked = true
				total_ignitions += 1
	var burning: Array[Vector3] = []
	var recovered: Array[int] = []
	for index in states:
		var state: Dictionary = states[index]
		var body: RigidBody3D = squad.bodies[index]
		state.time += delta
		if state.burn > 0:
			state.burn = maxf(0,state.burn-delta)
			state.health -= float(settings[&"ref_burn_damage"])*delta
			burning.append(body.global_position)
		state.char = minf(1.0,float(state.char)+delta*(0.7 if state.burn>0 else 0.0))
		if state.health <= 0.0 and not state.locked:
			_topple(index,squad,Vector3.UP,settings)
			state.locked = true
		if state.health <= 0.0:
			squad.fire_down[index] = true
		if state.locked:
			# The original manager handles world collision and terrain fallback;
			# keep its recovery timer held until this optional battle resolves.
			squad._knocked[index] = 0.0
			if state.time > 2.0 and (body.sleeping or body.linear_velocity.length()<0.8):
				body.freeze = true
				body.linear_velocity = Vector3.ZERO
				body.angular_velocity = Vector3.ZERO
			if state.health>0 and state.burn<=0 and state.time>3.0:
				body.freeze = true
				body.rotation = Vector3.ZERO
				squad._knocked.erase(index)
				recovered.append(index)
		var shade: float = lerpf(1.0,0.18,state.char)
		squad.set_soldier_tint(index, Color(shade, shade * 0.94, shade * 0.88))
	for index in recovered:
		states.erase(index)
		# Surviving soldiers recover their original appearance when rejoining.
		squad.set_soldier_tint(index, Color.WHITE)
	if jet.emit_burning(delta, burning, settings):
		jet.draw(settings)
	update_ms = (Time.get_ticks_usec()-started)/1000.0

func _topple(index: int, squad: Node3D, direction: Vector3, settings: Dictionary) -> void:
	var body: RigidBody3D = squad.bodies[index]
	body.freeze = false
	body.sleeping = false
	var horizontal := Vector3(direction.x,0,direction.z).normalized()
	body.apply_central_impulse(horizontal*float(settings[&"ref_knockback"])+Vector3.UP*float(settings[&"ref_launch"]))
	body.angular_velocity = Vector3(_rng.randf_range(-4,4),_rng.randf_range(-2,2),_rng.randf_range(-4,4))
	squad._knocked[index] = 0.0
