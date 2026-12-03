extends SubViewportContainer

const SHAPE = preload("res://game/actors/dragon/dragon_shape.gd")
const MODEL = preload("res://assets/dragons/embercrown.glb")
const CAVE = preload("res://game/world/dragon_cave.gd")
const KNIGHT = preload("res://game/actors/rider/player.tscn")
const SCULPT = preload("res://game/ui/dragon_sculpt_overlay.gd")
const APPENDAGES = preload("res://game/actors/dragon/dragon_appendage_collision.gd")
# Display name, imported animation, frozen time, camera target height and distance.
const PHOTO_POSES := [
	["静立凝视", &"WD_C_Idle", 1.2, 6.5, 69.0],
	["展翼滑翔", &"WD_C_Glide_Forward", 0.4, 7.0, 71.0],
	["侧首回望", &"WD_C_Idle_02_Look", 1.5, 6.5, 60.0],
	["振翼腾空", &"WD_IP_TakeOff", 1.8, 17.0, 75.0],
	["俯身低吼", &"WD_C_Attack_FireBreath", 1.88, 5.0, 59.0],
	["伏地休憩", &"WD_C_Sleep", 1.7, 3.0, 52.0],
]
const HANDLES := {
	&"snout": ["L-Nostril", Vector3.ZERO, "吻部"],
	&"skull": ["Head", Vector3(24, 50, 5), "头宽"],
	&"neck": ["Neck2", Vector3.ZERO, "脖子"],
	&"wings": ["R-Finger21", Vector3.ZERO, "翅膀"],
	&"tail": ["Tail08", Vector3.ZERO, "尾巴"],
}
const HANDLE_OFFSET := {
	&"snout": Vector2(-34, 25), &"skull": Vector2(8, -31),
	&"neck": Vector2(10, 26), &"wings": Vector2(-20, -25), &"tail": Vector2(30, 18),
}

signal proportion_dragged(key: StringName, value: float)
signal feature_dragged(key: StringName, value: Variant)

var model_scene: PackedScene = MODEL
var _stage: SubViewport
var _cave: Node3D
var _knight: CharacterBody3D
var _overlay: Control
var _camera: Camera3D
var _skeleton: Skeleton3D
var _animation: AnimationPlayer
var _shape: SkeletonModifier3D
var _sculpt: Control
var _appendages: StaticBody3D
var _points: Dictionary = {}
var _chips: Dictionary = {}
var _anchors: Dictionary = {}
var _drag_key: StringName
var _drag_value := 1.0
var _drag_axis := Vector2.RIGHT
var _orbiting := false
var _head_view := false
var _photo_pose := 0
var _photo_mode := false
var _yaw := -1.22
var _pitch := 0.25
var _zoom := 1.0


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_stage = SubViewport.new()
	_stage.own_world_3d = true
	_stage.msaa_3d = Viewport.MSAA_4X
	_stage.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_stage)
	_cave = CAVE.new()
	_stage.add_child(_cave)
	_camera = Camera3D.new()
	_camera.fov = 43
	_camera.far = 280
	_stage.add_child(_camera)
	_camera.current = true
	var model_root := Node3D.new()
	model_root.rotation.y = PI
	model_root.scale = Vector3.ONE * 0.04
	_stage.add_child(model_root)
	var model := model_scene.instantiate()
	model_root.add_child(model)
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	_animation = model.find_children("*", "AnimationPlayer", true, false)[0]
	_shape = SHAPE.new()
	_skeleton.add_child(_shape)
	_skeleton.skeleton_updated.connect(_sample_points)
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.gui_input.connect(_on_preview_input)
	_overlay.draw.connect(_draw_guides)
	add_child(_overlay)
	_sculpt = SCULPT.new()
	_sculpt.camera = _camera
	_sculpt.skeleton = _skeleton
	_sculpt.shape = _shape
	_sculpt.meshes = model.find_children("*", "MeshInstance3D", true, false)
	_sculpt.feature_changed.connect(func(key: StringName, value: Variant): feature_dragged.emit(key, value))
	_sculpt.hide()
	_overlay.add_child(_sculpt)
	_overlay.mouse_exited.connect(func(): _sculpt._has_pointer = false)
	for key in HANDLES:
		var label := Label.new()
		label.text = "↔  " + HANDLES[key][2]
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_color_override("font_color", Color("#ffe5c7"))
		label.add_theme_font_size_override("font_size", 14)
		var chip := StyleBoxFlat.new()
		chip.bg_color = Color("#19232c")
		chip.border_color = Color("#a46f49")
		chip.set_border_width_all(1)
		chip.set_corner_radius_all(5)
		chip.content_margin_left = 9
		chip.content_margin_right = 9
		chip.content_margin_top = 4
		chip.content_margin_bottom = 4
		label.add_theme_stylebox_override("normal", chip)
		_overlay.add_child(label)
		_chips[key] = label
	set_photo_pose(0)
	_add_dragon_collision()
	_appendages = APPENDAGES.new()
	_appendages.name = "DragonAppendages"
	_appendages.collision_layer = 0
	_appendages.skeleton = _skeleton
	_cave.add_child(_appendages)


