extends Node
## Stable irregular encirclement, personal space and cautious local steering.
## Physics/casualties continue to be owned by NPCSquad and the combat addon.
var settings: Dictionary = {}
var seed_value := 248193
var last_tick_ms := 0.0
var afraid_count := 0
var _slots: Array[Dictionary] = []
var _velocities := PackedVector3Array()
var _escape := PackedVector3Array()
var _panic := PackedFloat32Array()
var _count := -1
var _keep := -1.0
var _clock := 0.0

func invalidate() -> void:
	_count = -1

func reset_motion() -> void:
	_velocities.fill(Vector3.ZERO)
	_escape.fill(Vector3.ZERO)
	_panic.fill(0.0)
	afraid_count = 0

func get_keep_radius(squad: Node3D) -> float:
	return float((squad._dragon.collision_shape.shape as CapsuleShape3D).radius)+float(settings[&"fear_distance"])

func _ensure_layout(squad: Node3D) -> void:
	var keep := get_keep_radius(squad)
	if _count==squad.selected_count and absf(_keep-keep)<0.01:
		return
	_count = squad.selected_count
	_keep = keep
	_slots.clear()
	_velocities.resize(_count)
	_escape.resize(_count)
	_panic.resize(_count)
	reset_motion()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value+_count*13
	var spacing: float = settings[&"fear_spacing"]
	var band := maxf(float(settings[&"fear_band"]),sqrt(keep*keep+_count*spacing*spacing*1.4/PI)-keep)
	var minimum := spacing*0.78
	var grid := {}
	for i in _count:
		var point := Vector3(keep+band,0,0)
		var best := point
		var best_distance := -1.0
		for attempt in 80:
			var angle := rng.randf()*TAU
			# Angular warping makes clumps and gaps; radial waves break the outline.
			angle += 0.12*sin(angle*3+0.4)+0.065*sin(angle*5-1.1)
			var clustering: float = settings[&"fear_gaps"]
			var density := lerpf(1.0,0.15+0.85*pow(0.5+0.5*sin(angle*3+0.6),2),clustering)
			if rng.randf()>density:
				continue
			var wave := 0.5+0.3*sin(angle*3+0.9)+0.2*sin(angle*7-0.4)
			var inner := keep+0.5+float(settings[&"fear_irregularity"])*wave
			var thickness := band*(1.0+clustering*(0.48*sin(angle*2-0.4)+0.22*sin(angle*5+1.7)))
			var radius := sqrt(lerpf(inner*inner,pow(inner+thickness,2),rng.randf()))
			point = Vector3(sin(angle),0,cos(angle))*radius
			var cell := Vector2i(floori(point.x/minimum),floori(point.z/minimum))
			var nearest := INF
			for x in range(-1,2):
				for z in range(-1,2):
					for other in grid.get(cell+Vector2i(x,z),[]):
						nearest = minf(nearest,point.distance_squared_to(other))
			if nearest>best_distance:
				best = point
				best_distance = nearest
			if nearest>=minimum*minimum:
				break
		point = best
		var key := Vector2i(floori(point.x/minimum),floori(point.z/minimum))
		if not grid.has(key):
			grid[key] = []
		grid[key].append(point)
		_slots.append({"point":point,"phase":rng.randf()*TAU,"courage":rng.randf_range(0.86,1.0),"cycle":rng.randf_range(2.8,5.0)})

func get_target(squad: Node3D, index: int) -> Vector3:
	_ensure_layout(squad)
	return squad._dragon.global_position+Vector3(_slots[index].point)

func get_breath_avoidance(point: Vector3, mouth: Transform3D, phase: float) -> Vector3:
	var forward := -mouth.basis.z
	var offset := point-mouth.origin
	var along := offset.dot(forward)
	if along<=0 or along>=float(settings[&"fear_fire_range"]):
		return Vector3.ZERO
	var side := offset-forward*along
	var cone := tan(deg_to_rad(float(settings[&"fear_fire_spread"])*0.5))
	if side.length()>=1.2+along*cone:
		return Vector3.ZERO
	var lateral := Vector3(side.x,0,side.z)
	if lateral.length_squared()<0.01:
		lateral = forward.cross(Vector3.UP)*(1.0 if sin(phase)>0 else -1.0)
	if lateral.length_squared()<0.01:
		lateral = Vector3(sin(phase),0,cos(phase))
	return lateral.normalized()

