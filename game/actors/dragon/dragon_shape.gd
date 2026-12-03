extends SkeletonModifier3D
## Adds proportions to the animated rig without modifying shared rests or clips.

const FIELDS := {
	&"snout": ["吻部长度", 0.85, 1.18],
	&"skull": ["头部宽度", 0.82, 1.22],
	&"neck": ["脖子长度", 0.80, 1.25],
	&"wings": ["翅膀大小", 0.85, 1.22],
	&"tail": ["尾巴长度", 0.80, 1.25],
}
const NECK := ["Neck1", "Neck2", "Neck3", "Neck4", "Head", "NeckFat"]
const TAIL := ["Tail02", "Tail03", "Tail04", "Tail05", "Tail06", "Tail07", "Tail08", "Tail09", "Tail10"]
const FACE := {
	&"FaceChin": Vector3(15, -25, 107),
	&"FaceBridge": Vector3(20, 15, 95),
	&"FaceCheek": Vector3(34, -17, 26),
	&"FaceCrown": Vector3(30, 25, 23),
}
const HORNS := [&"HornL", &"HornR"]
const HORN_POINTS := 7
const FACE_LIMIT := 0.32
const HORN_LIMIT := 155.0

var proportions: Dictionary = {}
var _chains: Dictionary = {}
var _wing_roots: Array[int] = []
var _head := -1
var _tracks_head := false
var _head_owner: Node3D
var _final_head := Transform3D.IDENTITY
var _has_final_head := false
var features: Dictionary = {}
var _feature_joints: Dictionary = {}
var _head_rest_basis := Basis.IDENTITY


static func sanitize(values: Dictionary) -> Dictionary:
	var result := {}
	for key in FIELDS:
		var value: Variant = values.get(key, 1.0)
		if not (value is float or value is int) or not is_finite(float(value)):
			value = 1.0
		result[key] = clampf(float(value), FIELDS[key][1], FIELDS[key][2])
	return result


static func sanitize_features(values: Dictionary) -> Dictionary:
	var result := {}
	for key in FACE:
		var size_delta: Variant = values.get(key)
		if size_delta is Vector3 and size_delta.is_finite() and not size_delta.is_zero_approx():
			result[key] = size_delta.clampf(-FACE_LIMIT, FACE_LIMIT)
	for key in HORNS:
		var curve: Variant = values.get(key)
		if curve is PackedVector3Array and curve.size() == HORN_POINTS:
			var clean := PackedVector3Array([Vector3.ZERO])
			for i in range(1, HORN_POINTS):
				var offset: Vector3 = curve[i]
				clean.append(offset.limit_length(HORN_LIMIT) if offset.is_finite() else Vector3.ZERO)
			result[key] = clean
	return result


func _ready() -> void:
	var skeleton := get_skeleton()
	_head = skeleton.find_bone("Head")
	_head_rest_basis = skeleton.get_bone_global_rest(_head).basis.orthonormalized()
	for key in FACE:
		_feature_joints[key] = skeleton.find_bone(key)
	for side in HORNS:
		for i in HORN_POINTS:
			var name := StringName("%s%d" % [side, i])
			_feature_joints[name] = skeleton.find_bone(name)
	_chains[&"neck"] = _find_bones(skeleton, NECK)
	_chains[&"tail"] = _find_bones(skeleton, TAIL)
	_wing_roots = _find_bones(skeleton, ["L-Clavicle", "R-Clavicle"])
	skeleton.skeleton_updated.connect(_record_head)
	set_proportions({})


func _find_bones(skeleton: Skeleton3D, names: Array) -> Array[int]:
	var indices: Array[int] = []
	for bone_name in names:
		var bone := skeleton.find_bone(bone_name)
		if bone >= 0:
			indices.append(bone)
	return indices


func set_proportions(values: Dictionary) -> void:
	proportions = sanitize(values)
	_tracks_head = _head >= 0 and not is_equal_approx(proportions[&"neck"], 1.0)
	_has_final_head = false
	_update_modifier()


func set_features(values: Dictionary) -> void:
	features = sanitize_features(values)
	_update_modifier()


func _update_modifier() -> void:
	active = not features.is_empty() or proportions.values().any(func(value: float) -> bool: return not is_equal_approx(value, 1.0))
	get_skeleton().force_update_all_bone_transforms()


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	for key in _chains:
		var ratio: float = proportions[key]
		if not is_equal_approx(ratio, 1.0):
			for bone in _chains[key]:
				skeleton.set_bone_pose_position(bone, skeleton.get_bone_pose_position(bone) * ratio)
	for bone in _wing_roots:
		skeleton.set_bone_pose_scale(bone, skeleton.get_bone_pose_scale(bone) * float(proportions[&"wings"]))
	for key in FACE:
		_scale_face(skeleton, key)
	for side in HORNS:
		var curve: PackedVector3Array = features.get(side, PackedVector3Array())
		if curve.size() == HORN_POINTS:
			for i in range(1, HORN_POINTS):
				_offset_joint(skeleton, StringName("%s%d" % [side, i]), curve[i])
			_orient_horn(skeleton, side, curve)


func _scale_face(skeleton: Skeleton3D, key: StringName) -> void:
	var joint: int = _feature_joints[key]
	if joint < 0:
		return
	var delta: Vector3 = features.get(key, Vector3.ZERO)
	var scale := Vector3.ONE + delta
	scale.x *= float(proportions[&"skull"])
	if key in [&"FaceBridge", &"FaceChin"]:
		scale.z *= float(proportions[&"snout"])
	skeleton.set_bone_pose_scale(joint, skeleton.get_bone_pose_scale(joint) * scale)


func _orient_horn(skeleton: Skeleton3D, side: StringName, curve: PackedVector3Array) -> void:
	for i in range(1, HORN_POINTS):
		var bone: int = _feature_joints[StringName("%s%d" % [side, i])]
		var previous: int = _feature_joints[StringName("%s%d" % [side, i - 1])]
		var next: int = _feature_joints[StringName("%s%d" % [side, mini(i + 1, HORN_POINTS - 1)])]
		if mini(bone, mini(previous, next)) < 0:
			return
		var before := skeleton.get_bone_rest(next).origin - skeleton.get_bone_rest(previous).origin
		var after := before + _head_rest_basis.inverse() * (curve[mini(i + 1, HORN_POINTS - 1)] - curve[i - 1])
		if not before.is_zero_approx() and not after.is_zero_approx():
			var bend := Quaternion(before.normalized(), after.normalized())
			skeleton.set_bone_pose_rotation(bone, bend * skeleton.get_bone_pose_rotation(bone))


func _offset_joint(skeleton: Skeleton3D, key: StringName, offset: Vector3) -> void:
	var bone: int = _feature_joints[key]
	if bone >= 0 and not offset.is_zero_approx():
		var parent := skeleton.get_bone_parent(bone)
		var local := skeleton.get_bone_global_rest(parent).basis.inverse() * offset
		skeleton.set_bone_pose_position(bone, skeleton.get_bone_pose_position(bone) + local)


func track_head_for(dragon: Node3D) -> void:
	_head_owner = dragon


func get_display_head(fallback: Transform3D) -> Transform3D:
	return _head_owner.global_transform * _final_head if _has_final_head else fallback


func _record_head() -> void:
	if _tracks_head and is_instance_valid(_head_owner) and _head_owner.is_inside_tree():
		var skeleton := get_skeleton()
		if skeleton.is_inside_tree():
			_final_head = _head_owner.global_transform.affine_inverse() * skeleton.global_transform * skeleton.get_bone_global_pose(_head)
			_has_final_head = true
