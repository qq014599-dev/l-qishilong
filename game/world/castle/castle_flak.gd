extends Node3D
## The foundation is a real castle chunk. The gun loses power when it breaks.
enum State { IDLE, TRACKING, LOCKED, RELOADING, DESTROYED }
const RANGE := 132.0
const ARC_COS := 0.5 # 120-degree frontal sector.
const ACQUIRE_TIME := 0.55
const WINDUP := 1.15
const RELOAD := 4.5
const BOLT_SPEED := 115.0
const PLINTH_SIZE := Vector3(3.5, 1.05, 2.65)
const MOUNT_SIZE := Vector3(3.5, 2.6, 3.4)
const PLINTH_OFFSET := (PLINTH_SIZE.y - MOUNT_SIZE.y) * 0.5

var foundation: Dictionary
var state := State.IDLE
var shots_fired := 0
var locked_point := Vector3.ZERO
var _dragon: CharacterBody3D
var _flow: Node
var _castle: Node3D
var _pivot: Node3D
var _gun: Node3D
var _muzzle: Marker3D
var _beam: MeshInstance3D
var _ring: MeshInstance3D
var _bolt: MeshInstance3D
var _flash: MeshInstance3D
var _warning: Label
var _glow: StandardMaterial3D
var _charge_glow: StandardMaterial3D
var _sight_query := PhysicsRayQueryParameters3D.new()
var _bolt_query := PhysicsRayQueryParameters3D.new()
var _tracking := 0.0
var _time_left := 0.0
var _bolt_direction := Vector3.FORWARD
var _bolt_left := 0.0
var _flash_left := 0.0

func make_foundation() -> Dictionary:
	# One collision volume covers the housing and breech, so firing at the gun
	# or breaking its masonry support can both disable the emplacement.
	var arrays := _box(PLINTH_SIZE).surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in vertices.size():
		vertices[i].y += PLINTH_OFFSET
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _metal(Color(0.17, 0.14, 0.11), 0.43))
	return {"mesh": mesh, "center": [0.0, MOUNT_SIZE.y * 0.5, 0.0], "size": [MOUNT_SIZE.x, MOUNT_SIZE.y, MOUNT_SIZE.z]}

func _ready() -> void:
	process_physics_priority = 250
	_castle = get_parent()
	var world := _castle.get_parent()
	_dragon = world.get_node("Dragon")
	_flow = world.get_node("CharacterDragonFlow")
	var player: CharacterBody3D = world.get_node("Player")
	var body: RigidBody3D = foundation.body
	_sight_query.collision_mask = 1
	_sight_query.exclude = [body.get_rid(), _dragon.get_rid(), player.get_rid()]
	_bolt_query.collision_mask = 1
	_bolt_query.exclude = [body.get_rid(), player.get_rid()]
	_bolt_query.hit_from_inside = true
	_build_weapon(body)
	_build_cues()
	reset_encounter()

func reset_encounter() -> void:
	if _gun == null:
		return
	state = State.IDLE
	_tracking = 0.0
	_time_left = 0.0
	shots_fired = 0
	_bolt_left = 0.0
	_flash_left = 0.0
	var size: float = _castle.settings[&"castle_size"]
	_pivot.scale = Vector3.ONE * size
	_pivot.position.y = PLINTH_OFFSET * size
	_gun.rotation = Vector3.ZERO
	_gun.show()
	_beam.hide()
	_ring.hide()
	_bolt.hide()
	_flash.hide()
	_warning.hide()
	_charge_glow.albedo_color = Color(0.27, 0.13, 0.025)
	_charge_glow.emission_energy_multiplier = 0.0

func _physics_process(delta: float) -> void:
	if not _castle.enabled:
		return
	if _dragon.tuning_paused:
		# Typing in Debug temporarily removes flight control. Pause this duel
		# alongside the dragon, including an already locked or airborne shot.
		_beam.hide()
		_ring.hide()
		_bolt.hide()
		_warning.hide()
		return
	_advance_bolt(delta)
	if _flash_left > 0.0:
		_flash_left = maxf(0.0, _flash_left - delta)
		_flash.scale = Vector3.ONE * lerpf(3.7, 0.9, _flash_left / 0.22)
		_flash.visible = _flash_left > 0.0
	if foundation.broken:
		if state != State.DESTROYED:
			state = State.DESTROYED
			_time_left = 2.0
			_gun.hide()
		_time_left = maxf(0.0, _time_left - delta)
	else:
		_tick_aim(delta)
	_update_cues()

