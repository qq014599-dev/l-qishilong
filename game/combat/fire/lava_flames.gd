extends MultiMeshInstance3D
## Bounded world-space flame particles, seeded on the simulated lava surface.
## Noise masking and flame colours adapted from Binbun3D Flame FX (CC0).

const CAPACITY := 1024
var _particles: Array[Dictionary] = []
var _budget := 0.0
var _rng := RandomNumberGenerator.new()
var _material: ShaderMaterial
var embers: MultiMeshInstance3D
var fire_light: OmniLight3D
var _clock := 0.0
var update_ms := 0.0

func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_rng.randomize()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material = ShaderMaterial.new()
	_material.shader = load("res://game/combat/fire/shaders/lava_flame.gdshader")
	var noise := FastNoiseLite.new()
	noise.seed = 19731
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.015
	noise.fractal_octaves = 3
	noise.domain_warp_enabled = true
	noise.domain_warp_amplitude = 60.0
	noise.domain_warp_frequency = 0.01
	var texture := NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.noise = noise
	_material.set_shader_parameter("noise_texture", texture)
	material_override = _material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = QuadMesh.new()
	multimesh.instance_count = CAPACITY
	multimesh.visible_instance_count = 0
	embers = load("res://game/combat/fire/fire_embers.gd").new()
	embers.name = "TrailingEmbers"
	add_child(embers)
	fire_light = OmniLight3D.new()
	fire_light.light_color = Color(1.0,0.33,0.06)
	fire_light.omni_range = 12.0
	fire_light.shadow_enabled = false
	# Light the dragon's visual layer without relighting the dense Terrain3D
	# grass draw, which is costly in the Compatibility renderer.
	fire_light.light_cull_mask = 2
	fire_light.light_energy = 0
	fire_light.hide()
	add_child(fire_light)

func get_particle_count() -> int:
	return _particles.size()

func get_spark_count() -> int:
	return embers.particles.size()

func clear() -> void:
	_particles.clear()
	_budget = 0.0
	if multimesh != null:
		multimesh.visible_instance_count = 0
	if embers != null:
		embers.clear()
	if fire_light != null:
		fire_light.light_energy = 0
		fire_light.hide()

func advance(delta: float, lava: Node3D) -> void:
	var started := Time.get_ticks_usec()
	var settings: Dictionary = lava.settings
	_clock += delta
	if settings[&"lava_flame_enabled"] < 0.5:
		clear()
		return
	_material.set_shader_parameter("emission", settings[&"lava_flame_emission"])
	_material.set_shader_parameter("flame_density", settings[&"lava_flame_density"])
	_material.set_shader_parameter("flow_speed", settings[&"lava_flame_flow"])
	_material.set_shader_parameter("turbulence", settings[&"lava_flame_turbulence"])
	for i in range(_particles.size() - 1, -1, -1):
		var particle := _particles[i]
		particle.age += delta
		if particle.age >= particle.life:
			_particles.remove_at(i)
			continue
		if particle.attached:
			var expansion := clampf(lava.get_blob_visual_radius(particle.anchor) / float(particle.start_radius), 0.5, 2.0)
			particle.position = particle.anchor.position + particle.offset * expansion + Vector3.UP * float(particle.age) * float(settings[&"lava_flame_lift"]) * 0.3
			particle.heat = minf(particle.heat, _heat(particle.anchor, settings))
			particle.position += particle.swirl * (sin(float(particle.age)*8.0 + float(particle.seed)*TAU)-sin(float(particle.seed)*TAU)) * float(particle.age) * float(settings[&"lava_flame_turbulence"]) * 0.35
		else:
			particle.velocity += particle.swirl * sin(float(particle.age)*9.0+float(particle.seed)*TAU) * delta * float(settings[&"lava_flame_turbulence"]) * 2.0
			particle.velocity.y += float(settings[&"lava_flame_lift"]) * delta * 0.4
			particle.position += particle.velocity * delta
			particle.velocity *= exp(-0.7 * delta)
	var sources: Array[Dictionary] = []
	var cells := {}
	for blob in lava._blobs:
		if not blob.splash and _heat(blob, settings) > 0.12:
			# Dense deposits contain many coincident simulation samples. One hot
			# anchor per 2 m cell avoids scanning all of them for every tongue.
			var p: Vector3i = Vector3i((Vector3(blob.position)/2.0).floor())
			cells[Vector4i(p.x,p.y,p.z,1 if blob.settled else 0)] = blob
	sources.assign(cells.values())
	if sources.is_empty():
		_budget = 0.0
		fire_light.light_energy = 0
	else:
		var youngest: Dictionary = sources.back()
		fire_light.position = youngest.position + Vector3.UP * 0.75
		fire_light.light_energy = float(settings[&"lava_flame_light"]) * _heat(youngest,settings) * (0.9+0.1*sin(_clock*31.0))
		_budget += delta * float(settings[&"lava_flame_rate"])
		while _budget >= 1.0:
			_budget -= 1.0
			if _particles.size() >= CAPACITY:
				_particles.pop_front()
			_spawn(sources, lava)
	var ember_sources: Array[Dictionary] = []
	if settings[&"lava_flame_rate"] > 0:
		ember_sources = _particles
	embers.advance(delta, ember_sources, settings)
	_draw_particles(settings)
	if _particles.is_empty():
		fire_light.light_energy = 0
	fire_light.visible = fire_light.light_energy > 0
	update_ms = (Time.get_ticks_usec()-started)/1000.0

