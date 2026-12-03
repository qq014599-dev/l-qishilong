extends Node
class_name DragonMount

enum MountInteractionMode {
	AUTO_MESH_BOUNDS,
	MANUAL_BOX,
}

@export_group("Seat Binding")
## Offset for a generated seat, in skeleton rest space. Authored seats keep their transform.
@export var rider_seat_rest_offset := Vector3.ZERO
@export var rider_bone_name: StringName = &"Spine2"
@export var rider_seat_path := NodePath("../VisualRoot/Irval_Dragon_Textured/SK_Irval_the_Wyvern_Re_Armature/Skeleton3D/BoneAttachment3D_Rider/RiderSeat")

@export_group("Runtime Rider Tuning")
@export var rider_offset_x := -2.05
@export var rider_offset_y := -0.55
@export var rider_offset_z := 0.25
@export_range(-180.0, 180.0, 1.0) var rider_rotation_x_degrees := 1.0
@export_range(-180.0, 180.0, 1.0) var rider_yaw_degrees := 0.0
@export_range(-180.0, 180.0, 1.0) var rider_rotation_z_degrees := 55.0

@export_group("Mount Point Paths")
@export var mount_start_left_path := NodePath("../MountPoints/MountStartLeft")
@export var mount_start_right_path := NodePath("../MountPoints/MountStartRight")
@export var dismount_point_left_path := NodePath("../MountPoints/DismountPointLeft")
@export var interaction_area_path := NodePath("../MountInteractionArea")
@export var rider_camera_rig_path := NodePath("../RiderCameraRig")

@export_group("Mount Interaction Volume")
@export_enum("AUTO_MESH_BOUNDS", "MANUAL_BOX") var mount_interaction_mode: int = MountInteractionMode.AUTO_MESH_BOUNDS
@export var mount_interaction_padding := Vector3(2.0, 2.0, 2.0)
@export var mount_interaction_scale := Vector3(1.1, 1.2, 1.1)
@export var mount_interaction_debug := false

var _dragon: CharacterBody3D
var _dragon_skeleton: Skeleton3D
var _seat_attachment: BoneAttachment3D
var _rider_seat: Marker3D
var _rider_yaw_offset := 0.0
var _rider_defaults: Dictionary
var _interaction_area: Area3D
var _interaction_shape_node: CollisionShape3D
var _dragon_visual_bounds := AABB()
var _interaction_size := Vector3.ZERO
var _interaction_center := Vector3.ZERO
var _dragon_bounds_debug_mesh: MeshInstance3D
var _interaction_debug_mesh: MeshInstance3D


func _ready() -> void:
	_rider_defaults = get_runtime_tuning_values()
	_dragon = get_parent() as CharacterBody3D
	_setup_interaction_area()
	call_deferred("_bind_rider_seat")
	call_deferred("update_mount_interaction_bounds")


func is_seat_ready() -> bool:
	return is_instance_valid(_rider_seat)


func get_rider_seat() -> Marker3D:
	return _rider_seat


func get_rider_seat_transform() -> Transform3D:
	if not is_seat_ready():
		return _dragon.global_transform
	# Pelvis supplies the animated seat position, but its pitch/roll would turn
	# the humanoid sideways. Rider orientation stays upright and follows only the
	# dragon body's horizontal heading.
	var result := _rider_seat.global_transform
	result.basis = Basis(Vector3.UP, _dragon.global_rotation.y)
	return result


func get_rider_yaw_offset() -> float:
	return _rider_yaw_offset


func get_tuned_rider_position() -> Vector3:
	if not is_seat_ready():
		return _dragon.global_position
	return _rider_seat.global_position + get_mounted_world_offset()


func get_mounted_world_offset() -> Vector3:
	var dragon_right := _dragon.global_transform.basis.x
	dragon_right.y = 0.0
	if dragon_right.length_squared() <= 0.0001:
		dragon_right = Vector3.RIGHT
	dragon_right = dragon_right.normalized()
	var dragon_backward := _dragon.global_transform.basis.z
	dragon_backward.y = 0.0
	if dragon_backward.length_squared() <= 0.0001:
		dragon_backward = Vector3.BACK
	dragon_backward = dragon_backward.normalized()
	return (
		dragon_right * rider_offset_x
		+ Vector3.UP * rider_offset_y
		+ dragon_backward * rider_offset_z
	)