func reposition_standing(squad: Node3D) -> void:
	if not squad.enabled:
		return
	_ensure_layout(squad)
	reset_motion()
	for i in squad.selected_count:
		if squad._knocked.has(i):
			continue
		var point: Vector3 = squad.get_formation_target(i)
		point.y = squad._ground_height(point)+squad.CUBE_SIZE*0.5+0.025
		squad.bodies[i].global_position = point
		var direction: Vector3 = squad._dragon.global_position-point
		squad.bodies[i].rotation = Vector3(0,atan2(-direction.x,-direction.z),0)
	squad.reset_dragon_motion()
	squad._update_visuals()

func advance(squad: Node3D, delta: float) -> void:
	var started := Time.get_ticks_usec()
	_ensure_layout(squad)
	_clock += delta
	afraid_count = 0
	squad._detect_dragon_contacts(delta)
	squad._build_neighbour_grid()
	var dragon: CharacterBody3D = squad._dragon
	var center := dragon.global_position
	var speed: float = squad.get_march_speed()
	var lava: Node3D = dragon.lava_breath
	var mouth: Transform3D = lava.get_mouth_transform()
	var breath: bool = lava.is_active() and lava._delay<=0
	var response := 1.0-exp(-float(settings[&"fear_reaction"])*delta)
	for i in squad.selected_count:
		var body: RigidBody3D = squad.bodies[i]
		if squad._knocked.has(i):
			_velocities[i] = Vector3.ZERO
			_panic[i] = 0.0
			squad._update_knocked(i,body,delta)
			continue
		var slot := _slots[i]
		var offset := body.global_position-center
		offset.y = 0.0
		var distance := offset.length()
		var radial := offset/distance if distance>0.01 else Vector3(slot.point).normalized()
		var safe := _keep+(1.0-float(slot.courage))*3.0
		var away := Vector3.ZERO
		var alarm := distance<safe
		if alarm:
			away = radial
		var from_mouth := body.global_position-mouth.origin
		if from_mouth.length()<float(settings[&"fear_head_distance"]):
			alarm = true
			var head_away := Vector3(from_mouth.x,0,from_mouth.z)
			away += head_away.normalized() if head_away.length_squared()>0.01 else radial
		if breath:
			var dodge := get_breath_avoidance(body.global_position,mouth,slot.phase)
			if dodge.length_squared()>0.01:
				alarm = true
				away += dodge*1.8+radial*0.35
		_panic[i] = maxf(0.0,_panic[i]-delta)
		var wanted := Vector3.ZERO
		if alarm:
			_panic[i] = float(settings[&"fear_memory"])
			_escape[i] = away.normalized()
			wanted = _escape[i]*speed
		elif _panic[i]>0:
			wanted = _escape[i]*speed*0.7
		else:
			var target: Vector3 = get_target(squad,i)
			var gap := target-body.global_position
			gap.y = 0
			# Staggered pauses and a dead zone prevent mechanical orbiting/shuffling.
			var waiting := fposmod(_clock+slot.phase,float(slot.cycle))<float(settings[&"fear_hesitation"])
			if gap.length()>0.9 and not waiting:
				wanted = gap.normalized()*minf(speed*float(settings[&"fear_follow"])*float(slot.courage),gap.length())
		if alarm or _panic[i]>0:
			afraid_count += 1
		wanted += squad._separation(i)*1.5
		# Never voluntarily step inward through the safe edge. A charging dragon
		# can still catch a slower soldier; actual contact produces real knockback.
		if distance<safe+0.7 and wanted.dot(radial)<0:
			wanted = wanted.slide(radial)
		_velocities[i] = _velocities[i].lerp(wanted.limit_length(speed),response).limit_length(speed)
		var next := body.global_position+_velocities[i]*delta
		next.y = squad._ground_height(next)+squad.CUBE_SIZE*0.5+0.025
		body.global_position = next
		var to_dragon := center-next
		if Vector2(to_dragon.x,to_dragon.z).length_squared()>0.01:
			var yaw := atan2(-to_dragon.x,-to_dragon.z)
			var turn := clampf(angle_difference(body.rotation.y,yaw),-deg_to_rad(settings[&"fear_turn"])*delta,deg_to_rad(settings[&"fear_turn"])*delta)
			body.rotation = Vector3(0,body.rotation.y+turn,0)
	squad._update_visuals()
	last_tick_ms = (Time.get_ticks_usec()-started)/1000.0
	squad.last_tick_ms = last_tick_ms
