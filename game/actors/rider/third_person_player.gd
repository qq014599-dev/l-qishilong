extends CharacterBody3D

signal locomotion_state_changed(state: StringName)
signal action_requested(action: StringName)
signal gesture_started(display_name: String)

const GESTURE_FILES: PackedStringArray = [
	"res://assets/animations/wasd_godot45/Gestures_Pack_Basic/acknowledging.fbx",
	"res://assets/animations/wasd_godot45/Gestures_Pack_Basic/angry gesture.fbx",
	"res://assets/animations/wasd_godot45/Gestures_Pack_Basic/annoyed head shake.fbx",
	"res://assets/animations/wasd_godot45/Gestures_Pack_Basic/being cocky.fbx",
	"res://assets/animations/wasd_godot45/Gestures_Pack_Basic/dismissing gesture.fbx",
	"res://assets/animations/wasd_godot45/Gestures_Pack_Basic/happy hand gesture.fbx",
	"res://assets/animations/wasd_godot45/Gestures_Pack_Basic/hard head nod.fbx",
	"res://assets/animations/wasd_godot45/Gestures_Pack_Basic/head nod yes.fbx",
	"res://assets/animations/wasd_godot45/Gestures_Pack_Basic/lengthy head nod.fbx",
	"res://assets/animations/wasd_godot45/Gestures_Pack_Basic/look away gesture.fbx",
	"res://assets/animations/wasd_godot45/Gestures_Pack_Basic/relieved sigh.fbx",
	"res://assets/animations/wasd_godot45/Gestures_Pack_Basic/sarcastic head nod.fbx",
	"res://assets/animations/wasd_godot45/Gestures_Pack_Basic/shaking head no.fbx",
	"res://assets/animations/wasd_godot45/Gestures_Pack_Basic/thoughtful head shake.fbx",
	"res://assets/animations/wasd_godot45/Gestures_Pack_Basic/weight shift.fbx",
]

const LOCOMOTION_FILES := {
	&"Idle": "res://assets/animations/wasd_godot45/Gestures_Pack_Basic/weight shift.fbx",
	&"Walk": "res://assets/animations/wasd_godot45/Walking.fbx",
	&"Run": "res://assets/animations/wasd_godot45/Standard_Run.fbx",
	&"Jump1": "res://assets/animations/jump_godot45/Jump.fbx",
	&"Jump2": "res://assets/animations/jump_godot45/Jump_run.fbx",
	&"RunningJump": "res://assets/animations/jump_godot45/Running_Jump.fbx",
	&"RunningJumpWall": "res://assets/animations/jump_godot45/Running_Jump_wall.fbx",
	&"HighFall": "res://assets/animations/jump_godot45/Jumping_down.fbx",
	&"Mount": "res://assets/animations/mount_godot45/Climbing.fbx",
}

const AIRBORNE_STATES: Array[StringName] = [&"Jump1", &"Jump2", &"RunningJump", &"RunningJumpWall", &"HighFall"]
const ACTIVE_JUMP_STATES: Array[StringName] = [&"Jump1", &"Jump2", &"RunningJump", &"RunningJumpWall"]
const PLAYER_VISUAL_LAYER := 3
enum AirborneType {
	NONE,
	JUMP,
	FALL,
}

@export_group("Movement")
@export var walk_speed: float = 10.0
@export var run_speed: float = 18.0
@export var ground_acceleration: float = 45.0
@export var air_acceleration: float = 15.0
@export var jump_height: float = 2.2
@export var character_height: float = 1.8
@export var obstacle_probe_distance: float = 1.25
@export var high_fall_trigger_distance: float = 2.5
@export var turn_speed: float = 12.0
@export var model_forward_offset_degrees: float = 180.0

@export_group("Animation")
@export var animation_speed_scale: float = 1.0
@export var gesture_interval: float = 8.0
@export var gesture_interval_variation: float = 2.0
@export var foot_ik_blend_speed: float = 8.0
@export var foot_ik_crouch_weight: float = 0.95

@export_group("Camera")
@export var camera_height: float = 1.6
@export var camera_distance: float = 4.5
@export var shoulder_offset: float = 0.3
@export var first_person_camera_height: float = 1.68
@export var first_person_camera_distance: float = 0.05
@export var mouse_sensitivity: float = 0.0025
@export var min_pitch_degrees: float = -55.0
@export var max_pitch_degrees: float = 30.0

@onready var _mounted_visual_pivot: Node3D = $MountedVisualPivot
@onready var _model_root: Node3D = $MountedVisualPivot/ModelRoot
@onready var _animation_tree: AnimationTree = $AnimationTree
@onready var _camera_rig: Node3D = $CameraRig
@onready var _camera_pivot: Node3D = $CameraRig/CameraPivot
@onready var _camera_shoulder: Node3D = $CameraRig/CameraPivot/CameraShoulder
@onready var _spring_arm: SpringArm3D = $CameraRig/CameraPivot/CameraShoulder/SpringArm3D
@onready var _camera: Camera3D = $CameraRig/CameraPivot/CameraShoulder/SpringArm3D/Camera3D

