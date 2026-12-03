extends Node3D
## Real-time visual approximation of viscous lava; no Houdini runtime required.
## World-space samples drive swept collisions and one fused isosurface mesh.

const CAPACITY := 1600
const FIELDS := [
	[&"lava_delay", "单次喷吐前摇（数字2）", 0.0, 3.0, 0.05, "秒", 0.85],
	[&"lava_duration", "单次持续时间（数字2）", 0.1, 4.0, 0.1, "秒", 2.8],
	[&"lava_cam_x", "过肩相机 X（左右）", -8.0, 8.0, 0.1, "米", -0.1],
	[&"lava_cam_y", "过肩相机 Y（高低）", 0.5, 12.0, 0.1, "米", 7.1],
	[&"lava_cam_z", "过肩相机 Z（前后）", -8.0, 15.0, 0.1, "米", -1.0],
	[&"lava_cam_ground_back", "地面喷火最大后拉距离", 0.0, 24.0, 0.5, "体型基准米", 12.0],
	[&"lava_cam_pitch", "过肩相机俯仰偏移", -60.0, 60.0, 1.0, "度", -19.0],
	[&"lava_cam_yaw", "过肩相机水平偏移", -90.0, 90.0, 1.0, "度", 5.0],
	[&"lava_cam_roll", "过肩相机侧倾偏移", -45.0, 45.0, 1.0, "度", 2.0],
	[&"lava_cam_fov", "过肩相机视野", 35.0, 100.0, 1.0, "度", 90.0],
	[&"lava_aim_yaw", "龙头左右瞄准范围", 10.0, 150.0, 1.0, "度", 120.0],
	[&"lava_aim_pitch", "龙头向上瞄准范围", 10.0, 85.0, 1.0, "度", 85.0],
	[&"lava_aim_down", "龙头向下瞄准范围", 10.0, 85.0, 1.0, "度", 80.0],
	[&"lava_aim_response", "龙头跟随响应（小=慢）", 1.0, 20.0, 0.5, "", 4.0],
	[&"lava_aim_turn_speed", "龙头最大转速", 15.0, 180.0, 5.0, "度/秒", 65.0],
	[&"lava_aim_neck_weight", "脖子根部摆动占比", 0.2, 0.85, 0.05, "", 0.55],
	[&"lava_rate", "喷射流量", 10.0, 400.0, 5.0, "团/秒", 110.0],
	[&"lava_speed", "喷射速度", 1.0, 100.0, 1.0, "米/秒", 32.0],
	[&"lava_radius", "岩浆粗细", 0.05, 1.5, 0.05, "米", 0.55],
	[&"lava_flare_angle", "喷流张开角（梯形全角）", 0.0, 60.0, 1.0, "度", 18.0],
	[&"lava_flare_max_radius", "喷流远端最大半径", 0.5, 8.0, 0.1, "米", 4.5],
	[&"lava_spread", "喷射扩散角", 0.0, 40.0, 0.5, "度", 1.5],
	[&"lava_pitch", "喷射仰角微调", -60.0, 60.0, 1.0, "度", 0.0],
	[&"lava_gravity", "岩浆重力", 0.0, 50.0, 0.5, "米/秒²", 12.0],
	[&"lava_viscosity", "黏稠阻力", 0.0, 10.0, 0.1, "", 1.8],
	[&"lava_splash", "撞击飞溅强度", 0.0, 1.0, 0.05, "", 0.3],
	[&"lava_pool_size", "落地铺展倍率", 1.0, 5.0, 0.1, "倍", 2.5],
	[&"lava_cooling", "落地冷却时间", 0.2, 30.0, 0.2, "秒", 6.0],
	[&"lava_lifetime", "岩浆最长保留", 0.3, 40.0, 0.5, "秒", 12.0],
	[&"lava_emission", "岩浆发光强度", 0.0, 12.0, 0.1, "", 1.25],
	[&"lava_crust", "冷却结壳比例", 0.0, 1.0, 0.05, "", 0.65],
	[&"lava_noise", "表面流动速度", 0.0, 5.0, 0.1, "", 1.0],
	[&"lava_limit", "最大岩浆团数", 100.0, 1600.0, 50.0, "", 800.0],
	[&"lava_surface_step", "流体表面精度（越小越细）", 0.15, 0.6, 0.05, "米", 0.3],
	[&"lava_mouth_x", "喷口左右偏移", -4.0, 4.0, 0.05, "米", 0.0],
	[&"lava_mouth_y", "喷口上下偏移", -4.0, 4.0, 0.05, "米", -0.2],
	[&"lava_mouth_z", "喷口向前偏移", -4.0, 6.0, 0.05, "米", 1.2],
	[&"lava_flame_enabled", "粒子火焰开关（0关1开）", 0.0, 1.0, 1.0, "", 1.0],
	[&"lava_flame_rate", "火焰粒子流量", 0.0, 1400.0, 10.0, "个/秒", 480.0],
	[&"lava_flame_size", "火焰粒子尺寸", 0.2, 4.0, 0.1, "米", 1.7],
	[&"lava_flame_lifetime", "火焰粒子寿命", 0.15, 2.0, 0.05, "秒", 1.05],
	[&"lava_flame_shell", "火焰包裹范围", 0.4, 2.0, 0.05, "倍", 1.0],
	[&"lava_flame_lift", "火焰上浮速度", 0.0, 10.0, 0.2, "米/秒", 2.8],
	[&"lava_flame_density", "火焰形状浓度", 0.0, 1.0, 0.05, "", 0.55],
	[&"lava_flame_opacity", "火焰不透明度", 0.0, 1.0, 0.05, "", 0.75],
	[&"lava_flame_emission", "火焰发光强度", 0.0, 8.0, 0.1, "", 2.2],
	[&"lava_flame_flow", "火焰纹理流动速度", 0.1, 5.0, 0.1, "", 1.4],
	[&"lava_flame_turbulence", "火焰翻卷强度", 0.0, 5.0, 0.1, "", 1.6],
	[&"lava_spark_rate", "拖尾火星流量", 0.0, 300.0, 5.0, "个/秒", 90.0],
	[&"lava_spark_emission", "火星亮度", 0.0, 5.0, 0.1, "", 2.0],
	[&"lava_flame_light", "火焰龙身照明强度", 0.0, 4.0, 0.1, "", 0.0],
]