func _heat(blob: Dictionary, settings: Dictionary) -> float:
	var heat := 1.0 - clampf(float(blob.cool) / float(settings[&"lava_cooling"]), 0.0, 1.0)
	return heat * clampf((float(settings[&"lava_lifetime"]) - float(blob.age)) / 0.75, 0.0, 1.0)

func _surface_position(blob: Dictionary, radial: Vector3, shell: float, lava: Node3D) -> Vector3:
	var radius: float = lava.get_blob_visual_radius(blob)
	if blob.settled:
		return blob.position + radial.slide(blob.normal) * radius * shell * 0.75 + blob.normal * float(blob.radius) * 0.25
	return blob.position + radial * radius * shell

func _spawn(sources: Array[Dictionary], lava: Node3D) -> void:
	var settings: Dictionary = lava.settings
	var blob: Dictionary = sources[_rng.randi_range(0, sources.size() - 1)]
	# Bias new tongues toward airborne lava so deposits do not consume most
	# of the particle budget while the dragon is actively breathing.
	if lava.is_active() and _rng.randf() < 0.75:
		for attempt in 8:
			var candidate: Dictionary = sources[_rng.randi_range(0,sources.size()-1)]
			if not candidate.settled:
				blob = candidate
				break
	var point := Vector3.ZERO
	var normal := Vector3.UP
	var has_surface: bool = not lava.flame_surface.is_empty() and not lava.flame_surface[Mesh.ARRAY_VERTEX].is_empty()
	if has_surface:
		# Seed on the last rendered isosurface, whose fused shape can be much
		# thicker than one simulation sample. Never bury fire in the lava core.
		var vertices: PackedVector3Array = lava.flame_surface[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = lava.flame_surface[Mesh.ARRAY_NORMAL]
		var index := _rng.randi_range(0, vertices.size() - 1)
		if not blob.settled:
			var best: float = vertices[index].distance_squared_to(blob.position)
			for attempt in 12:
				var candidate_index := _rng.randi_range(0,vertices.size()-1)
				var distance: float = vertices[candidate_index].distance_squared_to(blob.position)
				if distance < best:
					best = distance
					index = candidate_index
		point = vertices[index]
		normal = normals[index]
		var closest := INF
		for source in sources:
			var distance: float = point.distance_squared_to(source.position)
			if distance < closest:
				closest = distance
				blob = source
		# Reject a cold part of an old mesh rather than making it burn again.
		var heat: PackedVector2Array = lava.flame_surface[Mesh.ARRAY_TEX_UV2]
		if heat[index].x < 0.15 or (blob.settled and normal.dot(blob.normal) < -0.1):
			return
	var axis: Vector3 = blob.normal if blob.settled else blob.velocity.normalized()
	if axis.length_squared() < 0.01:
		axis = Vector3.UP
	var tangent := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	var angle := _rng.randf() * TAU
	var radial := tangent * cos(angle) + axis.cross(tangent) * sin(angle)
	var attached := _rng.randf() < 0.65
	var shell := _rng.randf_range(0.65, 1.05) if attached else _rng.randf_range(1.05, 1.45)
	shell *= float(settings[&"lava_flame_shell"])
	if has_surface:
		point += normal * (0.1 if attached else _rng.randf_range(0.2, 0.7)) * float(settings[&"lava_flame_shell"])
	else:
		point = _surface_position(blob, radial, shell, lava)
	var velocity: Vector3 = blob.velocity * 0.65 + radial * _rng.randf_range(0.2, 1.2) + Vector3.UP * float(settings[&"lava_flame_lift"])
	var flame_axis: Vector3 = (blob.velocity * 0.18 + Vector3.UP * maxf(0.5, settings[&"lava_flame_lift"])).normalized()
	_particles.append({"anchor": blob, "attached": attached, "offset": point - Vector3(blob.position), "start_radius": maxf(0.01, lava.get_blob_visual_radius(blob)),
		"swirl": radial,
		"position": point, "velocity": velocity,
		"axis": flame_axis, "age": 0.0, "life": float(settings[&"lava_flame_lifetime"]) * _rng.randf_range(0.7, 1.2),
		"size": _rng.randf_range(0.75, 1.3), "seed": _rng.randf(), "heat": _heat(blob, settings)})

func _draw_particles(settings: Dictionary) -> void:
	multimesh.visible_instance_count = _particles.size()
	if _particles.is_empty():
		return
	var bounds := AABB(_particles[0].position, Vector3.ZERO)
	for i in _particles.size():
		var particle := _particles[i]
		var phase: float = particle.age / particle.life
		var size: float = particle.size * float(settings[&"lava_flame_size"]) * (0.8 + phase * 0.6)
		# Shader billboards around this physical flame axis, preserving size.
		var axis: Vector3 = particle.axis
		var x := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
		var basis := Basis(x * size, axis * size * 2.4, x.cross(axis) * size)
		var center: Vector3 = particle.position + axis * size * 0.65
		multimesh.set_instance_transform(i, Transform3D(basis, center))
		multimesh.set_instance_custom_data(i, Color(phase, particle.seed, particle.heat, float(settings[&"lava_flame_opacity"])))
		bounds = bounds.expand(center)
	multimesh.custom_aabb = bounds.grow(float(settings[&"lava_flame_size"]) * 4.0)