func _target_airborne() -> bool:
	return _flow.mounted and _dragon.control_enabled and _dragon.flight_mode

func _can_track(target: Vector3) -> bool:
	if not _target_airborne():
		return false
	var offset := target - _pivot.global_position
	if offset.length_squared() > RANGE * RANGE or offset.length_squared() < 16.0:
		return false
	var horizontal := Vector3(offset.x, 0.0, offset.z).normalized()
	if horizontal.dot(_castle.global_basis.z.normalized()) < ARC_COS:
		return false
	_sight_query.from = _pivot.global_position
	_sight_query.to = target
	return get_world_3d().direct_space_state.intersect_ray(_sight_query).is_empty()

func _tick_aim(delta: float) -> void:
	match state:
		State.RELOADING:
			_time_left -= delta
			if _time_left <= 0.0:
				state = State.IDLE
		State.LOCKED:
			_time_left -= delta
			if _time_left <= 0.0:
				_fire()
		_:
			var target: Vector3 = _dragon.collision_shape.global_position
			if not _can_track(target):
				state = State.IDLE
				_tracking = 0.0
				return
			state = State.TRACKING
			locked_point = target
			_point_gun(target)
			var slow: bool = Vector2(_dragon.velocity.x, _dragon.velocity.z).length_squared() < 144.0
			var exposure := 1.65 if slow and _dragon.lava_breath.is_active() else 1.0
			_tracking += delta * exposure
			if _tracking >= ACQUIRE_TIME:
				state = State.LOCKED
				_time_left = WINDUP
				_tracking = 0.0

func _point_gun(target: Vector3) -> void:
	var direction := _gun.global_position.direction_to(target)
	var up := Vector3.UP if absf(direction.y) < 0.98 else Vector3.RIGHT
	_gun.look_at(target, up, true)

func _fire() -> void:
	state = State.RELOADING
	_time_left = RELOAD
	shots_fired += 1
	_bolt.global_position = _muzzle.global_position
	_bolt_direction = _bolt.global_position.direction_to(locked_point)
	_bolt.global_basis = Basis(Quaternion(Vector3.UP, _bolt_direction))
	_bolt_left = _bolt.global_position.distance_to(locked_point) + 2.0
	_bolt.show()
	_pulse(_muzzle.global_position)

func _advance_bolt(delta: float) -> void:
	if _bolt_left <= 0.0:
		return
	var step := minf(BOLT_SPEED * delta, _bolt_left)
	_bolt_query.from = _bolt.global_position
	_bolt_query.to = _bolt.global_position + _bolt_direction * step
	var hit := get_world_3d().direct_space_state.intersect_ray(_bolt_query)
	if not hit.is_empty():
		if hit.collider == _dragon:
			_dragon.apply_flak_hit()
		_bolt_left = 0.0
		_pulse(hit.position)
	else:
		_bolt.global_position = _bolt_query.to
		_bolt_left -= step
		if _bolt_left <= 0.0:
			_pulse(_bolt.global_position)
	_bolt.visible = _bolt_left > 0.0

func _pulse(point: Vector3) -> void:
	_flash.global_position = point
	_flash.scale = Vector3.ONE * 0.9
	_flash_left = 0.22
	_flash.show()

func _update_cues() -> void:
	var aiming := state == State.TRACKING or state == State.LOCKED
	var locked := state == State.LOCKED
	_beam.visible = aiming
	_ring.visible = locked
	var color := Color(1.0, 0.17, 0.035) if locked else Color(1.0, 0.64, 0.13)
	_charge_glow.albedo_color = color if aiming else Color(0.27, 0.13, 0.025)
	_charge_glow.emission = color
	_charge_glow.emission_energy_multiplier = (1.8 + (1.0 - _time_left / WINDUP) * 2.0) if locked else float(aiming)
	if aiming:
		_glow.albedo_color = color
		_glow.emission = color
		var origin := _muzzle.global_position
		var ray := locked_point - origin
		if ray.length_squared() > 0.01:
			var direction := ray.normalized()
			var axis := Basis(Quaternion(Vector3.UP, direction))
			_beam.global_transform = Transform3D(axis.scaled_local(Vector3(1.8 if locked else 1.0, ray.length(), 1.8 if locked else 1.0)), origin + ray * 0.5)
			_ring.global_transform = Transform3D(axis, locked_point)
	var message := ""
	if _flow.mounted:
		if _dragon.flak_stagger_time > 0.0:
			message = "防空命中   ·   喷火中断，正在失稳"
			color = Color(1.0, 0.36, 0.22)
		elif locked:
			message = "离开锁定点   ·   %.1f 秒后开火" % maxf(_time_left, 0.0)
		elif state == State.TRACKING:
			message = "防空塔正在瞄准"
		elif state == State.RELOADING and _dragon.global_position.distance_squared_to(_pivot.global_position) < RANGE * RANGE * 1.5:
			message = "防空塔装填中   ·   %.1f 秒" % _time_left
			color = Color(0.74, 0.94, 0.66)
		elif state == State.DESTROYED and _time_left > 0.0:
			message = "防空塔已摧毁"
	_warning.text = message
	_warning.modulate = color
	_warning.visible = not message.is_empty()