var settings: Dictionary = {}
var hot_color := Color(1.0, 0.12, 0.008)
var cold_color := Color(0.055, 0.018, 0.012)
var _dragon: CharacterBody3D
var _skeleton: Skeleton3D
var _head := -1
var _head_alignment := Basis.IDENTITY
var _mesh: ArrayMesh
var _surface_instance: MeshInstance3D
var _surface_builder: RefCounted
var _worker := Thread.new()
var _generation := 0
var _worker_generation := 0
var _surface_vertex_count := 0
var _material: ShaderMaterial
var _blobs: Array[Dictionary] = []
var _remaining := 0.0
var _delay := 0.0
var _budget := 0.0
var _rng := RandomNumberGenerator.new()
var _exclude: Array[RID] = []
var _continuous := false
var _aimed_head := Transform3D.IDENTITY
var _has_aimed_head := false
var _aim_modifier: SkeletonModifier3D
var shape_modifier: SkeletonModifier3D
var flames: MultiMeshInstance3D
var flame_surface: Array = []

func _ready() -> void:
	_dragon = get_parent() as CharacterBody3D
	top_level = true
	global_transform = Transform3D.IDENTITY
	_rng.randomize()
	reset_settings()
	var skeletons := _dragon.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		_skeleton = skeletons[0] as Skeleton3D
		_head = _skeleton.find_bone("Head")
		if _head >= 0:
			var rest_world := _skeleton.global_transform * _skeleton.get_bone_global_rest(_head)
			_head_alignment = rest_world.basis.orthonormalized().inverse() * _dragon.global_basis.orthonormalized()
			_aim_modifier = load("res://game/actors/dragon/dragon_breath_aim.gd").new()
			_aim_modifier.dragon = _dragon
			_aim_modifier.lava = self
			_skeleton.add_child(_aim_modifier)
	if _head < 0:
		push_warning("LavaBreath: Head bone missing; using dragon-local fallback nozzle.")
	_exclude.append(_dragon.get_rid())
	_material = ShaderMaterial.new()
	_material.shader = load("res://game/combat/fire/shaders/lava.gdshader")
	_update_material()
	_surface_builder = load("res://game/combat/fire/lava_surface.gd").new()
	_mesh = ArrayMesh.new()
	_surface_instance = MeshInstance3D.new()
	_surface_instance.name = "FusedLavaSurface"
	_surface_instance.mesh = _mesh
	_surface_instance.material_override = _material
	_surface_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_surface_instance)
	flames = load("res://game/combat/fire/lava_flames.gd").new()
	flames.name = "LavaFlames"
	add_child(flames)

