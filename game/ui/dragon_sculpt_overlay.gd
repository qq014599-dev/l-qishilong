extends Control
## The camera defines the drag plane. Local sculpt controls resize about fixed pivots.

const SHAPE = preload("res://game/actors/dragon/dragon_shape.gd")
const GLOW = preload("res://game/ui/dragon_sculpt_glow.gdshader")
const HORN_GUIDE := Color(0.92, 0.28, 0.20, 0.69)
const HORN_STROKE := Color("#ffd9ba")

signal feature_changed(key: StringName, value: Variant)

var camera: Camera3D
var skeleton: Skeleton3D
var shape: SkeletonModifier3D
var meshes: Array[Node]
var _glow := ShaderMaterial.new()
var face_points := {}
var horn_guides := {}
var _head := -1
var _head_rest: Transform3D
var _face_points_3d := {}
var _horn_points_3d := {}
var _head_frame := Transform3D.IDENTITY
var _side := 1.0
var _selected_horn: StringName
var _drag_face: StringName
var _pointer := Vector2.ZERO
var _has_pointer := false
var _stroke := PackedVector2Array()
var _drag_size := Vector3.ZERO
var _drag_frame := Transform3D.IDENTITY
var _drag_point := Vector3.ZERO
var _drag_direction := Vector3.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_head = skeleton.find_bone("Head")
	_head_rest = skeleton.get_bone_global_rest(_head)
	skeleton.skeleton_updated.connect(sample)
	_glow.shader = GLOW


func set_sculpting(enabled: bool) -> void:
	reset_tool()
	visible = enabled
	for mesh in meshes:
		mesh.material_overlay = _glow if enabled else null


func reset_tool() -> void:
	_selected_horn = &""
	_drag_face = &""
	_has_pointer = false
	_stroke.clear()
	_glow.set_shader_parameter("visibility", 0.0)
	queue_redraw()


func sample() -> void:
	if not skeleton.is_inside_tree():
		return
	_head_frame = skeleton.global_transform * skeleton.get_bone_global_pose(_head) * Transform3D(_head_rest.basis.inverse(), Vector3.ZERO)
	for key in SHAPE.FACE:
		var bone := skeleton.find_bone(key)
		if bone >= 0:
			var offset: Vector3 = SHAPE.FACE[key]
			offset.x *= _side
			var parent := skeleton.get_bone_parent(bone)
			var local := skeleton.get_bone_global_rest(parent).affine_inverse() * (_head_rest.origin + offset)
			_face_points_3d[key] = skeleton.to_global(skeleton.get_bone_global_pose(parent) * local)
	for side in SHAPE.HORNS:
		var guide := PackedVector3Array()
		for i in SHAPE.HORN_POINTS:
			var bone := skeleton.find_bone("%s%d" % [side, i])
			if bone >= 0:
				guide.append(skeleton.to_global(skeleton.get_bone_global_pose(bone).origin))
		if guide.size() == SHAPE.HORN_POINTS:
			_horn_points_3d[side] = guide


func update_projection() -> void:
	var local_side := _head_frame.affine_inverse() * camera.global_position
	var sign_now := 1.0 if local_side.x >= 0.0 else -1.0
	if sign_now != _side:
		_side = sign_now
		sample()
	face_points.clear()
	horn_guides.clear()
	for key in _face_points_3d:
		var point: Vector3 = _face_points_3d[key]
		if not camera.is_position_behind(point):
			face_points[key] = camera.unproject_position(point)
	for side in _horn_points_3d:
		var guide := PackedVector2Array()
		for point in _horn_points_3d[side]:
			guide.append(camera.unproject_position(point))
		horn_guides[side] = guide
	_update_glow()
	queue_redraw()


func _update_glow() -> void:
	_glow.set_shader_parameter("visibility", 0.0)
	if not _has_pointer:
		return
	var key := _drag_face if _drag_face != &"" else _pick(_pointer)
	var center: Vector3
	var radius := 2.65
	if _face_points_3d.has(key):
		center = _face_points_3d[key]
	elif _horn_points_3d.has(key):
		var line: PackedVector2Array = horn_guides[key]
		var nearest := 0
		for i in range(1, line.size()):
			if _pointer.distance_squared_to(line[i]) < _pointer.distance_squared_to(line[nearest]):
				nearest = i
		center = _horn_points_3d[key][nearest]
		radius = 1.65
	else:
		return
	var pixels := camera.get_viewport().get_visible_rect().size
	_glow.set_shader_parameter("brush_uv", _pointer / pixels)
	_glow.set_shader_parameter("viewport_pixels", pixels)
	_glow.set_shader_parameter("surface_center", center)
	_glow.set_shader_parameter("surface_radius", radius)
	_glow.set_shader_parameter("visibility", 0.70)


