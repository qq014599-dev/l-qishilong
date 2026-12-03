extends "res://game/combat/fire/reference_fire_fast_jet.gd"
## Bounded, world-space gas parcels for the Compatibility renderer.

func _ready() -> void:
	super._ready()
	var shell := SphereMesh.new()
	shell.radius = 1.0
	shell.height = 2.0
	shell.radial_segments = 12
	shell.rings = 6
	multimesh.mesh = shell
	_material.shader = preload("res://game/combat/fire/shaders/force_field_fire.gdshader")
	var noise := FastNoiseLite.new()
	noise.seed = 84281
	noise.frequency = 0.062
	var volume := NoiseTexture3D.new()
	volume.width = 48
	volume.height = 48
	volume.depth = 48
	volume.seamless = true
	volume.noise = noise
	_material.set_shader_parameter("turbulence_noise", volume)

func _on_surface_impact(packet: Dictionary, normal: Vector3, incoming: Vector3, settings: Dictionary) -> void:
	var side := Vector3(packet.swirl).slide(normal).normalized()
	if side.is_zero_approx():
		side = normal.cross(Vector3.RIGHT if absf(normal.x) < 0.9 else Vector3.UP).normalized()
	var tangent := (incoming.normalized().slide(normal) * 0.65 + side).normalized()
	packet.velocity = tangent * float(settings[&"volume_wrap"]) + normal * 0.8
	packet.axis = (tangent + normal * 0.35).normalized()
	packet.size = maxf(float(packet.size), 0.62)

func _move_surface_fire(packet: Dictionary, step: float, space: PhysicsDirectSpaceState3D, exclude: Array[RID]) -> void:
	if packet.kind != 1:
		super._move_surface_fire(packet, step, space, exclude)
		return
	var phase: float = packet.age / packet.life
	var velocity: Vector3 = packet.velocity
	velocity = velocity.lerp(Vector3.UP * 2.6, 1.0 - exp(-step * (1.4 + phase)))
	var origin: Vector3 = packet.position
	var destination := origin + velocity * step
	if phase < 0.65 and step > 0.0:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, destination, 1, exclude))
		if not hit.is_empty():
			var normal: Vector3 = hit.normal
			destination = hit.position + normal * 0.1
			velocity = velocity.slide(normal) + normal * 0.3
	packet.velocity = velocity
	packet.position = destination
	packet.axis = (velocity + Vector3.UP * 0.7).normalized()

func draw(settings: Dictionary) -> void:
	_material.set_shader_parameter("brightness", settings[&"ref_brightness"])
	_material.set_shader_parameter("turbulence", settings[&"ref_turbulence"])
	_material.set_shader_parameter("smoke_density", settings[&"volume_smoke"])
	var hot: Array[Dictionary] = []
	var impact: Array[Dictionary] = []
	for packet in particles:
		if packet.kind == 0:
			hot.append(packet)
		else:
			impact.append(packet)
	var budget := int(settings[&"volume_budget"])
	var hot_count := mini(hot.size(), maxi(budget - impact.size(), int(budget * 0.62)))
	var selected: Array[Dictionary] = []
	_sample(hot, hot_count, selected)
	_sample(impact, mini(impact.size(), budget - hot_count), selected)
	multimesh.visible_instance_count = selected.size()
	if selected.is_empty():
		return
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera != null else Vector3.ZERO
	selected.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return eye.distance_squared_to(a.position) > eye.distance_squared_to(b.position))
	var bounds := AABB(selected[0].position, Vector3.ZERO)
	var spacing := float(settings[&"ref_range"]) / maxf(hot_count, 1.0)
	for i in selected.size():
		var packet := selected[i]
		var phase: float = packet.age / packet.life
		var radius: float = packet.size
		var height := maxf(radius * 1.85, minf(spacing * 1.15, radius * 3.4))
		var heat := 1.55 * (1.0 - smoothstep(0.72, 1.0, phase) * 0.75)
		var soot := 0.0
		if packet.kind != 0:
			radius *= lerpf(1.35, 3.2, phase)
			height = radius * lerpf(1.4, 0.95, phase)
			heat = 1.85 * exp(-phase * 5.7)
			soot = smoothstep(0.05, 0.32, phase) * (1.0 - smoothstep(0.73, 1.0, phase))
		var axis: Vector3 = packet.axis
		if axis.is_zero_approx():
			axis = Vector3.UP
		var right := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
		var basis := Basis(right * radius, axis * height, right.cross(axis) * radius)
		multimesh.set_instance_transform(i, Transform3D(basis, packet.position))
		multimesh.set_instance_custom_data(i, Color(packet.seed, heat, soot, 0.0))
		bounds = bounds.merge(AABB(packet.position - Vector3.ONE * height, Vector3.ONE * height * 2.0))
	multimesh.custom_aabb = bounds

func get_cooling_count() -> int:
	var count := 0
	for packet in particles:
		if packet.kind == 1 and float(packet.age) / float(packet.life) >= 0.15:
			count += 1
	return count

func _sample(source: Array[Dictionary], count: int, target: Array[Dictionary]) -> void:
	for i in count:
		var index := roundi(float(i) * (source.size() - 1) / maxf(count - 1, 1))
		target.append(source[index])