func _exit_tree() -> void:
	if _worker.is_started():
		_worker.wait_to_finish()


func reset_settings() -> void:
	for field in FIELDS:
		settings[field[0]] = field[6]
	settings[&"lava_aim_yaw"] = float(_dragon.get_meta(&"default_breath_aim_yaw", settings[&"lava_aim_yaw"]))
	hot_color = Color(1.0, 0.12, 0.008)
	cold_color = Color(0.055, 0.018, 0.012)
	_update_material()

func apply_setting(key: StringName, value: float) -> void:
	for field in FIELDS:
		if field[0] == key:
			settings[key] = clampf(value, field[2], field[3])
			break
	while _blobs.size() > int(settings[&"lava_limit"]):
		_blobs.pop_front()
	_update_material()

func _update_material() -> void:
	if _material == null:
		return
	_material.set_shader_parameter("hot_color", hot_color)
	_material.set_shader_parameter("cold_color", cold_color)
	_material.set_shader_parameter("glow", settings[&"lava_emission"])
	_material.set_shader_parameter("crust", settings[&"lava_crust"])
	_material.set_shader_parameter("flow_speed", settings[&"lava_noise"])

func start_burst() -> bool:
	if is_active():
		return false
	_delay = settings[&"lava_delay"]
	_remaining = settings[&"lava_duration"]
	_budget = 0.0
	return true

func start_spray() -> void:
	_continuous = true
	_remaining = 1.0
	_delay = 0.0
	_budget = 1.0
	_has_aimed_head = false

func set_aimed_head_transform(value: Transform3D) -> void:
	_aimed_head = _dragon.global_transform.affine_inverse() * value
	_has_aimed_head = true

func cancel_burst() -> void:
	_continuous = false
	_has_aimed_head = false
	_remaining = 0.0
	_delay = 0.0
	_budget = 0.0

func is_active() -> bool:
	return _remaining > 0.0

func clear_lava() -> void:
	if _dragon != null and _dragon.lava_held:
		_dragon._stop_lava_hold()
	cancel_burst()
	_blobs.clear()
	flame_surface = []
	_generation += 1
	_surface_vertex_count = 0
	if _mesh != null:
		_mesh.clear_surfaces()
	if flames != null:
		flames.clear()

func get_blob_count() -> int:
	return _blobs.size()

func get_settled_count() -> int:
	var count := 0
	for blob in _blobs:
		if blob.settled:
			count += 1
	return count

func get_mouth_transform() -> Transform3D:
	var head_world := _dragon.global_transform
	if _head >= 0:
		head_world = _dragon.global_transform * _aimed_head if _continuous and _has_aimed_head else _skeleton.global_transform * _skeleton.get_bone_global_pose(_head)
		if is_instance_valid(shape_modifier):
			head_world = shape_modifier.get_display_head(head_world)
		head_world.basis = head_world.basis.orthonormalized() * _head_alignment
	else:
		head_world.origin += Vector3.UP * 3.0 * _dragon.dragon_size_multiplier
	head_world.origin += head_world.basis * get_mouth_offset()
	head_world.basis = head_world.basis.orthonormalized() * Basis(Vector3.RIGHT, deg_to_rad(settings[&"lava_pitch"]))
	return head_world

func get_mouth_offset() -> Vector3:
	var offset := Vector3(settings[&"lava_mouth_x"], settings[&"lava_mouth_y"], -settings[&"lava_mouth_z"])
	return offset * _dragon.dragon_size_multiplier

