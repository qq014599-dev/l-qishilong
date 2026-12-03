extends Node3D

enum MountState {
	ON_FOOT,
	MOUNT_APPROACH,
	MOUNT_ALIGN,
	MOUNTING,
	MOUNTED,
	DISMOUNTING,
}

@export_group("Interaction")
@export_range(-1.0, 1.0, 0.05) var mount_facing_threshold := 0.5

@export_group("Mount Approach")
@export var mount_approach_stop_distance := 0.08
@export var mount_alignment_tolerance_degrees := 5.0
@export_range(0.20, 0.50, 0.01) var mount_align_duration := 0.28

@export_group("Camera And Dismount")
@export_range(0.5, 0.8, 0.01) var camera_blend_duration := 0.65
@export_range(0.2, 1.0, 0.01) var dismount_duration := 0.35

@export_group("Debug")
@export var mount_debug := false

@export_group("Scene Nodes")
@export_node_path("CharacterBody3D") var player_path := NodePath("../Player")
@export_node_path("CharacterBody3D") var dragon_path := NodePath("../Dragon")
@export_node_path("CanvasLayer") var tuning_panel_path := NodePath("../RuntimeTuning")
@export_node_path("PanelContainer") var prompt_panel_path := NodePath("../InteractionHUD/PromptPanel")
@export_node_path("Label") var prompt_label_path := NodePath("../InteractionHUD/PromptPanel/PromptLabel")
@export_node_path("Label") var mode_label_path := NodePath("../InteractionHUD/ModeLabel")

@onready var player: CharacterBody3D = get_node(player_path)
@onready var dragon: CharacterBody3D = get_node(dragon_path)
@onready var mount_component: Node = dragon.get_node("DragonMountComponent")
@onready var tuning_panel: CanvasLayer = get_node(tuning_panel_path)
@onready var prompt_panel: PanelContainer = get_node(prompt_panel_path)
@onready var prompt_label: Label = get_node(prompt_label_path)
@onready var mode_label: Label = get_node(mode_label_path)

var mounted := false
var mount_state := MountState.ON_FOOT
var _state_elapsed := 0.0
var _mount_animation_duration := 0.0
var _active_mount_start: Marker3D
var _active_mount_side: StringName = &"None"
var _mount_animation_start_position := Vector3.ZERO
var _saved_player_collision_layer := 2
var _saved_player_collision_mask := 1
var _align_from := Transform3D.IDENTITY
var _align_to := Transform3D.IDENTITY
var _camera_blend: Camera3D
var _camera_blend_from := Transform3D.IDENTITY
var _camera_blend_to: Camera3D
var _camera_blend_elapsed := 0.0
var _camera_blend_active := false
var _debug_elapsed := 0.0


func _ready() -> void:
	# Dragon moves at the default physics priority. Run rider binding later in
	# the same frame so flight cannot leave the player one frame behind.
	process_physics_priority = 100
	process_priority = 100
	call_deferred("_initialize_character_mode")


func _process(delta: float) -> void:
	_update_camera_blend(delta)
	# BoneAttachment3D receives animation pose updates in the render process.
	# A second non-physical sync removes visible separation from animated spine
	# motion while the physics sync remains authoritative for world movement.
	if mount_state == MountState.MOUNTED:
		_sync_mounted_rider()
	_update_mount_debug(delta)
	match mount_state:
		MountState.ON_FOOT:
			_update_on_foot_prompt()
		MountState.MOUNT_ALIGN:
			_update_mount_align(delta)
		MountState.MOUNTING:
			_update_mounting(delta)
		MountState.DISMOUNTING:
			_update_dismounting(delta)


func _physics_process(delta: float) -> void:
	if mount_state == MountState.MOUNT_APPROACH:
		_update_mount_approach(delta)
	elif mount_state == MountState.MOUNTED:
		_sync_mounted_rider()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E):
		return
	if mount_state == MountState.ON_FOOT and _can_begin_mount():
		_begin_mount()
		get_viewport().set_input_as_handled()
	elif mount_state == MountState.MOUNTED and mount_component.can_safely_dismount():
		_begin_dismount()
		get_viewport().set_input_as_handled()