var _world_gravity: float = 9.8
var _control_enabled := true
var _mount_camera_input_enabled := false
var _first_person := false
var _locomotion_state: StringName = &"Idle"
var _animation_player: AnimationPlayer
var _animation_playback: AnimationNodeStateMachinePlayback
var _animation_ready := false
var _jump_animation_durations: Dictionary = {}
var _jump_animation_phase_ratios: Dictionary = {
	&"Jump1": Vector2(0.30, 0.70),
	&"Jump2": Vector2(0.0, 1.0),
	&"RunningJump": Vector2(0.0, 1.0),
	&"RunningJumpWall": Vector2(0.0, 1.0),
}
var _active_jump_gravity := 0.0
var _active_jump_launch_velocity := 0.0
var _jump_takeoff_pending := false
var _jump_animation_elapsed := 0.0
var _jump_takeoff_delay := 0.0
var _foot_ik_entries: Array[Dictionary] = []
var _gesture_entries: Array[Dictionary] = []
var _gesture_wait_remaining := 1.0
var _gesture_play_remaining := 0.0
var _active_gesture := false
var _last_gesture_index := -1
var _airborne_animation_state: StringName = &"Jump1"
var _airborne_type := AirborneType.NONE
var _was_on_floor := false
var fall_start_y := 0.0
var _fall_animation_triggered := false


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	up_direction = Vector3.UP
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50.0)
	floor_stop_on_slope = true
	floor_constant_speed = false
	_world_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	_configure_player_visual_layers(_model_root)
	_set_first_person(false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	call_deferred("_configure_animation_tree")


func _input(event: InputEvent) -> void:
	# Read mouse motion before a full-screen demo Control can consume it.
	# Mouse buttons and keys remain UI-safe in _unhandled_input.
	if event is InputEventMouseMotion and (_control_enabled or _mount_camera_input_enabled):
		_handle_camera_input(event)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		return
	if not _control_enabled:
		if _mount_camera_input_enabled:
			_handle_camera_input(event)
		return
	if event is InputEventKey and event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_C:
		_set_first_person(not _first_person)
		get_viewport().set_input_as_handled()
		return
	_handle_camera_input(event)


func _handle_camera_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and (
		Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _mount_camera_input_enabled
	):
		var motion := event as InputEventMouseMotion
		_apply_camera_motion(motion.relative)


func _apply_camera_motion(relative_motion: Vector2) -> void:
	_camera_rig.rotate_y(-relative_motion.x * mouse_sensitivity)
	_camera_pivot.rotation.x = clampf(
		_camera_pivot.rotation.x - relative_motion.y * mouse_sensitivity,
		deg_to_rad(min_pitch_degrees),
		deg_to_rad(max_pitch_degrees)
	)


func set_mount_camera_input_enabled(enabled: bool) -> void:
	_mount_camera_input_enabled = enabled
	set_process_input(_control_enabled or _mount_camera_input_enabled)
	set_process_unhandled_input(_control_enabled or _mount_camera_input_enabled)


func _physics_process(delta: float) -> void:
	var input_vector := Vector2.ZERO
	if _control_enabled:
		input_vector = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")

	var move_direction := _camera_relative_direction(input_vector)
	var is_running := _control_enabled and Input.is_action_pressed("sprint")
	var target_speed := run_speed if is_running else walk_speed
	var target_velocity := move_direction * target_speed
	var acceleration := ground_acceleration if is_on_floor() else air_acceleration
	velocity.x = move_toward(velocity.x, target_velocity.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, target_velocity.z, acceleration * delta)

	var grounded_before_move := is_on_floor()
	if grounded_before_move:
		if _jump_takeoff_pending:
			_jump_animation_elapsed += delta
			# The anticipation pose belongs to the FBX. Keep CharacterBody3D fixed
			# until the clip reaches its authored takeoff marker.
			velocity.x = 0.0
			velocity.z = 0.0
			var jump_timeline_position := _jump_animation_elapsed
			if _animation_playback != null:
				if _animation_playback.get_current_node() != _airborne_animation_state:
					jump_timeline_position = 0.0
				else:
					jump_timeline_position = _animation_playback.get_current_play_position()
			_jump_animation_elapsed = jump_timeline_position
			if jump_timeline_position + delta + 0.0001 >= _jump_takeoff_delay:
				_jump_takeoff_pending = false
				velocity.y = _active_jump_launch_velocity
			else:
				velocity.y = -0.5
		elif _control_enabled and Input.is_action_just_pressed("jump"):
			var jump_state: StringName
			if move_direction.length_squared() <= 0.001:
				jump_state = &"Jump1"
			elif is_running:
				jump_state = &"RunningJumpWall" if _has_low_obstacle_ahead(move_direction) else &"RunningJump"
			else:
				jump_state = &"Jump2"
			_start_jump(jump_state)
		else:
			velocity.y = -0.5
	else:
		var gravity := _active_jump_gravity if _airborne_type == AirborneType.JUMP else _world_gravity
		velocity.y -= gravity * delta

	if move_direction.length_squared() > 0.001:
		var facing_angle := atan2(-move_direction.x, -move_direction.z)
		facing_angle += deg_to_rad(model_forward_offset_degrees)
		var turn_weight := 1.0 - exp(-turn_speed * delta)
		_model_root.rotation.y = lerp_angle(_model_root.rotation.y, facing_angle, turn_weight)

	# World movement belongs only to CharacterBody3D, never to an animation track.
	move_and_slide()
	_update_airborne_state()
	_update_locomotion_animation(is_running)
	_update_idle_gestures(delta)


func _process(delta: float) -> void:
	_update_foot_ik(delta)


func set_control_enabled(enabled: bool) -> void:
	_control_enabled = enabled
	set_process_input(_control_enabled or _mount_camera_input_enabled)
	set_process_unhandled_input(_control_enabled or _mount_camera_input_enabled)
	if not enabled:
		velocity.x = 0.0
		velocity.z = 0.0


func get_follow_camera() -> Camera3D:
	return _camera


func is_animation_ready() -> bool:
	return _animation_ready and _animation_playback != null


func play_mount_animation() -> bool:
	if not is_animation_ready() or not _animation_player.has_animation(&"locomotion/mount"):
		return false
	_active_gesture = false
	_gesture_play_remaining = 0.0
	_locomotion_state = &"Mount"
	_update_animation_time_scale(&"Mount")
	_animation_playback.travel(&"Mount")
	return true


func get_mount_animation_duration() -> float:
	if _animation_player == null or not _animation_player.has_animation(&"locomotion/mount"):
		return 0.0
	return _animation_player.get_animation(&"locomotion/mount").length


func get_mount_animation_position() -> float:
	if _animation_playback == null or _animation_playback.get_current_node() != &"Mount":
		return 0.0
	return _animation_playback.get_current_play_position()


func play_mount_approach_walk() -> void:
	if not is_animation_ready() or _locomotion_state == &"Walk":
		return
	_active_gesture = false
	_gesture_play_remaining = 0.0
	_locomotion_state = &"Walk"
	_update_animation_time_scale(&"Walk")
	_animation_playback.travel(&"Walk")


func play_mount_alignment_idle() -> void:
	if not is_animation_ready() or _locomotion_state == &"Idle":
		return
	_locomotion_state = &"Idle"
	_update_animation_time_scale(&"Idle")
	_animation_playback.travel(&"Idle")


func is_first_person() -> bool:
	return _first_person


func set_first_person(enabled: bool) -> void:
	_set_first_person(enabled)


func get_model_root() -> Node3D:
	return _model_root


func get_mounted_visual_pivot() -> Node3D:
	return _mounted_visual_pivot


func apply_mounted_visual_transform(local_position_offset: Vector3, local_pivot_basis: Basis) -> void:
	_mounted_visual_pivot.position = Vector3(0.0, 0.9, 0.0) + local_position_offset
	_mounted_visual_pivot.basis = local_pivot_basis.orthonormalized()


func clear_mounted_visual_transform() -> void:
	_mounted_visual_pivot.position = Vector3(0.0, 0.9, 0.0)
	_mounted_visual_pivot.rotation = Vector3.ZERO


func resume_on_foot_animation() -> void:
	clear_mounted_visual_transform()
	if not is_animation_ready():
		return
	_locomotion_state = &"Idle"
	_update_animation_time_scale(&"Idle")
	_animation_playback.travel(&"Idle")


func _set_first_person(enabled: bool) -> void:
	_first_person = enabled
	if _first_person:
		_camera_rig.position.y = first_person_camera_height
		_camera_shoulder.position.x = 0.0
		_spring_arm.spring_length = first_person_camera_distance
		_camera.near = 0.03
		_camera.set_cull_mask_value(PLAYER_VISUAL_LAYER, false)
	else:
		_camera_rig.position.y = camera_height
		_camera_shoulder.position.x = shoulder_offset
		_spring_arm.spring_length = camera_distance
		_camera.near = 0.08
		_camera.set_cull_mask_value(PLAYER_VISUAL_LAYER, true)


func _configure_player_visual_layers(node: Node) -> void:
	if node is GeometryInstance3D:
		var geometry := node as GeometryInstance3D
		geometry.set_layer_mask_value(1, false)
		geometry.set_layer_mask_value(PLAYER_VISUAL_LAYER, true)
	for child in node.get_children():
		_configure_player_visual_layers(child)


func get_locomotion_source(state: StringName) -> String:
	return String(LOCOMOTION_FILES.get(state, "内置动作"))


func request_action(action: StringName) -> void:
	action_requested.emit(action)


func get_tuning_values() -> Dictionary:
	return {
		"walk_speed": walk_speed,
		"run_speed": run_speed,
		"animation_speed": animation_speed_scale,
		"jump_height": jump_height,
		"gesture_interval": gesture_interval,
	}


func apply_tuning_value(key: StringName, value: float) -> void:
	match key:
		&"walk_speed":
			walk_speed = value
		&"run_speed":
			run_speed = value
		&"animation_speed":
			animation_speed_scale = value
			if _animation_ready:
				_update_animation_time_scale(_locomotion_state)
		&"jump_height":
			jump_height = value
		&"gesture_interval":
			gesture_interval = value
			if not _active_gesture:
				_schedule_next_gesture()


func reset_tuning_defaults() -> void:
	walk_speed = 10.0
	run_speed = 18.0
	animation_speed_scale = 1.0
	jump_height = 2.2
	gesture_interval = 8.0
	if _animation_ready:
		_update_animation_time_scale(_locomotion_state)
	_schedule_next_gesture()


func _start_jump(state: StringName) -> void:
	var animation_duration := float(_jump_animation_durations.get(state, 0.0))
	if animation_duration <= 0.0:
		push_warning("ThirdPersonPlayer: missing original duration for jump state %s." % state)
		return
	var phase_ratios: Vector2 = _jump_animation_phase_ratios.get(state, Vector2(0.0, 1.0))
	var takeoff_ratio := clampf(phase_ratios.x, 0.0, 0.99)
	var landing_ratio := clampf(phase_ratios.y, takeoff_ratio + 0.01, 1.0)
	var airborne_duration := animation_duration * (landing_ratio - takeoff_ratio)
	var time_to_peak := maxf(airborne_duration * 0.5, 0.01)
	_active_jump_gravity = 2.0 * jump_height / (time_to_peak * time_to_peak)
	_active_jump_launch_velocity = _active_jump_gravity * time_to_peak
	_jump_animation_elapsed = 0.0
	_jump_takeoff_delay = animation_duration * takeoff_ratio
	_jump_takeoff_pending = _jump_takeoff_delay > 0.0001
	if _jump_takeoff_pending:
		velocity = Vector3.ZERO
	else:
		velocity.y = _active_jump_launch_velocity
	_airborne_animation_state = state
	_airborne_type = AirborneType.JUMP
	_fall_animation_triggered = false
	_active_gesture = false
	_gesture_play_remaining = 0.0

func _has_low_obstacle_ahead(move_direction: Vector3) -> bool:
	if move_direction.length_squared() <= 0.001:
		return false
	var direction := move_direction.normalized() * obstacle_probe_distance
	var space_state := get_world_3d().direct_space_state
	var low_origin := global_position + Vector3.UP * (character_height * 0.2)
	var half_height_origin := global_position + Vector3.UP * (character_height * 0.55)
	var low_query := PhysicsRayQueryParameters3D.create(low_origin, low_origin + direction, collision_mask)
	low_query.exclude = [get_rid()]
	var high_query := PhysicsRayQueryParameters3D.create(half_height_origin, half_height_origin + direction, collision_mask)
	high_query.exclude = [get_rid()]
	return not space_state.intersect_ray(low_query).is_empty() and space_state.intersect_ray(high_query).is_empty()


func _update_airborne_state() -> void:
	var grounded_now := is_on_floor()
	if grounded_now:
		if _jump_takeoff_pending:
			_was_on_floor = true
			return
		_airborne_type = AirborneType.NONE
		_active_jump_gravity = 0.0
		_active_jump_launch_velocity = 0.0
		_jump_animation_elapsed = 0.0
		_jump_takeoff_delay = 0.0
		_fall_animation_triggered = false
		_was_on_floor = true
		return

	if _was_on_floor:
		if _airborne_type != AirborneType.JUMP:
			_airborne_type = AirborneType.FALL
			fall_start_y = global_position.y
			_fall_animation_triggered = false
			# Keep the last grounded locomotion pose for a short step-off.
			# HighFall is reserved for a measured natural fall only.
			_airborne_animation_state = _locomotion_state

	if _airborne_type == AirborneType.FALL:
		var fall_distance := fall_start_y - global_position.y
		if not _fall_animation_triggered and velocity.y < 0.0 and fall_distance >= high_fall_trigger_distance:
			_fall_animation_triggered = true
			_airborne_animation_state = &"HighFall"

	_was_on_floor = false


func _camera_relative_direction(input_vector: Vector2) -> Vector3:
	if input_vector.length_squared() <= 0.001:
		return Vector3.ZERO
	var camera_forward := -_camera.global_transform.basis.z
	var camera_right := _camera.global_transform.basis.x
	camera_forward.y = 0.0
	camera_right.y = 0.0
	return (camera_right.normalized() * input_vector.x + camera_forward.normalized() * -input_vector.y).normalized()


func _update_locomotion_animation(is_running: bool) -> void:
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	var next_state: StringName = &"Idle"
	if _jump_takeoff_pending:
		next_state = _airborne_animation_state
	elif not is_on_floor():
		next_state = _airborne_animation_state
	elif horizontal_speed > 0.15:
		next_state = &"Run" if is_running else &"Walk"
	_update_animation_time_scale(next_state)

	if _active_gesture and next_state == &"Idle":
		return
	if _active_gesture:
		_active_gesture = false
		_gesture_play_remaining = 0.0
	if next_state == _locomotion_state:
		return
	_locomotion_state = next_state
	if _animation_playback != null:
		_animation_playback.travel(_locomotion_state)
	if _locomotion_state != &"Idle":
		_schedule_next_gesture()
	locomotion_state_changed.emit(_locomotion_state)


func _update_idle_gestures(delta: float) -> void:
	if not _animation_ready or _gesture_entries.is_empty():
		return
	var truly_idle := is_on_floor() and Vector2(velocity.x, velocity.z).length() <= 0.15 and _locomotion_state == &"Idle"
	if not truly_idle:
		return
	if _active_gesture:
		_gesture_play_remaining -= delta
		if _gesture_play_remaining <= 0.0:
			_active_gesture = false
			_animation_playback.travel(&"Idle")
			_schedule_next_gesture()
		return
	_gesture_wait_remaining -= delta
	if _gesture_wait_remaining <= 0.0:
		_play_random_gesture()


func _play_random_gesture() -> void:
	if _gesture_entries.is_empty():
		return
	var index := randi_range(0, _gesture_entries.size() - 1)
	if _gesture_entries.size() > 1 and index == _last_gesture_index:
		index = (index + 1) % _gesture_entries.size()
	_last_gesture_index = index
	var entry := _gesture_entries[index]
	_active_gesture = true
	_gesture_play_remaining = float(entry["length"])
	_animation_playback.travel(entry["state"])
	gesture_started.emit(entry["display"])


func _schedule_next_gesture() -> void:
	_gesture_wait_remaining = maxf(0.5, gesture_interval + randf_range(-gesture_interval_variation, gesture_interval_variation))


func _configure_animation_tree() -> void:
	_animation_player = _find_animation_player(_model_root)
	if _animation_player == null:
		push_warning("ThirdPersonPlayer: imported model has no AnimationPlayer.")
		return
	var available := _animation_player.get_animation_list()
	var fallback := _first_usable_animation(available)
	var clips := {}
	if fallback != &"":
		clips[&"Idle"] = _find_animation(available, PackedStringArray(["idle", "stand"]), fallback)
		clips[&"Walk"] = _find_animation(available, PackedStringArray(["walk"]), fallback)
		clips[&"Run"] = _find_animation(available, PackedStringArray(["run", "sprint"]), fallback)
		clips[&"Jump"] = _find_animation(available, PackedStringArray(["jump"]), fallback)
	_animation_tree.root_motion_track = NodePath()
	var external_locomotion := _load_and_retarget_locomotion()
	for state: StringName in external_locomotion:
		clips[state] = external_locomotion[state]
	_make_clips_in_place(clips)
	_set_locomotion_loop_modes(clips)

	var gesture_clips := _load_and_retarget_gestures()
	if gesture_clips.has(&"DefaultIdle"):
		clips[&"Idle"] = gesture_clips[&"DefaultIdle"]
	if not clips.has(&"Idle"):
		push_warning("ThirdPersonPlayer: external WASD animation files have no usable clips.")
		return
	for required_state in [&"Walk", &"Run"]:
		if not clips.has(required_state):
			clips[required_state] = clips[&"Idle"]

	var all_states := clips.duplicate()
	for entry in _gesture_entries:
		all_states[entry["state"]] = entry["clip"]
	_jump_animation_durations.clear()
	for state: StringName in ACTIVE_JUMP_STATES:
		if clips.has(state):
			var jump_animation := _animation_player.get_animation(clips[state])
			if jump_animation != null:
				_jump_animation_durations[state] = jump_animation.length

	var state_machine := AnimationNodeStateMachine.new()
	var state_index := 0
	for state: StringName in all_states:
		var animation_node := AnimationNodeAnimation.new()
		animation_node.animation = all_states[state]
		state_machine.add_node(state, animation_node, Vector2((state_index % 6) * 220.0, (state_index / 6) * 140.0))
		state_index += 1
	for from_state: StringName in all_states:
		for to_state: StringName in all_states:
			if from_state == to_state:
				continue
			var transition := AnimationNodeStateMachineTransition.new()
			var from_jump := from_state in AIRBORNE_STATES
			var to_jump := to_state in AIRBORNE_STATES
			if from_jump and not to_jump:
				transition.xfade_time = 0.10
			elif to_state == &"Mount":
				transition.xfade_time = 0.05
			elif from_state == &"Idle" and to_state == &"Jump1":
				transition.xfade_time = 0.04
			elif from_state == &"Walk" and to_state == &"Jump2":
				transition.xfade_time = 0.04
			elif from_state == &"Run" and to_state == &"RunningJump":
				transition.xfade_time = 0.03
			elif to_state in ACTIVE_JUMP_STATES:
				transition.xfade_time = 0.04
			elif from_jump or to_jump:
				transition.xfade_time = 0.06
			elif from_state in [&"Idle", &"Walk"] and to_state in [&"Idle", &"Walk"]:
				transition.xfade_time = 0.45
			else:
				transition.xfade_time = 0.18
			state_machine.add_transition(from_state, to_state, transition)

	var blend_tree := AnimationNodeBlendTree.new()
	blend_tree.add_node(&"StateMachine", state_machine, Vector2(0.0, 0.0))
	blend_tree.add_node(&"TimeScale", AnimationNodeTimeScale.new(), Vector2(300.0, 0.0))
	blend_tree.connect_node(&"TimeScale", 0, &"StateMachine")
	blend_tree.connect_node(&"output", 0, &"TimeScale")

	_animation_tree.anim_player = _animation_tree.get_path_to(_animation_player)
	_animation_tree.tree_root = blend_tree
	_animation_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	_animation_tree.active = true
	_animation_playback = _animation_tree.get("parameters/StateMachine/playback")
	_animation_tree.set("parameters/TimeScale/scale", 1.0)
	if _animation_playback != null:
		_animation_playback.start(&"Idle")
	_animation_ready = true
	_setup_foot_ik()
	_schedule_next_gesture()


func _update_animation_time_scale(state: StringName) -> void:
	if not _animation_ready:
		return
	# Jump, fall, idle and gestures always retain their original FBX timing.
	# The user-facing animation speed tuning applies only to ground locomotion.
	var time_scale := animation_speed_scale if state in [&"Walk", &"Run"] else 1.0
	_animation_tree.set("parameters/TimeScale/scale", time_scale)


func _load_and_retarget_locomotion() -> Dictionary:
	var result := {}
	var library := AnimationLibrary.new()
	var target_skeleton_prefix := _find_target_skeleton_track_prefix()
	if target_skeleton_prefix.is_empty():
		push_warning("ThirdPersonPlayer: cannot retarget external locomotion animations.")
		return result

	for state: StringName in LOCOMOTION_FILES:
		var file_path: String = LOCOMOTION_FILES[state]
		var packed := load(file_path) as PackedScene
		if packed == null:
			continue
		var source_root := packed.instantiate()
		var source_player := _find_animation_player(source_root)
		if source_player == null:
			source_root.free()
			continue
		var source_name := _first_usable_animation(source_player.get_animation_list())
		var source_animation := source_player.get_animation(source_name)
		if source_animation == null:
			source_root.free()
			continue
		var animation := source_animation.duplicate(true) as Animation
		_retarget_animation(animation, target_skeleton_prefix)
		if state == &"Mount":
			var source_skeleton := _find_skeleton(source_root)
			var target_skeleton := _find_skeleton(_model_root)
			if source_skeleton != null and target_skeleton != null:
				_correct_retarget_rest_rotations(animation, source_skeleton, target_skeleton)
				_normalize_mount_hips_position(animation, source_skeleton, target_skeleton)
		source_root.free()
		# Climbing keeps its authored local Hips translation. CharacterBody3D
		# remains at MountStart while the visual animation climbs onto the dragon.
		if state != &"Mount":
			_make_animation_in_place(animation)
		animation.loop_mode = Animation.LOOP_LINEAR if state in [&"Idle", &"Walk", &"Run"] else Animation.LOOP_NONE
		var clip_name := StringName(String(state).to_lower())
		library.add_animation(clip_name, animation)
		result[state] = StringName("locomotion/" + String(clip_name))

	if _animation_player.has_animation_library(&"locomotion"):
		_animation_player.remove_animation_library(&"locomotion")
	_animation_player.add_animation_library(&"locomotion", library)
	return result


func _load_and_retarget_gestures() -> Dictionary:
	var result := {}
	var library := AnimationLibrary.new()
	var target_skeleton_prefix := _find_target_skeleton_track_prefix()
	if target_skeleton_prefix.is_empty():
		push_warning("ThirdPersonPlayer: cannot find target Skeleton3D animation path.")
		return result

	for file_path in GESTURE_FILES:
		var packed := load(file_path) as PackedScene
		if packed == null:
			continue
		var source_root := packed.instantiate()
		var source_player := _find_animation_player(source_root)
		if source_player == null:
			source_root.free()
			continue
		var source_name := _first_usable_animation(source_player.get_animation_list())
		var source_animation := source_player.get_animation(source_name)
		if source_animation == null:
			source_root.free()
			continue
		var animation := source_animation.duplicate(true) as Animation
		source_root.free()
		_retarget_animation(animation, target_skeleton_prefix)
		_make_animation_in_place(animation)

		var display_name := file_path.get_file().get_basename().capitalize()
		var safe_name := file_path.get_file().get_basename().to_lower().replace(" ", "_")
		var library_name := StringName(safe_name)
		var full_name := StringName("gestures/" + safe_name)
		if safe_name == "weight_shift":
			animation.loop_mode = Animation.LOOP_LINEAR
			result[&"DefaultIdle"] = full_name
		else:
			animation.loop_mode = Animation.LOOP_NONE
			var state_name := StringName("Gesture_%02d" % _gesture_entries.size())
			_gesture_entries.append({
				"state": state_name,
				"clip": full_name,
				"length": animation.length,
				"display": display_name,
			})
		library.add_animation(library_name, animation)

	if _animation_player.has_animation_library(&"gestures"):
		_animation_player.remove_animation_library(&"gestures")
	_animation_player.add_animation_library(&"gestures", library)
	return result


func _find_target_skeleton_track_prefix() -> String:
	for animation_name in _animation_player.get_animation_list():
		var animation := _animation_player.get_animation(animation_name)
		for track_index in animation.get_track_count():
			var text := String(animation.track_get_path(track_index))
			var colon := text.rfind(":")
			if colon >= 0 and text.substr(colon + 1).to_lower().contains("hips"):
				return text.substr(0, colon)
	var target_skeleton := _find_skeleton(_model_root)
	if target_skeleton != null:
		var animation_root := _animation_player.get_node_or_null(_animation_player.root_node)
		if animation_root != null:
			return String(animation_root.get_path_to(target_skeleton))
	return ""


func _retarget_animation(animation: Animation, target_skeleton_prefix: String) -> void:
	_sanitize_humanoid_animation_tracks(animation)
	for track_index in animation.get_track_count():
		var text := String(animation.track_get_path(track_index))
		var colon := text.rfind(":")
		if colon < 0:
			continue
		var bone_name := text.substr(colon + 1)
		animation.track_set_path(track_index, NodePath(target_skeleton_prefix + ":" + bone_name))


func _sanitize_humanoid_animation_tracks(animation: Animation) -> void:
	# Imported humanoid clips should drive articulated bones with rotation.
	# Keep translation only for True Root and Hips/Pelvis; CharacterBody3D owns
	# world movement, and per-limb translations amplify retarget scale errors.
	for track_index in range(animation.get_track_count() - 1, -1, -1):
		var track_type := animation.track_get_type(track_index)
		var track_path := animation.track_get_path(track_index)
		if track_type == Animation.TYPE_SCALE_3D:
			animation.remove_track(track_index)
		elif track_type == Animation.TYPE_POSITION_3D:
			if not _is_true_root_translation_track(track_path) and not _is_hips_translation_track(track_path):
				animation.remove_track(track_index)


func _correct_retarget_rest_rotations(animation: Animation, source: Skeleton3D, target: Skeleton3D) -> void:
	# Convert pose deltas between source and target bone-local rest spaces. Most
	# Climbing bones match exactly; this corrects its 55-degree Hips rest offset
	# without replacing the authored foot, hand or body rotations.
	for track_index in animation.get_track_count():
		if animation.track_get_type(track_index) != Animation.TYPE_ROTATION_3D:
			continue
		var path_text := String(animation.track_get_path(track_index))
		var colon := path_text.rfind(":")
		if colon < 0:
			continue
		var normalized_name := _normalized_bone_name(path_text.substr(colon + 1))
		var source_index := _find_bone_by_normalized_name(source, normalized_name)
		var target_index := _find_bone_by_normalized_name(target, normalized_name)
		if source_index < 0 or target_index < 0:
			continue
		var source_rest := source.get_bone_rest(source_index).basis.get_rotation_quaternion().normalized()
		var target_rest := target.get_bone_rest(target_index).basis.get_rotation_quaternion().normalized()
		var rest_map := (target_rest.inverse() * source_rest).normalized()
		if rad_to_deg(rest_map.get_angle()) < 0.01:
			continue
		for key_index in animation.track_get_key_count(track_index):
			var source_pose := animation.track_get_key_value(track_index, key_index) as Quaternion
			var target_pose := (rest_map * source_pose * rest_map.inverse()).normalized()
			animation.track_set_key_value(track_index, key_index, target_pose)


func _normalize_mount_hips_position(animation: Animation, source: Skeleton3D, target: Skeleton3D) -> void:
	var source_index := _find_bone_by_normalized_name(source, "hips")
	var target_index := _find_bone_by_normalized_name(target, "hips")
	if source_index < 0 or target_index < 0:
		return
	var target_origin := target.get_bone_rest(target_index).origin
	for track_index in animation.get_track_count():
		if animation.track_get_type(track_index) != Animation.TYPE_POSITION_3D:
			continue
		if not _is_hips_translation_track(animation.track_get_path(track_index)):
			continue
		var key_count := animation.track_get_key_count(track_index)
		if key_count == 0:
			continue
		var source_first := animation.track_get_key_value(track_index, 0) as Vector3
		for key_index in key_count:
			var source_value := animation.track_get_key_value(track_index, key_index) as Vector3
			animation.track_set_key_value(track_index, key_index, target_origin + (source_value - source_first))


func _make_clips_in_place(clips: Dictionary) -> void:
	var processed := {}
	for state: StringName in clips:
		var animation_name: StringName = clips[state]
		if processed.has(animation_name):
			continue
		processed[animation_name] = true
		var animation := _animation_player.get_animation(animation_name)
		if animation != null:
			_make_animation_in_place(animation)


func _make_animation_in_place(animation: Animation) -> void:
	for track_index in animation.get_track_count():
		if animation.track_get_type(track_index) != Animation.TYPE_POSITION_3D:
			continue
		var track_path := animation.track_get_path(track_index)
		var is_true_root := _is_true_root_translation_track(track_path)
		var is_hips := _is_hips_translation_track(track_path)
		if not is_true_root and not is_hips:
			continue
		var key_count := animation.track_get_key_count(track_index)
		if key_count == 0:
			continue
		var origin := animation.track_get_key_value(track_index, 0) as Vector3
		for key_index in key_count:
			var value := animation.track_get_key_value(track_index, key_index) as Vector3
			animation.track_set_key_value(
				track_index,
				key_index,
				origin if is_true_root else Vector3(origin.x, value.y, origin.z)
			)


func _is_true_root_translation_track(path: NodePath) -> bool:
	var text := String(path)
	var colon_index := text.rfind(":")
	if colon_index >= 0:
		var bone_name := _normalized_bone_name(text.substr(colon_index + 1))
		return bone_name in ["root", "rootbone"]
	var leaf := text.get_slice(":", 0).get_file().to_lower()
	return leaf in ["player", "characterbody3d", "modelroot", "armature", "skeleton3d"]


func _is_hips_translation_track(path: NodePath) -> bool:
	var text := String(path)
	var colon_index := text.rfind(":")
	if colon_index < 0:
		return false
	var bone_name := _normalized_bone_name(text.substr(colon_index + 1))
	return bone_name in ["hips", "pelvis"]


func _normalized_bone_name(bone_name: String) -> String:
	var normalized := bone_name.to_lower()
	for prefix in ["mixamorig_", "mixamorig:", "mixamorig"]:
		if normalized.begins_with(prefix):
			normalized = normalized.trim_prefix(prefix)
	return normalized.replace("_", "").replace(" ", "")


func _setup_foot_ik() -> void:
	if not _foot_ik_entries.is_empty():
		return
	var skeleton := _find_skeleton(_model_root)
	if skeleton == null:
		push_warning("ThirdPersonPlayer: cannot create Foot IK without a Skeleton3D.")
		return
	var target_container := Node3D.new()
	target_container.name = "FootIKTargets"
	add_child(target_container)
	var chains := [
		{"side": "Left", "root": "leftupleg", "tip": "leftfoot"},
		{"side": "Right", "root": "rightupleg", "tip": "rightfoot"},
	]
	for chain in chains:
		var root_bone := _find_bone_by_normalized_name(skeleton, String(chain["root"]))
		var tip_bone := _find_bone_by_normalized_name(skeleton, String(chain["tip"]))
		if root_bone < 0 or tip_bone < 0:
			push_warning("ThirdPersonPlayer: missing %s leg bones for Foot IK." % chain["side"])
			continue
		var target := Node3D.new()
		target.name = "%sFootTarget" % chain["side"]
		target_container.add_child(target)
		var foot_world := skeleton.global_transform * skeleton.get_bone_global_pose(tip_bone).origin
		target.global_position = foot_world
		var ground_hit := _foot_ground_hit(foot_world)
		var sole_offset := 0.0
		if not ground_hit.is_empty():
			sole_offset = foot_world.y - (ground_hit["position"] as Vector3).y
		var ik := SkeletonIK3D.new()
		ik.name = "%sFootIK" % chain["side"]
		# Configure the chain before parenting. SkeletonIK3D rebuilds its chain
		# immediately when these properties change while inside a Skeleton3D.
		ik.set_root_bone(skeleton.get_bone_name(root_bone))
		ik.set_tip_bone(skeleton.get_bone_name(tip_bone))
		skeleton.add_child(ik)
		ik.set_target_node(ik.get_path_to(target))
		ik.set_override_tip_basis(false)
		ik.set_interpolation(0.0)
		ik.start(false)
		_foot_ik_entries.append({
			"ik": ik,
			"target": target,
			"skeleton": skeleton,
			"tip_bone": tip_bone,
			"sole_offset": sole_offset,
		})


func _update_foot_ik(_delta: float) -> void:
	if _foot_ik_entries.is_empty():
		return
	# A jump state begins before CharacterBody3D leaves the floor so the FBX can
	# play its authored anticipation. Do not mistake that grounded interval for a
	# crouch state: enabling leg-chain IK here twists the feet before takeoff.
	# Jump/Fall clips own their complete leg and ankle rotations from frame zero.
	for entry in _foot_ik_entries:
		var ik := entry["ik"] as SkeletonIK3D
		# Ground locomotion clips already contain valid ankle/toe rotations and
		# matching source/target rest axes. Keep generic IK off here; a dedicated
		# non-jump crouch state may opt into it separately in the future.
		ik.set_interpolation(0.0)


func _foot_ground_hit(foot_world: Vector3) -> Dictionary:
	if not is_inside_tree():
		return {}
	var query := PhysicsRayQueryParameters3D.create(
		foot_world + Vector3.UP * 0.45,
		foot_world + Vector3.DOWN * 0.75,
		collision_mask
	)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query)