func _physics_process(delta: float) -> void:
	var had_blobs := not _blobs.is_empty()
	var emission_delta := delta
	if _delay > 0.0:
		emission_delta = maxf(0.0, delta - _delay)
		_delay = maxf(0.0, _delay - delta)
	if _remaining > 0.0 and emission_delta > 0.0:
		var active_delta := emission_delta if _continuous else minf(emission_delta, _remaining)
		if not _continuous:
			_remaining = maxf(0.0, _remaining - emission_delta)
		_budget += active_delta * float(settings[&"lava_rate"])
		var mouth := get_mouth_transform()
		while _budget >= 1.0:
			_budget -= 1.0
			var spread := tan(deg_to_rad(settings[&"lava_spread"]))
			var direction := (mouth.basis * Vector3(_rng.randf_range(-spread, spread), _rng.randf_range(-spread, spread), -1.0)).normalized()
			spawn_blob(mouth.origin + mouth.basis.x * _rng.randf_range(-0.15, 0.15), direction * float(settings[&"lava_speed"]) + _dragon.velocity)
	var space := get_world_3d().direct_space_state
	for index in range(_blobs.size() - 1, -1, -1):
		var blob := _blobs[index]
		blob.age += delta
		if blob.age >= float(settings[&"lava_lifetime"]):
			_blobs.remove_at(index)
			continue
		if blob.settled:
			blob.cool += delta
			continue
		var velocity: Vector3 = blob.velocity
		velocity.y -= float(settings[&"lava_gravity"]) * delta
		velocity *= exp(-float(settings[&"lava_viscosity"]) * 0.08 * delta)
		var from: Vector3 = blob.position
		var to := from + velocity * delta
		var query := PhysicsRayQueryParameters3D.create(from, to, 1, _exclude)
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var normal: Vector3 = hit.normal
			blob.position = hit.position + normal * blob.radius * 0.18
			blob.normal = normal
			blob.settled = true
			blob.velocity = Vector3.ZERO
			# Secondary droplets bounce once, then settle. Never recursively split.
			if not blob.splash and float(settings[&"lava_splash"]) > 0.0:
				for drop in 2:
					var tangent := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)).slide(normal)
					var kick := (normal + tangent) * minf(velocity.length(), 20.0) * float(settings[&"lava_splash"])
					spawn_blob(hit.position + normal * 0.15, kick, true)
		else:
			blob.travel += from.distance_to(to)
			blob.position = to
			blob.velocity = velocity
	if _blobs.is_empty():
		flame_surface = []
		if had_blobs:
			# An in-flight mesher result belongs to the now-expired burst too.
			_generation += 1
	flames.advance(delta, self)
	_render_blobs()

func spawn_blob(at: Vector3, velocity: Vector3, splash := false) -> void:
	# Held spray keeps flowing at capacity by retiring the oldest deposits.
	if _blobs.size() >= int(settings[&"lava_limit"]):
		if _continuous and not splash:
			_blobs.pop_front()
		else:
			return
	_blobs.append({"position": at, "velocity": velocity, "age": 0.0, "cool": 0.0, "travel": 0.0,
		"radius": float(settings[&"lava_radius"]) * _rng.randf_range(0.8, 1.2) * (0.4 if splash else 1.0),
		"settled": false, "splash": splash, "normal": Vector3.UP, "seed": _rng.randf()})

func _render_blobs() -> void:
	if _blobs.is_empty():
		flame_surface = []
		_surface_vertex_count = 0
		_mesh.clear_surfaces()
	if _worker.is_started():
		if _worker.is_alive():
			return
		var arrays: Array = _worker.wait_to_finish()
		if _worker_generation == _generation:
			flame_surface = arrays
			_mesh.clear_surfaces()
			_surface_vertex_count = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			if _surface_vertex_count > 0:
				_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if _blobs.is_empty():
		_mesh.clear_surfaces()
		return
	var samples := build_surface_samples()
	_worker_generation = _generation
	_worker.start(_surface_builder.build.bind(samples, float(settings[&"lava_surface_step"])))

func build_surface_samples() -> Array[Dictionary]:
	var samples: Array[Dictionary] = []
	for blob in _blobs:
		var cooling := clampf(float(blob.cool) / float(settings[&"lava_cooling"]), 0.0, 1.0)
		samples.append({"position": blob.position, "radius": get_blob_visual_radius(blob),
			"heat": 1.0 - cooling, "flatten": bool(blob.settled)})
	return samples

func get_blob_visual_radius(blob: Dictionary) -> float:
	var radius: float = blob.radius
	if blob.settled:
		var expansion := 1.0 - exp(-float(blob.cool) * 2.0 / (1.0 + float(settings[&"lava_viscosity"])))
		radius *= lerpf(1.0, float(settings[&"lava_pool_size"]), expansion)
	elif not blob.splash:
		var slope := tan(deg_to_rad(float(settings[&"lava_flare_angle"]) * 0.5))
		radius = minf(maxf(radius, float(settings[&"lava_flare_max_radius"])), radius + float(blob.travel) * slope)
	return radius * clampf((float(settings[&"lava_lifetime"]) - float(blob.age)) / 0.75, 0.0, 1.0)
