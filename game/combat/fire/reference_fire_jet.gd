extends MultiMeshInstance3D
## Optional reference plume. All positions, velocities and collisions are world-space.
## This does not write to the original lava emitter, its parameters or materials.
const CAPACITY := 1344
const JET_LIMIT := 960
const BURN_LIMIT := 384
var particles: Array[Dictionary] = []
var smoke: MultiMeshInstance3D
var embers: MultiMeshInstance3D
var fire_light: OmniLight3D
var update_ms := 0.0
var _segments: Array[Dictionary] = []
var _budget := 0.0
var _burn_budget := 0.0
var _rng := RandomNumberGenerator.new()
var _material: ShaderMaterial
var _clock := 0.0
var _impact_cells: Dictionary = {}

func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_rng.randomize()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material = ShaderMaterial.new()
	_material.shader = load("res://game/combat/fire/shaders/reference_fire.gdshader")
	var noise := FastNoiseLite.new()
	noise.seed = 8327
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012
	noise.fractal_octaves = 2
	var texture := NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.noise = noise
	_material.set_shader_parameter("noise_texture",texture)
	material_override = _material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = QuadMesh.new()
	multimesh.instance_count = CAPACITY
	multimesh.visible_instance_count = 0
	smoke = load("res://game/combat/fire/reference_fire_smoke.gd").new()
	smoke.name = "ReferenceSmoke"
	add_child(smoke)
	smoke.set_noise(texture)
	embers = load("res://game/combat/fire/fire_embers.gd").new()
	embers.name = "ReferenceEmbers"
	add_child(embers)
	fire_light = OmniLight3D.new()
	fire_light.name = "OptionalReferenceLight"
	fire_light.light_color = Color(1,0.45,0.12)
	fire_light.light_cull_mask = 2
	fire_light.omni_range = 14.0
	fire_light.shadow_enabled = false
	fire_light.light_energy = 0.0
	fire_light.hide()
	add_child(fire_light)

func get_jet_count() -> int:
	var count := 0
	for p in particles:
		if p.kind == 0:
			count += 1
	return count

func get_impact_count() -> int:
	var count := 0
	for p in particles:
		if p.kind == 1:
			count += 1
	return count

func get_damage_segments() -> Array[Dictionary]:
	return _segments

func clear() -> void:
	particles.clear()
	_segments.clear()
	_budget = 0.0
	_burn_budget = 0.0
	_impact_cells.clear()
	multimesh.visible_instance_count = 0
	smoke.clear()
	embers.clear()
	fire_light.light_energy = 0.0
	fire_light.hide()

func advance(delta: float, emitting: bool, mouth: Transform3D, inherited_velocity: Vector3, settings: Dictionary, exclude: Array[RID], emit_duration: float = -1.0, emit_delay: float = 0.0) -> void:
	var started := Time.get_ticks_usec()
	_clock += delta
	_segments.clear()
	var space := get_world_3d().direct_space_state
	var cells := {}
	var slope := tan(deg_to_rad(float(settings[&"ref_angle"])*0.5))
	if emitting and float(settings[&"ref_rate"]) > 0:
		var rate: float = settings[&"ref_rate"]
		var previous_budget := _budget
		_budget += (delta if emit_duration < 0.0 else emit_duration) * rate
		var count := floori(_budget)
		_budget -= count
		for n in count:
			_spawn(mouth,inherited_velocity,settings,slope)
			particles.back()["first_step"] = clampf(delta - emit_delay - (1.0 - previous_budget + n) / rate, 0.0, delta)
	else:
		_budget = 0.0
	for i in range(particles.size()-1,-1,-1):
		var p := particles[i]
		var step: float = p.get("first_step",delta)
		p.erase("first_step")
		p.age += step
		if p.age >= p.life:
			particles.remove_at(i)
			continue
		var from: Vector3 = p.position
		if p.kind == 0:
			p.velocity += Vector3(p.swirl) * sin(float(p.age)*15.0+float(p.seed)*TAU) * float(settings[&"ref_turbulence"])*step*3.0
			p.velocity.y += float(settings[&"ref_lift"])*step
			var to: Vector3 = from + Vector3(p.velocity)*step
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from,to,1,exclude))
			if not hit.is_empty():
				to = hit.position + Vector3(hit.normal)*0.08
			p.travel += from.distance_to(to)
			p.position = to
			p.size = minf(float(settings[&"ref_far_radius"]),float(settings[&"ref_radius"])+float(p.travel)*slope*0.45)
			# Only a representative packet in each cell is needed for a solid hit
			# volume. Exact swept segments still prevent fast packets tunnelling.
			var cell := Vector3i((to/1.5).floor())
			if not cells.has(cell):
				cells[cell] = true
				_segments.append({"from":from,"to":to,"radius":maxf(0.22,float(p.size)*0.65),"direction":Vector3(p.velocity).normalized()})
			if not hit.is_empty():
				var impact_cell := Vector3i(to.floor())
				if _clock-float(_impact_cells.get(impact_cell,-100.0))<float(settings[&"ref_impact_interval"]):
					particles.remove_at(i)
					continue
				if _impact_cells.size()>1024:
					_impact_cells.clear()
				_impact_cells[impact_cell] = _clock
				p.kind = 1
				p.age = 0.0
				p.life = float(settings[&"ref_impact_life"])*_rng.randf_range(0.7,1.15)
				p.axis = (Vector3(hit.normal)+Vector3.UP*0.4).normalized()
				p.velocity = Vector3.ZERO
				p.size *= 0.7
				_on_surface_impact(p, hit.normal, (to - from) / maxf(step, 0.0001), settings)
			else:
				p.axis = Vector3(p.velocity).normalized()
		else:
			_move_surface_fire(p, delta, space, exclude)
	var smoke_sources: Array[Dictionary] = []
	for p in particles:
		if p.kind != 0 or float(p.age)/float(p.life) > 0.5:
			smoke_sources.append(p)
	smoke.advance(delta,smoke_sources,settings)
	var spark_settings := {&"lava_spark_rate":settings[&"ref_spark_rate"], &"lava_spark_emission":settings[&"ref_brightness"]}
	embers.advance(delta,particles,spark_settings)
	fire_light.position = mouth.origin + (-mouth.basis.z)*1.8
	fire_light.light_energy = float(settings[&"ref_light"])*(0.9+sin(_clock*29.0)*0.1) if emitting else 0.0
	fire_light.visible = fire_light.light_energy > 0
	draw(settings)
	update_ms = (Time.get_ticks_usec()-started)/1000.0