func _initialize_character_mode() -> void:
	mounted = false
	mount_state = MountState.ON_FOOT
	_active_mount_side = &"None"
	dragon.set_control_enabled(false)
	player.set_control_enabled(true)
	player.set_mount_camera_input_enabled(false)
	player.set_physics_process(true)
	player.set_process_input(true)
	player.set_process_unhandled_input(true)
	player.clear_mounted_visual_transform()
	player.visible = true
	player.collision_layer = _saved_player_collision_layer
	player.collision_mask = _saved_player_collision_mask
	player.get_follow_camera().current = true
	tuning_panel.set_active_controller(player)
	dragon.get_follow_camera().current = false
	mode_label.text = "当前控制：骑士  |  面向并靠近龙后按 E 骑乘  |  C 切换人物视角"
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _update_on_foot_prompt() -> void:
	var available := _can_begin_mount()
	prompt_panel.visible = available
	if available:
		prompt_label.text = "E - 骑乘巨龙"


func _can_begin_mount() -> bool:
	return mount_state == MountState.ON_FOOT \
		and mount_component.is_seat_ready() \
		and player.is_animation_ready() \
		and player.is_on_floor() \
		and mount_component.is_body_in_interaction_area(player)


func _begin_mount() -> void:
	# Select once from the player's actual distance to both editor-authored
	# markers. The selected side stays locked for the complete Mount flow.
	_active_mount_start = mount_component.get_nearest_mount_start(player.global_position)
	if _active_mount_start == null:
		push_error("MountController: neither MountStartLeft nor MountStartRight was found.")
		return
	_active_mount_side = &"Left" if _active_mount_start == mount_component.get_mount_start_left() else &"Right"
	mount_state = MountState.MOUNT_APPROACH
	_state_elapsed = 0.0
	prompt_panel.visible = false
	player.set_first_person(false)
	player.set_control_enabled(false)
	player.set_physics_process(false)
	player.set_mount_camera_input_enabled(true)
	_saved_player_collision_layer = player.collision_layer
	_saved_player_collision_mask = player.collision_mask
	player.play_mount_approach_walk()
	mode_label.text = "正在自动走向龙%s侧上龙点……" % ("左" if _active_mount_side == &"Left" else "右")


func _update_mount_approach(delta: float) -> void:
	var target := _active_mount_start.global_position
	var horizontal_delta := Vector3(target.x - player.global_position.x, 0.0, target.z - player.global_position.z)
	var remaining := horizontal_delta.length()
	if remaining <= mount_approach_stop_distance:
		player.velocity.x = 0.0
		player.velocity.z = 0.0
		player.play_mount_alignment_idle()
		mount_state = MountState.MOUNT_ALIGN
		_state_elapsed = 0.0
		mode_label.text = "正在面对龙并确认上龙方向……"
		return

	var direction := horizontal_delta / remaining
	var desired_speed: float = minf(player.walk_speed, remaining / maxf(delta, 0.001))
	player.velocity.x = move_toward(player.velocity.x, direction.x * desired_speed, player.ground_acceleration * delta)
	player.velocity.z = move_toward(player.velocity.z, direction.z * desired_speed, player.ground_acceleration * delta)
	if player.is_on_floor():
		player.velocity.y = -0.5
	else:
		player.velocity.y -= float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) * delta
	_rotate_player_visual_toward(direction, delta)
	player.play_mount_approach_walk()
	player.move_and_slide()


func _update_mount_align(delta: float) -> void:
	player.velocity.x = 0.0
	player.velocity.z = 0.0
	var direction := dragon.global_position - player.global_position
	direction.y = 0.0
	if direction.length_squared() <= 0.0001:
		_begin_mount_animation()
		return
	direction = direction.normalized()
	var target_yaw := _visual_local_yaw_for_world_direction(direction)
	var model_root: Node3D = player.get_model_root()
	var turn_speed := PI / maxf(mount_align_duration, 0.001)
	model_root.rotation.y = move_toward(model_root.rotation.y, target_yaw, turn_speed * delta)
	var error_degrees := absf(rad_to_deg(angle_difference(model_root.rotation.y, target_yaw)))
	if error_degrees <= mount_alignment_tolerance_degrees:
		model_root.rotation.y = target_yaw
		_begin_mount_animation()


