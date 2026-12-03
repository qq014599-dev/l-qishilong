extends StaticBody3D
## Cave inspection uses thin wing volumes and tapered tail segments sampled
## from the displayed skeleton after animation and custom proportions.

const SHAPE = preload("res://game/actors/dragon/dragon_shape.gd")
var skeleton: Skeleton3D
var _tail: Array[CollisionShape3D] = []
var _wings: Array[Dictionary] = []
var _capsules: Array[Dictionary] = []
var _pending := false
var _enabled := false


func _ready() -> void:
	for i in 10:
		var capsule := CapsuleShape3D.new()
		capsule.radius = maxf(0.12, 1.64 * pow(1.0 - float(i) / 10.3, 1.18))
		_tail.append(_add_shape("Tail%02d" % (i + 1), capsule))
	for side in ["L-", "R-"]:
		var wrist: String = side + "Hand"
		var rays := [side + "Finger22", side + "Finger32", side + "Finger42", side + "Elbow03"]
		for i in range(rays.size() - 1):
			_add_wing(side, [wrist, rays[i], rays[i + 1]])
		_add_wing(side, [wrist, rays[-1], "Spine1"])
		_add_wing(side, ["Spine1", rays[-1], "Tail01"])
		_add_capsule(side, side + "UpperArm", side + "Forearm", 0.81)
		_add_capsule(side, side + "Forearm", wrist, 0.61)
		for i in range(2, 5):
			var digit: String = side + "Finger%d" % i
			_add_capsule(side, wrist, digit, 0.42)
			_add_capsule(side, digit, digit + "1", 0.32)
			_add_capsule(side, digit + "1", digit + "2", 0.22)
	skeleton.skeleton_updated.connect(_queue_sync)


func set_inspection_enabled(enabled: bool) -> void:
	_enabled = enabled
	collision_layer = 1 if enabled else 0
	if enabled:
		_queue_sync()


func _add_wing(side: String, bones: Array) -> void:
	_wings.append({"node": _add_shape(side + "WingMembrane", null), "bones": bones})


func _add_capsule(side: String, from: String, to: String, radius: float) -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = radius
	_capsules.append({"node": _add_shape(side + "WingSpar", shape), "from": from, "to": to})


func _add_shape(label: String, shape: Shape3D) -> CollisionShape3D:
	var entry := CollisionShape3D.new()
	entry.name = label
	entry.shape = shape
	add_child(entry, true)
	return entry


func _queue_sync() -> void:
	if not _enabled or _pending or not skeleton.is_inside_tree():
		return
	_pending = true
	var bones := {}
	for link in _capsules:
		bones[link.from] = _joint(link.from)
		bones[link.to] = _joint(link.to)
	for panel in _wings:
		for bone in panel.bones:
			if not bones.has("edge_" + bone):
				bones["edge_" + bone] = _wing_edge(bone)
	# Panel tips use the same extensions beyond the last bone as the mesh.
	_sync_shapes.call_deferred(bones, _tail_points())


func _wing_edge(bone: String) -> Vector3:
	var tip := _joint(bone)
	if bone.contains("Finger") and bone.length() == 10:
		var digit := bone.substr(8, 1).to_int()
		if digit >= 2 and digit <= 4:
			var middle := _joint(bone.left(-1) + "1")
			var scale_factor: float = skeleton.get_bone_global_pose(skeleton.find_bone(bone)).basis.get_scale().x
			tip += (tip - middle).normalized() * [5.8, 5.12, 3.96][digit - 2] * scale_factor
	return tip


func _tail_points() -> PackedVector3Array:
	var tail := PackedVector3Array([_joint("Tail01")])
	for bone in SHAPE.TAIL:
		tail.append(_joint(bone))
	var tip := tail[-1] + (tail[-1] - tail[-2]).normalized() * 5.88
	tail.append(tip)
	return tail


func _joint(bone_name: String) -> Vector3:
	return to_local(skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone(bone_name)).origin))


func _sync_shapes(bones: Dictionary, tail: PackedVector3Array) -> void:
	_pending = false
	if not _enabled or not is_inside_tree():
		return
	for i in _tail.size():
		_fit_capsule(_tail[i], tail[i], tail[i + 1])
	for link in _capsules:
		_fit_capsule(link.node, bones[link.from], bones[link.to])
	for panel in _wings:
		var a: Vector3 = bones["edge_" + panel.bones[0]]
		var b: Vector3 = bones["edge_" + panel.bones[1]]
		var c: Vector3 = bones["edge_" + panel.bones[2]]
		var normal := (b - a).cross(c - a).normalized() * 0.18
		var center := (a + b + c) / 3.0
		var node: CollisionShape3D = panel.node
		node.disabled = normal.is_zero_approx()
		if not node.disabled:
			node.position = center
			var points := PackedVector3Array([
				a - center + normal, b - center + normal, c - center + normal,
				a - center - normal, b - center - normal, c - center - normal,
			])
			var hull := node.shape as ConvexPolygonShape3D
			if hull == null:
				hull = ConvexPolygonShape3D.new()
				hull.points = points
				node.shape = hull
			else:
				hull.points = points


func _fit_capsule(entry: CollisionShape3D, a: Vector3, b: Vector3) -> void:
	var length := a.distance_to(b)
	if length < 0.001:
		return
	entry.position = (a + b) * 0.5
	entry.quaternion = Quaternion(Vector3.UP, (b - a) / length)
	entry.shape.height = length + entry.shape.radius * 2.0