func _on_surface_impact(_packet: Dictionary, _normal: Vector3, _incoming: Vector3, _settings: Dictionary) -> void:
	pass

func _move_surface_fire(packet: Dictionary, delta: float, _space: PhysicsDirectSpaceState3D, _exclude_bodies: Array[RID]) -> void:
	packet.velocity = Vector3(packet.velocity).lerp(Vector3.UP * 1.2, 1.0 - exp(-2.0 * delta))
	packet.position += Vector3(packet.velocity) * delta * 0.3

func _make_room(kind: int) -> void:
	var count := 0
	var first := -1
	for i in particles.size():
		if (particles[i].kind == 2) == (kind == 2):
			count += 1
			if first < 0:
				first = i
	if count >= (BURN_LIMIT if kind == 2 else JET_LIMIT):
		particles.remove_at(first)

func _spawn(mouth: Transform3D, inherited_velocity: Vector3, settings: Dictionary, slope: float) -> void:
	_make_room(0)
	var angle := _rng.randf()*TAU
	var radial := mouth.basis.x*cos(angle)+mouth.basis.y*sin(angle)
	var spread := sqrt(_rng.randf())*slope
	var axis := (-mouth.basis.z+radial*spread).normalized()
	var speed := float(settings[&"ref_speed"])*_rng.randf_range(0.92,1.08)
	var position := mouth.origin+radial*_rng.randf()*float(settings[&"ref_radius"])*0.35
	particles.append({"position":position,"velocity":axis*speed+inherited_velocity,"axis":axis,"swirl":radial,
		"age":0.0,"life":float(settings[&"ref_range"])/speed,"travel":0.0,"size":float(settings[&"ref_radius"]),
		"seed":_rng.randf(),"heat":1.0,"kind":0})

func emit_burning(delta: float, sources: Array[Vector3], settings: Dictionary) -> bool:
	if sources.is_empty():
		_burn_budget = 0.0
		return false
	_burn_budget += delta*minf(320.0,sources.size()*14.0)
	var spawned := _burn_budget >= 1.0
	while _burn_budget >= 1.0:
		_burn_budget -= 1.0
		_make_room(2)
		var point: Vector3 = sources[_rng.randi_range(0,sources.size()-1)]
		particles.append({"position":point+Vector3(_rng.randf_range(-0.25,0.25),_rng.randf_range(-0.4,0.6),_rng.randf_range(-0.25,0.25)),
			"velocity":Vector3.UP*0.8,"axis":Vector3.UP,"swirl":Vector3.ZERO,"age":0.0,"life":0.65,
			"travel":0.0,"size":0.45,"seed":_rng.randf(),"heat":1.0,"kind":2})
	return spawned

func draw(settings: Dictionary) -> void:
	_material.set_shader_parameter("brightness",settings[&"ref_brightness"])
	_material.set_shader_parameter("opacity",settings[&"ref_opacity"])
	_material.set_shader_parameter("turbulence",settings[&"ref_turbulence"])
	multimesh.visible_instance_count = particles.size()
	if particles.is_empty():
		return
	var bounds := AABB(particles[0].position,Vector3.ZERO)
	for i in particles.size():
		var p := particles[i]
		var phase: float = p.age/p.life
		var axis: Vector3 = p.axis
		var x := axis.cross(Vector3.FORWARD if absf(axis.z)<0.9 else Vector3.RIGHT).normalized()
		var size: float = p.size*(0.85+phase*0.45)
		var basis := Basis(x*size*2.0,axis*size*3.0,x.cross(axis)*size)
		multimesh.set_instance_transform(i,Transform3D(basis,p.position))
		multimesh.set_instance_custom_data(i,Color(phase,p.seed,p.heat,0))
		bounds = bounds.expand(p.position)
	multimesh.custom_aabb = bounds.grow(float(settings[&"ref_far_radius"])*4.0)