func get_runtime_tuning_values() -> Dictionary:
	return {
		&"rider_offset_x": rider_offset_x,
		&"rider_offset_y": rider_offset_y,
		&"rider_offset_z": rider_offset_z,
		&"rider_rotation_x_degrees": rider_rotation_x_degrees,
		&"rider_yaw_degrees": rider_yaw_degrees,
		&"rider_rotation_z_degrees": rider_rotation_z_degrees,
	}


func apply_runtime_tuning_value(key: StringName, value: float) -> void:
	match key:
		&"rider_offset_x":
			rider_offset_x = value
		&"rider_offset_y":
			rider_offset_y = value
		&"rider_offset_z":
			rider_offset_z = value
		&"rider_rotation_x_degrees":
			rider_rotation_x_degrees = value
		&"rider_yaw_degrees":
			rider_yaw_degrees = value
		&"rider_rotation_z_degrees":
			rider_rotation_z_degrees = value


func reset_runtime_tuning() -> void:
	for key: StringName in _rider_defaults:
		apply_runtime_tuning_value(key, _rider_defaults[key])


func get_nearest_mount_start(world_position: Vector3) -> Marker3D:
	var left := get_node_or_null(mount_start_left_path) as Marker3D
	var right := get_node_or_null(mount_start_right_path) as Marker3D
	if left == null:
		return right
	if right == null:
		return left
	return left if world_position.distance_squared_to(left.global_position) <= world_position.distance_squared_to(right.global_position) else right


func get_mount_start_left() -> Marker3D:
	return get_node_or_null(mount_start_left_path) as Marker3D


func get_mount_start_right() -> Marker3D:
	return get_node_or_null(mount_start_right_path) as Marker3D


func get_dismount_point() -> Marker3D:
	return get_node_or_null(dismount_point_left_path) as Marker3D


func get_interaction_area() -> Area3D:
	return _interaction_area


func is_body_in_interaction_area(body: PhysicsBody3D) -> bool:
	if not is_instance_valid(_interaction_area) or not is_instance_valid(body):
		return false
	if _interaction_area.overlaps_body(body):
		return true
	# Area3D overlap lists can be one physics frame late after the dragon or its
	# runtime-scaled interaction volume moves. Use the authored BoxShape3D as a
	# deterministic fallback so the E prompt does not disappear near the dragon.
	if not is_instance_valid(_interaction_shape_node) or _interaction_shape_node.disabled:
		return false
	var box := _interaction_shape_node.shape as BoxShape3D
	if box == null:
		return false
	var local_body_position := _interaction_shape_node.global_transform.affine_inverse() * body.global_position
	var body_margin := Vector3(0.5, 1.0, 0.5)
	var half_size := box.size * 0.5 + body_margin
	return (
		absf(local_body_position.x) <= half_size.x
		and absf(local_body_position.y) <= half_size.y
		and absf(local_body_position.z) <= half_size.z
	)


func update_mount_interaction_bounds() -> void:
	if not is_instance_valid(_interaction_area) or not is_instance_valid(_interaction_shape_node):
		_setup_interaction_area()
	if not is_instance_valid(_interaction_shape_node):
		return
	_dragon_visual_bounds = _calculate_visual_bounds_in_dragon_space()
	if _dragon_visual_bounds.size.length_squared() <= 0.000001:
		push_warning("DragonMount: no MeshInstance3D bounds were found for MountInteractionArea.")
		return
	var box := _interaction_shape_node.shape as BoxShape3D
	if box == null:
		box = BoxShape3D.new()
		_interaction_shape_node.shape = box
	if mount_interaction_mode == MountInteractionMode.AUTO_MESH_BOUNDS:
		var safe_scale := Vector3(
			maxf(absf(mount_interaction_scale.x), 0.01),
			maxf(absf(mount_interaction_scale.y), 0.01),
			maxf(absf(mount_interaction_scale.z), 0.01)
		)
		var safe_padding := Vector3(
			maxf(mount_interaction_padding.x, 0.0),
			maxf(mount_interaction_padding.y, 0.0),
			maxf(mount_interaction_padding.z, 0.0)
		)
		_interaction_size = _dragon_visual_bounds.size * safe_scale + safe_padding * 2.0
		_interaction_center = _dragon_visual_bounds.get_center()
		box.size = _interaction_size
		_interaction_shape_node.position = _interaction_center
	else:
		_interaction_size = box.size
		_interaction_center = _interaction_shape_node.position
	_update_interaction_debug_visuals()