func set_observing(observing: bool) -> void:
	set_process(not observing)
	_overlay.visible = not observing
	_orbiting = false
	_drag_key = &""
	_appendages.set_inspection_enabled(observing)
	if observing:
		_sculpt.set_sculpting(false)
		set_photo_pose(0)
		_animation.play()
		if not is_instance_valid(_knight):
			_knight = KNIGHT.instantiate()
			_knight.name = "CaveKnight"
			_knight.position = CAVE.SPAWN
			_knight.walk_speed = 5.4
			_knight.run_speed = 9.2
			_knight.camera_distance = 3.6
			_knight.max_pitch_degrees = 65.0
			_cave.add_child(_knight)
			var toward := CAVE.SPAWN_FACING - CAVE.SPAWN
			_knight.get_node("CameraRig").rotation.y = atan2(-toward.x, -toward.z)
			_knight.get_node("CameraRig/CameraPivot").rotation.x = atan2(toward.y, Vector2(toward.x, toward.z).length())
			_knight.get_follow_camera().far = 280.0
		_knight.show()
		_knight.process_mode = Node.PROCESS_MODE_INHERIT
		_knight.get_follow_camera().make_current()
	else:
		if is_instance_valid(_knight):
			_knight.velocity = Vector3.ZERO
			_knight.hide()
			_knight.process_mode = Node.PROCESS_MODE_DISABLED
		set_photo_pose(0)
		focus_head(false)
		_camera.make_current()


func _propagate_input_event(_event: InputEvent) -> bool:
	# Forward walking input once from the workshop so editing keeps its GUI events.
	return false


func send_walking_input(event: InputEvent) -> void:
	_stage.push_input(event, true)


func _add_dragon_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "DragonBody"
	_cave.add_child(body)
	for bone_name in ["Spine2", "Spine1", "Pelvis"]:
		var bone := _skeleton.find_bone(bone_name)
		var position_3d := _skeleton.to_global(_skeleton.get_bone_global_pose(bone).origin)
		var shape := CapsuleShape3D.new()
		shape.radius = 1.9
		shape.height = 5.1
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.position = position_3d
		body.add_child(collision)
	for side in ["L-", "R-"]:
		var lower_leg := _skeleton.find_bone(side + "HorseLink")
		var foot := _skeleton.find_bone(side + "Foot")
		var top := _skeleton.to_global(_skeleton.get_bone_global_pose(lower_leg).origin)
		var bottom := _skeleton.to_global(_skeleton.get_bone_global_pose(foot).origin)
		var shape := CapsuleShape3D.new()
		shape.radius = 0.62
		shape.height = top.distance_to(bottom) + shape.radius * 2.0
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.position = (top + bottom) * 0.5
		collision.quaternion = Quaternion(Vector3.UP, (top - bottom).normalized())
		body.add_child(collision)


func set_proportions(values: Dictionary) -> void:
	_shape.set_proportions(values)

func set_features(values: Dictionary) -> void:
	_shape.set_features(values)


func set_photo_pose(index: int) -> void:
	var pose: Array = PHOTO_POSES[index]
	_photo_pose = index
	_animation.play(pose[1])
	_animation.seek(pose[2], true)
	_animation.pause()
	_sample_points()


func set_photo_mode(enabled: bool) -> void:
	_photo_mode = enabled
	_drag_key = &""
	_orbiting = false
	_anchors.clear()
	for label in _chips.values():
		label.hide()
	_overlay.queue_redraw()


func focus_head(enabled: bool) -> void:
	_head_view = enabled
	_sculpt.set_sculpting(enabled)
	if enabled:
		_sculpt.sample()
	_yaw = -0.96 if enabled else -1.22
	_pitch = 0.15 if enabled else 0.25
	_zoom = 1.0


