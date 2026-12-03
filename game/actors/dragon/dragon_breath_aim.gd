extends SkeletonModifier3D
## Locomotion owns the body. Neck aiming and the open jaw are applied only
## after AnimationMixer, then published for the physical lava nozzle.

var dragon: CharacterBody3D
var lava: Node3D
var _bones: Array[int] = []
var _mouth_tracks: Dictionary = {}
var _mouth_clip: Animation
var _aim_rotation := Quaternion.IDENTITY
var _initialized := false
var _clock := 0.0
var _release_weight := 0.0
var _release_duration := 0.6
var _last_applied_aim := Quaternion.IDENTITY
var _flight_lead_applied := false

func _ready() -> void:
	for bone_name in ["Neck", "Neck1", "Neck2", "Neck3", "Neck4", "Head"]:
		var index := get_skeleton().find_bone(bone_name)
		if index >= 0:
			_bones.append(index)

func _process_modification_with_delta(delta: float) -> void:
	if dragon == null or lava == null:
		return
	var flight_lead: float = dragon.get_flight_neck_yaw() if not dragon.lava_held else 0.0
	if not dragon.lava_held and _release_weight <= 0.0 and absf(flight_lead) < 0.0001:
		_initialized = false
		_clock = 0.0
		_flight_lead_applied = false
		return
	var skeleton := get_skeleton()
	var animated_head: Basis = skeleton.global_basis.orthonormalized() * skeleton.get_bone_global_pose(lava._head).basis.orthonormalized()
	var animated_aim: Quaternion = (animated_head * lava._head_alignment).get_rotation_quaternion()
	var neutral_aim := animated_aim
	if absf(flight_lead) >= 0.0001:
		neutral_aim = Quaternion(Vector3.UP, flight_lead) * animated_aim
	if dragon.lava_held:
		if _initialized and _release_weight < 1.0:
			# Re-press during recentering starts from the displayed neck pose.
			_aim_rotation = _last_applied_aim
		_release_weight = 1.0
		var direction: Vector3 = dragon.aim_camera.get_target_point() - lava.get_mouth_transform().origin
		if direction.length_squared() < 0.01:
			direction = -dragon.aim_camera.camera.global_basis.z
		direction = direction.normalized()
		var wanted_yaw := atan2(-direction.x, -direction.z)
		var yaw := clampf(angle_difference(dragon.global_rotation.y, wanted_yaw), -deg_to_rad(lava.settings[&"lava_aim_yaw"]), deg_to_rad(lava.settings[&"lava_aim_yaw"]))
		var pitch := clampf(asin(clampf(direction.y, -1.0, 1.0)), -deg_to_rad(lava.settings[&"lava_aim_down"]), deg_to_rad(lava.settings[&"lava_aim_pitch"]))
		var target := (Basis(Vector3.UP, dragon.global_rotation.y + yaw) * Basis(Vector3.RIGHT, pitch)).get_rotation_quaternion()
		if not _initialized:
			_aim_rotation = _last_applied_aim if _flight_lead_applied else animated_aim
			_initialized = true
		var angle := _aim_rotation.angle_to(target)
		var blend := 1.0 - exp(-float(lava.settings[&"lava_aim_response"]) * delta)
		var angular_speed: float = deg_to_rad(lava.settings[&"lava_aim_turn_speed"])
		if angle > 0.0001:
			blend = minf(blend, angular_speed * delta / angle)
		_aim_rotation = _aim_rotation.slerp(target, clampf(blend, 0.0, 1.0))
		_release_duration = maxf(0.45, animated_aim.angle_to(_aim_rotation) / angular_speed)
	else:
		_release_weight = maxf(0.0, _release_weight - delta / _release_duration)
		if _release_weight <= 0.0:
			_initialized = false
			_clock = 0.0
	var world_rotation := skeleton.global_basis.orthonormalized()
	var inverse_world := world_rotation.inverse()
	_last_applied_aim = neutral_aim.slerp(_aim_rotation, _release_weight)
	_flight_lead_applied = absf(flight_lead) >= 0.0001
	var wanted_head: Basis = Basis(_last_applied_aim) * lava._head_alignment.inverse()
	for i in _bones.size():
		var head_world := world_rotation * skeleton.get_bone_global_pose(lava._head).basis.orthonormalized()
		var correction: Quaternion = (wanted_head * head_world.inverse()).get_rotation_quaternion()
		var weight := 0.25
		if i == 0:
			weight = lerpf(0.32, float(lava.settings[&"lava_aim_neck_weight"]), _release_weight)
		elif i == _bones.size() - 1:
			weight = 1.0
		var bone := _bones[i]
		var pose := skeleton.get_bone_global_pose(bone)
		pose.basis = inverse_world * Basis(Quaternion.IDENTITY.slerp(correction, weight)) * world_rotation * pose.basis
		skeleton.set_bone_global_pose(bone, pose)
	if _release_weight > 0.0:
		_apply_mouth_pose(skeleton, delta)
	if dragon.lava_held:
		lava.set_aimed_head_transform(skeleton.global_transform * skeleton.get_bone_global_pose(lava._head))

func _apply_mouth_pose(skeleton: Skeleton3D, delta: float) -> void:
	if _mouth_clip == null:
		_mouth_clip = dragon.animation_player.get_animation(dragon.LAVA_HOLD_ANIMATION)
		for track in _mouth_clip.get_track_count():
			if _mouth_clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
				continue
			var path := _mouth_clip.track_get_path(track)
			if path.get_subname_count() == 0:
				continue
			var bone_name := String(path.get_subname(0))
			if bone_name == "Jaw" or bone_name.begins_with("Tongue"):
				var bone := skeleton.find_bone(bone_name)
				if bone >= 0:
					_mouth_tracks[bone] = track
	_clock += delta
	var sample := fposmod(_clock, _mouth_clip.length * 2.0)
	if sample > _mouth_clip.length:
		sample = _mouth_clip.length * 2.0 - sample
	for bone in _mouth_tracks:
		var open_mouth := _mouth_clip.rotation_track_interpolate(_mouth_tracks[bone], sample)
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(open_mouth, _release_weight))