func _begin_mount_animation() -> void:
	# The project currently has one Climbing/Mount clip. Left and Right share it
	# without negative-scale mirroring; _active_mount_side keeps the interface
	# ready for separate MountLeft/MountRight clips later.
	if not player.play_mount_animation():
		push_error("MountController: locomotion/mount could not be played.")
		_cancel_mount()
		return
	_mount_animation_duration = player.get_mount_animation_duration()
	if _mount_animation_duration <= 0.0:
		push_error("MountController: Climbing animation has no valid duration.")
		_cancel_mount()
		return
	mount_state = MountState.MOUNTING
	_state_elapsed = 0.0
	_mount_animation_start_position = player.global_position
	player.velocity = Vector3.ZERO
	mode_label.text = "正在骑上巨龙……"


func _update_mounting(delta: float) -> void:
	# Do not write Player position, run Approach, use Motion Warp, or attach to
	# RiderSeat while the authored 1.0x animation is playing.
	_state_elapsed += delta
	if _state_elapsed >= _mount_animation_duration:
		_complete_mount()


func _complete_mount() -> void:
	# Mount animation owns the climb. RiderSeat becomes authoritative only on the
	# final animation frame, where one explicit snap establishes the binding.
	if not mount_component.is_seat_ready():
		push_error("MountController: RiderSeat is unavailable at Mount completion.")
		_cancel_mount()
		return
	mount_state = MountState.MOUNTED
	mounted = true
	_sync_player_to_rider_seat()
	player.velocity = Vector3.ZERO
	player.collision_layer = 0
	player.collision_mask = 0
	player.set_mount_camera_input_enabled(false)
	dragon.set_control_enabled(true)
	tuning_panel.set_active_controller(dragon)
	_start_camera_blend(player.get_follow_camera(), dragon.get_follow_camera())
	mode_label.text = "当前控制：巨龙  |  地面低速时按 E 下龙"
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _correct_final_rider_yaw() -> void:
	# Use the controller's exact W movement direction, not a stale rider yaw or
	# the Dragon root while it is still interpolating toward the camera heading.
	var dragon_forward: Vector3 = dragon.get_w_forward_direction() \
		if dragon.has_method("get_w_forward_direction") else -dragon.global_transform.basis.z
	dragon_forward.y = 0.0
	if dragon_forward.length_squared() <= 0.001:
		return
	dragon_forward = dragon_forward.normalized()
	var dragon_yaw := atan2(-dragon_forward.x, -dragon_forward.z)
	var rider_visual_yaw := dragon_yaw + deg_to_rad(mount_component.rider_yaw_degrees)
	# Locomotion keeps ownership of ModelRoot. Build the desired mounted visual
	# basis, then put only the difference on MountedVisualPivot.
	var model_root: Node3D = player.get_model_root()
	var desired_model_local_euler := Vector3(
		deg_to_rad(mount_component.rider_rotation_x_degrees),
		rider_visual_yaw
		- player.global_rotation.y
		+ deg_to_rad(player.model_forward_offset_degrees),
		deg_to_rad(mount_component.rider_rotation_z_degrees)
	)
	var desired_model_local_basis := Basis.from_euler(desired_model_local_euler)
	var model_base_basis := model_root.basis.orthonormalized()
	var pivot_basis := desired_model_local_basis * model_base_basis.inverse()
	var world_offset: Vector3 = mount_component.get_mounted_world_offset()
	var local_position_offset := player.global_basis.inverse() * world_offset
	player.apply_mounted_visual_transform(local_position_offset, pivot_basis)