func _find_bone_by_normalized_name(skeleton: Skeleton3D, normalized_name: String) -> int:
	for bone_index in skeleton.get_bone_count():
		if _normalized_bone_name(skeleton.get_bone_name(bone_index)) == normalized_name:
			return bone_index
	return -1


func _set_locomotion_loop_modes(clips: Dictionary) -> void:
	for state: StringName in clips:
		var animation := _animation_player.get_animation(clips[state])
		if animation != null:
			animation.loop_mode = Animation.LOOP_LINEAR if state in [&"Idle", &"Walk", &"Run"] else Animation.LOOP_NONE


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var result := _find_animation_player(child)
		if result != null:
			return result
	return null


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _first_usable_animation(available: PackedStringArray) -> StringName:
	for animation_name in available:
		if String(animation_name).to_lower() != "reset":
			return StringName(animation_name)
	return &""


func _find_animation(available: PackedStringArray, aliases: PackedStringArray, fallback: StringName) -> StringName:
	for animation_name in available:
		if _name_matches_any(StringName(animation_name), aliases):
			return StringName(animation_name)
	return fallback


func _name_matches_any(animation_name: StringName, aliases: PackedStringArray) -> bool:
	var normalized := String(animation_name).to_lower()
	for alias in aliases:
		if normalized.contains(String(alias).to_lower()):
			return true
	return false