func set_mount_interaction_debug(enabled: bool) -> void:
	mount_interaction_debug = enabled
	_update_interaction_debug_visuals()


func get_mount_interaction_debug_data() -> Dictionary:
	var size_multiplier := 1.0
	if _dragon != null and _dragon.has_method("get_dragon_size_multiplier"):
		size_multiplier = float(_dragon.get_dragon_size_multiplier())
	return {
		&"dragon_visual_size": _dragon_visual_bounds.size,
		&"interaction_size": _interaction_size,
		&"interaction_center": _interaction_center,
		&"dragon_effective_scale": Vector3.ONE * size_multiplier,
	}


func get_mount_interaction_debug_text() -> String:
	var data := get_mount_interaction_debug_data()
	var visual_size: Vector3 = data[&"dragon_visual_size"]
	var area_size: Vector3 = data[&"interaction_size"]
	var center: Vector3 = data[&"interaction_center"]
	var effective_scale: Vector3 = data[&"dragon_effective_scale"]
	return (
		"巨龙模型尺寸： X %.2f  Y %.2f  Z %.2f\n"
		+ "交互范围尺寸： X %.2f  Y %.2f  Z %.2f\n"
		+ "交互范围中心： X %.2f  Y %.2f  Z %.2f\n"
		+ "巨龙实际缩放： X %.2f  Y %.2f  Z %.2f"
	) % [
		visual_size.x, visual_size.y, visual_size.z,
		area_size.x, area_size.y, area_size.z,
		center.x, center.y, center.z,
		effective_scale.x, effective_scale.y, effective_scale.z,
	]


func get_rider_camera_rig() -> Marker3D:
	return get_node_or_null(rider_camera_rig_path) as Marker3D


func can_safely_dismount() -> bool:
	if bool(_dragon.get("flight_mode")):
		return false
	if Vector3(_dragon.velocity.x, 0.0, _dragon.velocity.z).length() >= 1.0:
		return false
	if _dragon.is_on_floor():
		return true
	var query := PhysicsRayQueryParameters3D.create(
		_dragon.global_position + Vector3.UP * 0.75,
		_dragon.global_position + Vector3.DOWN * 1.5,
		_dragon.collision_mask
	)
	query.exclude = [_dragon.get_rid()]
	return not _dragon.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func get_bound_bone_name() -> StringName:
	return rider_bone_name if is_seat_ready() else &""


func _bind_rider_seat() -> void:
	_dragon_skeleton = _find_skeleton(_dragon.get_node_or_null("VisualRoot"))
	if _dragon_skeleton == null:
		push_error("DragonMount: dragon Skeleton3D was not found.")
		return
	var bone_index := _dragon_skeleton.find_bone(rider_bone_name)
	if bone_index < 0:
		push_error("DragonMount: rider bone %s was not found." % rider_bone_name)
		return
	_rider_seat = get_node_or_null(rider_seat_path) as Marker3D
	if _rider_seat == null:
		_rider_seat = _create_runtime_rider_seat(bone_index)
		if _rider_seat == null:
			push_error("DragonMount: RiderSeat could not be created for %s." % rider_bone_name)
			return
	_seat_attachment = _rider_seat.get_parent() as BoneAttachment3D
	if _seat_attachment == null:
		push_error("DragonMount: RiderSeat must be a child of BoneAttachment3D_Rider.")
		_rider_seat = null
		return
	if _seat_attachment.bone_name != rider_bone_name:
		push_error("DragonMount: BoneAttachment3D_Rider must bind to %s, found %s." % [rider_bone_name, _seat_attachment.bone_name])
		_rider_seat = null
		return
	var attachment_rest_world := _dragon_skeleton.global_transform * _dragon_skeleton.get_bone_global_rest(bone_index)
	var authored_rest_world := attachment_rest_world * _rider_seat.transform
	var seat_forward := -authored_rest_world.basis.z
	seat_forward.y = 0.0
	var dragon_forward := -_dragon.global_transform.basis.z
	dragon_forward.y = 0.0
	if seat_forward.length_squared() > 0.0001 and dragon_forward.length_squared() > 0.0001:
		var seat_yaw := atan2(-seat_forward.x, -seat_forward.z)
		var dragon_yaw := atan2(-dragon_forward.x, -dragon_forward.z)
		_rider_yaw_offset = angle_difference(dragon_yaw, seat_yaw)