func _sync_mounted_rider() -> void:
	if not mount_component.is_seat_ready():
		if mount_debug:
			push_error("Mounted player lost RiderSeat binding.")
		return
	_sync_player_to_rider_seat()


func _sync_player_to_rider_seat() -> void:
	# RiderSeat owns CharacterBody3D world position. P tuning never writes Player
	# position; it is applied exclusively to MountedVisualPivot below.
	player.global_position = mount_component.get_rider_seat().global_position
	player.velocity = Vector3.ZERO
	_correct_final_rider_yaw()


func _player_facing_dot_to_dragon() -> float:
	var player_forward := _player_visual_forward()
	var direction_to_dragon := dragon.global_position - player.global_position
	direction_to_dragon.y = 0.0
	if player_forward.length_squared() <= 0.0001 or direction_to_dragon.length_squared() <= 0.0001:
		return -1.0
	return player_forward.normalized().dot(direction_to_dragon.normalized())


func _player_visual_forward() -> Vector3:
	var logical_yaw: float = player.get_model_root().global_rotation.y - deg_to_rad(player.model_forward_offset_degrees)
	var forward := -Basis(Vector3.UP, logical_yaw).z
	forward.y = 0.0
	return forward.normalized()


func _visual_local_yaw_for_world_direction(direction: Vector3) -> float:
	var horizontal := direction
	horizontal.y = 0.0
	if horizontal.length_squared() <= 0.0001:
		return player.get_model_root().rotation.y
	horizontal = horizontal.normalized()
	var world_logic_yaw := atan2(-horizontal.x, -horizontal.z)
	return world_logic_yaw - player.global_rotation.y + deg_to_rad(player.model_forward_offset_degrees)


func _rotate_player_visual_toward(direction: Vector3, delta: float) -> void:
	var model_root: Node3D = player.get_model_root()
	var target_yaw := _visual_local_yaw_for_world_direction(direction)
	var turn_weight := 1.0 - exp(-player.turn_speed * delta)
	model_root.rotation.y = lerp_angle(model_root.rotation.y, target_yaw, turn_weight)


func _begin_dismount() -> void:
	var dismount_point: Marker3D = mount_component.get_dismount_point()
	if dismount_point == null:
		return
	mount_state = MountState.DISMOUNTING
	mounted = false
	_state_elapsed = 0.0
	# Mounted offsets belong to the riding visual only. Clear them before the
	# ordinary Player transform is interpolated toward the ground marker.
	player.clear_mounted_visual_transform()
	_align_from = player.global_transform
	_align_to = dismount_point.global_transform
	dragon.set_control_enabled(false)
	_start_camera_blend(dragon.get_follow_camera(), player.get_follow_camera())
	mode_label.text = "正在下龙……"


func _update_dismounting(delta: float) -> void:
	_state_elapsed += delta
	var progress := clampf(_state_elapsed / maxf(dismount_duration, 0.001), 0.0, 1.0)
	player.global_transform = _interpolate_transform(_align_from, _align_to, _smoothstep01(progress))
	if progress < 1.0:
		return
	player.collision_layer = _saved_player_collision_layer
	player.collision_mask = _saved_player_collision_mask
	player.set_physics_process(true)
	player.set_control_enabled(true)
	player.set_mount_camera_input_enabled(false)
	player.resume_on_foot_animation()
	tuning_panel.set_active_controller(player)
	mount_state = MountState.ON_FOOT
	_active_mount_side = &"None"
	mode_label.text = "当前控制：骑士  |  面向并靠近龙后按 E 骑乘  |  C 切换人物视角"


func _cancel_mount() -> void:
	player.clear_mounted_visual_transform()
	player.collision_layer = _saved_player_collision_layer
	player.collision_mask = _saved_player_collision_mask
	player.set_physics_process(true)
	player.set_control_enabled(true)
	player.set_mount_camera_input_enabled(false)
	player.resume_on_foot_animation()
	mount_state = MountState.ON_FOOT
	_active_mount_side = &"None"