func _build_weapon(body: RigidBody3D) -> void:
	_pivot = Node3D.new()
	body.add_child(_pivot)
	_gun = Node3D.new()
	_pivot.add_child(_gun)
	_gun.position.y = 0.97
	var steel := _metal(Color(0.105, 0.12, 0.14), 0.64)
	var brass := _metal(Color(0.55, 0.30, 0.12), 0.5)
	var wood := _metal(Color(0.27, 0.14, 0.07), 0.04)
	_model(_pivot, _cylinder(1.12, 0.33), brass, Vector3(0, 0.60, 0))
	_model(_gun, _box(Vector3(1.45, 0.8, 1.8)), wood, Vector3(0, 0.0, -0.28))
	for side in [-1.0, 1.0]:
		_model(_gun, _box(Vector3(0.17, 0.94, 1.5)), steel, Vector3(side * 0.74, 0.03, -0.28))
		_model(_gun, _box(Vector3(0.27, 0.30, 1.95)), brass, Vector3(side * 0.87, -0.26, -0.28))
	var barrel := _model(_gun, _cylinder(0.29, 2.6), steel, Vector3(0, 0.27, 0.83))
	barrel.rotation.x = PI / 2.0
	for band in [0.1, 1.14, 2.11]:
		_model(_gun, _cylinder(0.37, 0.19), brass, Vector3(0, 0.27, band)).rotation.x = PI / 2.0
	_charge_glow = _luminous(Color(1.0, 0.55, 0.09))
	_model(_gun, _cylinder(0.214, 0.04), _charge_glow, Vector3(0, 0.27, 2.22)).rotation.x = PI / 2.0
	_muzzle = Marker3D.new()
	_gun.add_child(_muzzle)
	_muzzle.position = Vector3(0, 0.27, 2.28)

func _build_cues() -> void:
	_glow = _luminous(Color(1.0, 0.55, 0.09))
	_beam = _effect(_cylinder(0.055, 1.0), _glow)
	var ring := TorusMesh.new()
	ring.inner_radius = 3.25
	ring.outer_radius = 3.53
	ring.rings = 32
	ring.ring_segments = 8
	_ring = _effect(ring, _glow)
	_bolt = _effect(_cylinder(0.29, 3.3), _luminous(Color(1.0, 0.62, 0.15)))
	var flash := SphereMesh.new()
	flash.radial_segments = 12
	flash.rings = 6
	_flash = _effect(flash, _luminous(Color(1.0, 0.30, 0.05)))
	var layer := CanvasLayer.new()
	layer.layer = 35
	add_child(layer)
	_warning = Label.new()
	layer.add_child(_warning)
	_warning.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_warning.offset_left = -195
	_warning.offset_right = 195
	_warning.offset_top = 72
	_warning.offset_bottom = 107
	_warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warning.add_theme_font_size_override("font_size", 24)
	_warning.add_theme_constant_override("outline_size", 8)
	_warning.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.01))
	_warning.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _effect(mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := _model(self, mesh, material, Vector3.ZERO)
	node.top_level = true
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

func _model(parent: Node3D, mesh: Mesh, material: Material, offset: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = offset
	parent.add_child(node)
	return node

func _cylinder(radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 1
	return mesh

func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh

func _metal(color: Color, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = 0.64
	return material

func _luminous(color: Color) -> StandardMaterial3D:
	var material := _metal(color, 0.0)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 1.4
	return material