func _create_runtime_rider_seat(bone_index: int) -> Marker3D:
	# The imported GLB cannot persist editor children by itself. If a scene
	# migration loses the authored attachment, recreate the exact required
	# hierarchy instead of disabling the whole E interaction.
	var attachment := _dragon_skeleton.get_node_or_null("BoneAttachment3D_Rider") as BoneAttachment3D
	if attachment == null:
		attachment = BoneAttachment3D.new()
		attachment.name = "BoneAttachment3D_Rider"
		_dragon_skeleton.add_child(attachment)
	attachment.bone_name = rider_bone_name

	var seat := attachment.get_node_or_null("RiderSeat") as Marker3D
	if seat == null:
		seat = Marker3D.new()
		seat.name = "RiderSeat"
		var rest_basis := _dragon_skeleton.get_bone_global_rest(bone_index).basis
		seat.position = rest_basis.inverse() * rider_seat_rest_offset
		attachment.add_child(seat)
	return seat


func _find_skeleton(node: Node) -> Skeleton3D:
	if node == null:
		return null
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _setup_interaction_area() -> void:
	_interaction_area = get_node_or_null(interaction_area_path) as Area3D
	if _interaction_area == null:
		push_error("DragonMount: MountInteractionArea was not found at %s." % interaction_area_path)
		return
	_interaction_area.monitoring = true
	_interaction_shape_node = _interaction_area.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _interaction_shape_node == null:
		push_error("DragonMount: MountInteractionArea requires CollisionShape3D.")


func _calculate_visual_bounds_in_dragon_space() -> AABB:
	var visual_root := _dragon.get_node_or_null("VisualRoot") as Node3D
	if visual_root == null:
		return AABB()
	var mesh_nodes := visual_root.find_children("*", "MeshInstance3D", true, false)
	var dragon_inverse := _dragon.global_transform.affine_inverse()
	var bounds := AABB()
	var has_point := false
	for node in mesh_nodes:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var mesh_aabb := mesh_instance.get_aabb()
		var mesh_to_dragon := dragon_inverse * mesh_instance.global_transform
		for x_index in range(2):
			for y_index in range(2):
				for z_index in range(2):
					var local_corner := mesh_aabb.position + Vector3(
						mesh_aabb.size.x * x_index,
						mesh_aabb.size.y * y_index,
						mesh_aabb.size.z * z_index
					)
					var point := mesh_to_dragon * local_corner
					if not has_point:
						bounds = AABB(point, Vector3.ZERO)
						has_point = true
					else:
						bounds = bounds.expand(point)
	return bounds


func _update_interaction_debug_visuals() -> void:
	if not mount_interaction_debug:
		if is_instance_valid(_dragon_bounds_debug_mesh):
			_dragon_bounds_debug_mesh.visible = false
		if is_instance_valid(_interaction_debug_mesh):
			_interaction_debug_mesh.visible = false
		return
	_dragon_bounds_debug_mesh = _ensure_debug_box(
		_dragon_bounds_debug_mesh,
		"MountDebugDragonBounds",
		Color(0.15, 0.65, 1.0, 0.13)
	)
	_interaction_debug_mesh = _ensure_debug_box(
		_interaction_debug_mesh,
		"MountDebugInteractionBounds",
		Color(0.2, 1.0, 0.25, 0.10)
	)
	_set_debug_box_transform(_dragon_bounds_debug_mesh, _dragon_visual_bounds.get_center(), _dragon_visual_bounds.size)
	_set_debug_box_transform(_interaction_debug_mesh, _interaction_center, _interaction_size)


func _ensure_debug_box(current: MeshInstance3D, node_name: StringName, color: Color) -> MeshInstance3D:
	if is_instance_valid(current):
		current.visible = true
		return current
	var result := MeshInstance3D.new()
	result.name = node_name
	result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.no_depth_test = true
	material.albedo_color = color
	result.material_override = material
	_dragon.add_child(result)
	return result


func _set_debug_box_transform(debug_mesh: MeshInstance3D, center: Vector3, size: Vector3) -> void:
	var box_mesh := debug_mesh.mesh as BoxMesh
	if box_mesh == null:
		box_mesh = BoxMesh.new()
		debug_mesh.mesh = box_mesh
	box_mesh.size = size
	debug_mesh.position = center
	debug_mesh.visible = mount_interaction_debug