func _process(_delta: float) -> void:
	var pose: Array = PHOTO_POSES[_photo_pose]
	var focus := Vector3(0, pose[3], 0)
	var distance: float = pose[4]
	if _head_view and _points.has(&"snout"):
		focus = (_points[&"snout"] + _points[&"skull"]) * 0.5
		focus.y += 2.5
		distance = 20.5
	distance *= maxf(1.0, 1.28 * size.y / maxf(1.0, size.x)) * _zoom
	distance = minf(distance, 78.0)
	var direction := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), -cos(_yaw) * cos(_pitch))
	_camera.position = focus + direction * distance
	_camera.look_at(focus)
	_camera.h_offset = 0.0 if _head_view or _photo_mode else -distance * 0.12
	if _head_view:
		_sculpt.update_projection()
	if not _points.is_empty():
		var left_side := direction.x < 0
		_points[&"wings"] = _points[&"left_tip"] if left_side else _points[&"right_tip"]
		_points[&"wing_root"] = _points[&"left_root"] if left_side else _points[&"right_root"]
	_anchors.clear()
	for key in _chips:
		var label: Label = _chips[key]
		label.hide()
		if not _points.has(key) or _head_view or _photo_mode:
			continue
		var point: Vector3 = _points[key]
		if _camera.is_position_behind(point):
			continue
		var anchor := _camera.unproject_position(point)
		if not Rect2(Vector2(8, 8), size - Vector2(16, 16)).has_point(anchor):
			continue
		_anchors[key] = anchor
		var label_size := label.get_combined_minimum_size()
		label.position = (anchor + HANDLE_OFFSET[key] - label_size * 0.5).clamp(
			Vector2(5, 5), size - label_size - Vector2(5, 5))
		label.modulate = Color("#ffc98f") if _drag_key == key else Color.WHITE
		label.show()
	_overlay.queue_redraw()


func _sample_points() -> void:
	if not _skeleton.is_inside_tree():
		return
	for key in HANDLES:
		var landmark: Array = HANDLES[key]
		var bone := _skeleton.find_bone(landmark[0])
		var point_key: StringName = &"right_tip" if key == &"wings" else key
		_points[point_key] = _skeleton.to_global(_skeleton.get_bone_global_pose(bone) * landmark[1])
	_points[&"neck_root"] = _skeleton.to_global(_skeleton.get_bone_global_pose(_skeleton.find_bone("Neck")).origin)
	_points[&"tail_root"] = _skeleton.to_global(_skeleton.get_bone_global_pose(_skeleton.find_bone("Tail01")).origin)
	_points[&"left_root"] = _skeleton.to_global(_skeleton.get_bone_global_pose(_skeleton.find_bone("L-Clavicle")).origin)
	_points[&"right_root"] = _skeleton.to_global(_skeleton.get_bone_global_pose(_skeleton.find_bone("R-Clavicle")).origin)
	_points[&"left_tip"] = _skeleton.to_global(_skeleton.get_bone_global_pose(_skeleton.find_bone("L-Finger21")).origin)


func _draw_guides() -> void:
	for key in _anchors:
		var label: Label = _chips[key]
		var anchor: Vector2 = _anchors[key]
		_overlay.draw_line(anchor, label.position + label.size * 0.5, Color("#c28f66"), 1.0, true)
		_overlay.draw_circle(anchor, 5.0, Color("#211e1c"), true, -1.0, true)
		_overlay.draw_arc(anchor, 5.0, 0, TAU, 20, Color("#f5bb8b"), 1.25, true)


func _on_preview_input(event: InputEvent) -> void:
	if _head_view and _sculpt.handle_input(event):
		return
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom = clampf(_zoom * (0.89 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.12), 0.48, 1.2)
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			for key in _anchors:
				var chip: Label = _chips[key]
				if chip.get_rect().grow(2).has_point(event.position) or event.position.distance_to(_anchors[key]) < 12.0:
					_start_drag(key)
					return
			_orbiting = true
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_drag_key = &""
			_orbiting = false
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_orbiting = event.pressed
	elif event is InputEventMouseMotion:
		if _drag_key != &"" and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			var bounds: Array = SHAPE.FIELDS[_drag_key]
			_drag_value = clampf(_drag_value + _drag_axis.dot(event.relative) * 0.003, bounds[1], bounds[2])
			proportion_dragged.emit(_drag_key, _drag_value)
		elif _orbiting and event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
			_yaw -= event.relative.x * 0.009
			_pitch = clampf(_pitch + event.relative.y * 0.008, -0.015, 0.43)


func _start_drag(key: StringName) -> void:
	_drag_key = key
	_drag_value = _shape.proportions[key]
	var origin: StringName = {&"snout": &"skull", &"neck": &"neck_root",
		&"wings": &"wing_root", &"tail": &"tail_root"}.get(key, &"")
	_drag_axis = Vector2.RIGHT
	if origin != &"":
		var projected: Vector2 = _anchors[key] - _camera.unproject_position(_points[origin])
		if projected.length_squared() > 25.0:
			_drag_axis = projected.normalized()