func _start_camera_blend(from_camera: Camera3D, to_camera: Camera3D) -> void:
	if is_instance_valid(_camera_blend):
		_camera_blend.queue_free()
	_camera_blend = Camera3D.new()
	_camera_blend.name = "MountCameraBlend"
	add_child(_camera_blend)
	_camera_blend.global_transform = from_camera.global_transform
	_camera_blend.fov = from_camera.fov
	_camera_blend.cull_mask = from_camera.cull_mask
	_camera_blend.current = true
	_camera_blend_from = from_camera.global_transform
	_camera_blend_to = to_camera
	_camera_blend_elapsed = 0.0
	_camera_blend_active = true


func _update_camera_blend(delta: float) -> void:
	if not _camera_blend_active or not is_instance_valid(_camera_blend) or not is_instance_valid(_camera_blend_to):
		return
	_camera_blend_elapsed += delta
	var progress := clampf(_camera_blend_elapsed / maxf(camera_blend_duration, 0.001), 0.0, 1.0)
	_camera_blend.global_transform = _interpolate_transform(_camera_blend_from, _camera_blend_to.global_transform, _smoothstep01(progress))
	_camera_blend.fov = lerpf(_camera_blend.fov, _camera_blend_to.fov, _smoothstep01(progress))
	if progress >= 1.0:
		_camera_blend_to.current = true
		_camera_blend_active = false
		_camera_blend.queue_free()


func _update_mount_debug(delta: float) -> void:
	if not mount_debug:
		return
	_debug_elapsed += delta
	if _debug_elapsed < 0.5:
		return
	_debug_elapsed = 0.0
	var remaining := -1.0
	if is_instance_valid(_active_mount_start):
		var offset := _active_mount_start.global_position - player.global_position
		offset.y = 0.0
		remaining = offset.length()
	var angle_error := 0.0
	if mount_state == MountState.MOUNT_ALIGN:
		var direction := dragon.global_position - player.global_position
		direction.y = 0.0
		var target_yaw := _visual_local_yaw_for_world_direction(direction)
		angle_error = absf(rad_to_deg(angle_difference(player.get_model_root().rotation.y, target_yaw)))
	var rider_seat: Marker3D = mount_component.get_rider_seat()
	var seat_position := rider_seat.global_position if rider_seat != null else Vector3.INF
	var seat_distance := player.global_position.distance_to(seat_position) if rider_seat != null else INF
	var dragon_forward := -dragon.global_transform.basis.z
	dragon_forward.y = 0.0
	var dragon_yaw := rad_to_deg(atan2(-dragon_forward.x, -dragon_forward.z)) if dragon_forward.length_squared() > 0.0001 else 0.0
	var player_forward := _player_visual_forward()
	var player_yaw := rad_to_deg(atan2(-player_forward.x, -player_forward.z)) if player_forward.length_squared() > 0.0001 else 0.0
	print("MOUNT_DEBUG state=", MountState.keys()[mount_state],
		" player_global_position=", player.global_position,
		" dragon_global_position=", dragon.global_position,
		" rider_seat_global_position=", seat_position,
		" player_to_rider_seat_distance=", seat_distance,
		" dragon_yaw_deg=", dragon_yaw,
		" player_yaw_deg=", player_yaw,
		" distance=", player.global_position.distance_to(dragon.global_position),
		" facing_dot=", _player_facing_dot_to_dragon(),
		" side=", _active_mount_side,
		" start=", _active_mount_start.get_path() if is_instance_valid(_active_mount_start) else NodePath(""),
		" remaining=", remaining,
		" alignment_error_deg=", angle_error)
	if mount_state == MountState.MOUNTED and seat_distance > 0.02:
		push_error("Mounted player lost RiderSeat binding.")


func _smoothstep01(value: float) -> float:
	var x := clampf(value, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func _interpolate_transform(from: Transform3D, to: Transform3D, weight: float) -> Transform3D:
	var result := from
	result.origin = from.origin.lerp(to.origin, weight)
	result.basis = Basis(from.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), weight))
	return result