func handle_input(event: InputEvent) -> bool:
	if not visible:
		return false
	if event is InputEventMouseMotion:
		_has_pointer = true
		_pointer = event.position
		if not _stroke.is_empty() and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			if _stroke[-1].distance_to(_pointer) > 3.0:
				_stroke.append(_pointer)
			return true
		if _drag_face != &"" and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_drag_region(event)
			return true
	elif event is InputEventMouseButton:
		_pointer = event.position
		_has_pointer = true
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and _selected_horn != &"":
			reset_tool()
			return true
		if event.button_index != MOUSE_BUTTON_LEFT:
			return not _stroke.is_empty()
		if not event.pressed:
			if not _stroke.is_empty():
				if _stroke[-1].distance_to(_pointer) > 0.5:
					_stroke.append(_pointer)
				_finish_stroke()
				return true
			if _drag_face != &"":
				_drag_face = &""
				return true
		elif _selected_horn != &"":
			_stroke = PackedVector2Array([horn_guides[_selected_horn][0]])
			if _stroke[0].distance_to(event.position) > 3.0:
				_stroke.append(event.position)
			return true
		else:
			var key := _pick(event.position)
			if SHAPE.FACE.has(key):
				_drag_face = key
				_drag_size = shape.features.get(key, Vector3.ZERO)
				_drag_frame = _head_frame.affine_inverse()
				_drag_point = _face_points_3d[key]
				_drag_direction = -camera.global_basis.z
				return true
			if key in SHAPE.HORNS:
				_selected_horn = key
				return true
	return false


func _drag_region(event: InputEventMouseMotion) -> void:
	var before := _plane_point(event.position - event.relative, _drag_point, _drag_direction)
	var after := _plane_point(event.position, _drag_point, _drag_direction)
	var delta := after - before
	if event.shift_pressed:
		delta = _drag_direction * (-event.relative.y * camera.global_position.distance_to(_drag_point) * 0.0012)
	var lower := _drag_face in [&"FaceChin", &"FaceCheek"]
	var outward := Vector3(_side, -1.0 if lower else 1.0, 1.0)
	var relative_size := (_drag_frame.basis * delta) * outward / Vector3(29.0, 35.0, 47.0)
	_drag_size = (_drag_size + relative_size).clampf(-SHAPE.FACE_LIMIT, SHAPE.FACE_LIMIT)
	feature_changed.emit(_drag_face, _drag_size)


func _finish_stroke() -> void:
	var side := _selected_horn
	var authored: PackedVector3Array = _horn_points_3d[side]
	if _stroke.size() < 3:
		_stroke.clear()
		return
	var stroke := _smooth_path(_stroke)
	_stroke.clear()
	var length := stroke.get_baked_length()
	if length < 36.0:
		return
	var local_from_world := _head_frame.affine_inverse()
	var offsets := PackedVector3Array([Vector3.ZERO])
	var previous: PackedVector3Array = shape.features.get(side, PackedVector3Array())
	var distances := PackedFloat32Array([0.0])
	for i in range(1, authored.size()):
		distances.append(distances[-1] + authored[i - 1].distance_to(authored[i]))
	if is_zero_approx(distances[-1]):
		return
	for i in range(1, SHAPE.HORN_POINTS):
		var t := distances[i] / distances[-1]
		# Each joint keeps its camera-space depth while reaching the drawn path.
		var desired := _plane_point(stroke.sample_baked(length * t), authored[i], -camera.global_basis.z)
		var baseline := previous[i] if previous.size() == SHAPE.HORN_POINTS else Vector3.ZERO
		offsets.append((baseline + local_from_world.basis * (desired - authored[i])).limit_length(SHAPE.HORN_LIMIT))
	feature_changed.emit(side, offsets)


func _draw() -> void:
	var side := _selected_horn if _selected_horn != &"" else (_pick(_pointer) if _has_pointer else &"")
	if not horn_guides.has(side):
		return
	var guide: PackedVector2Array = horn_guides[side]
	var points := _smooth_path(guide).get_baked_points()
	if points.size() > 1:
		draw_polyline(points, Color(HORN_GUIDE, 0.23), 5.0, true)
		draw_polyline(points, HORN_GUIDE, 1.55, true)
	if _selected_horn != &"":
		draw_arc(guide[0], 6.0, 0, TAU, 24, Color(HORN_STROKE, 0.86), 1.25, true)
	if _stroke.size() > 1:
		var sketch := _stroke.duplicate()
		if sketch[-1].distance_to(_pointer) > 0.5:
			sketch.append(_pointer)
		var trail := _smooth_path(sketch).get_baked_points()
		if trail.size() > 1:
			draw_polyline(trail, Color(HORN_GUIDE, 0.24), 10.0, true)
			draw_polyline(trail, Color(HORN_GUIDE, 0.70), 4.0, true)
			draw_polyline(trail, HORN_STROKE, 1.9, true)


func _smooth_path(path: PackedVector2Array) -> Curve2D:
	var curve := Curve2D.new()
	curve.bake_interval = 2.0
	for i in path.size():
		var point := path[i]
		var before := path[maxi(0, i - 1)]
		var after := path[mini(path.size() - 1, i + 1)]
		var tangent := (after - before).normalized()
		curve.add_point(point, -tangent * point.distance_to(before) / 3.0,
			tangent * point.distance_to(after) / 3.0)
	return curve


func _plane_point(screen: Vector2, point: Vector3, normal: Vector3) -> Vector3:
	var result: Variant = Plane(normal, point).intersects_ray(camera.project_ray_origin(screen), camera.project_ray_normal(screen))
	return result if result is Vector3 else point


func _pick(at: Vector2) -> StringName:
	var nearest := 58.0
	var chosen: StringName
	for key in face_points:
		var distance := at.distance_to(face_points[key])
		if distance < nearest:
			nearest = distance
			chosen = key
	for key in horn_guides:
		var line: PackedVector2Array = horn_guides[key]
		for i in range(1, line.size() - 1):
			var distance := at.distance_to(Geometry2D.get_closest_point_to_segment(at, line[i], line[i + 1]))
			if distance < minf(nearest, 19.0):
				nearest = distance
				chosen = key
	return chosen
