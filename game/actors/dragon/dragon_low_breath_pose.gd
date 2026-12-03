extends SkeletonModifier3D
## Runs AFTER ordinary aim. Low posture alone extends and rotates the neck chain.
## The original emitter receives the resulting real head/nozzle transform.
var controller: Node
var dragon: CharacterBody3D
var lava: Node3D
var pose_weight := 0.0
var bones: Array[int] = []

func _ready() -> void:
	for name in ["Neck","Neck1","Neck2","Neck3","Neck4","Head"]:
		var bone := get_skeleton().find_bone(name)
		if bone>=0:
			bones.append(bone)

func _process_modification_with_delta(delta: float) -> void:
	if controller==null or bones.size()<3:
		return
	var desired: float = controller.amount if controller.enabled and dragon.lava_held else 0.0
	pose_weight = lerpf(pose_weight,desired,1.0-exp(-float(controller.settings[&"low_response"])*delta))
	if pose_weight<0.0005 and desired==0.0:
		pose_weight = 0.0
		return
	var skeleton := get_skeleton()
	var world := skeleton.global_transform
	var inverse := world.affine_inverse()
	var points := PackedVector3Array()
	var lengths := PackedFloat32Array()
	var reach := 0.0
	for bone in bones:
		points.append(world*skeleton.get_bone_global_pose(bone).origin)
	for i in range(points.size()-1):
		var length := points[i].distance_to(points[i+1])
		lengths.append(length)
		reach += length
	if reach<0.01:
		return
	var head := world*skeleton.get_bone_global_pose(bones.back())
	var stretch := lerpf(1.0,float(controller.settings[&"low_stretch"]),pose_weight)
	for i in lengths.size():
		lengths[i] *= stretch
	reach *= stretch
	var old_aim: Basis = head.basis.orthonormalized()*lava._head_alignment
	var forward: Vector3 = -old_aim.z
	forward.y = 0.0
	if forward.length_squared()<0.0001:
		forward = -dragon.global_basis.z
	forward = forward.normalized()
	var yaw := atan2(-forward.x,-forward.z)
	var level_aim := Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,deg_to_rad(controller.settings[&"low_pitch"]))
	var aim := Basis(old_aim.get_rotation_quaternion().slerp(level_aim.get_rotation_quaternion(),pose_weight))
	var offset: Vector3 = aim*lava.get_mouth_offset()
	var target_y: float = controller.ground_height+float(controller.settings[&"low_clearance"])-offset.y
	target_y = maxf(target_y,head.origin.y-float(controller.settings[&"low_max_drop"])*dragon.dragon_size_multiplier)
	# The neck cannot reach the ground from a high flight position. Keep the
	# target inside the explicitly configured reach; never move the body.
	target_y = maxf(target_y,points[0].y-reach*0.97)
	var vertical := target_y-points[0].y
	var max_horizontal := sqrt(maxf(0.0,pow(reach*0.985,2)-vertical*vertical))
	var horizontal := Vector3(head.origin.x-points[0].x,0,head.origin.z-points[0].z).length()
	horizontal += float(controller.settings[&"low_extension"])*dragon.dragon_size_multiplier
	horizontal = minf(horizontal,max_horizontal)
	var low_target := points[0]+forward*horizontal
	low_target.y = target_y
	var target := head.origin.lerp(low_target,pose_weight)
	var root_point := points[0]
	# SkeletonModifier3D receives this frame's original animated pose, and Godot
	# restores it after the modifier stack. Scale the current offsets once, not
	# last frame's result. Keep the root anchored and the skull at original scale.
	for i in range(1,bones.size()):
		var bone := bones[i]
		skeleton.set_bone_pose_position(bone,skeleton.get_bone_pose_position(bone)*stretch)
	for i in bones.size():
		points[i] = world*skeleton.get_bone_global_pose(bones[i]).origin
	# FABRIK distributes the bend while preserving these configured link lengths.
	for iteration in 12:
		points[points.size()-1] = target
		for i in range(points.size()-2,-1,-1):
			points[i] = points[i+1]+(points[i]-points[i+1]).normalized()*lengths[i]
		points[0] = root_point
		for i in range(points.size()-1):
			points[i+1] = points[i]+(points[i+1]-points[i]).normalized()*lengths[i]
		if points[points.size()-1].distance_squared_to(target)<0.00001:
			break
	for i in range(bones.size()-1):
		var pose := skeleton.get_bone_global_pose(bones[i])
		var current := world*pose
		var child := world*skeleton.get_bone_global_pose(bones[i+1]).origin
		var before := child-current.origin
		var after := points[i+1]-current.origin
		if before.length_squared()>0.00001 and after.length_squared()>0.00001:
			var correction := Quaternion(before.normalized(),after.normalized())
			current.basis = Basis(correction)*current.basis
			var solved := inverse*current
			# Apply orientation without moving this joint a second time.
			pose.basis = solved.basis
			skeleton.set_bone_global_pose(bones[i],pose)
	var head_pose := skeleton.get_bone_global_pose(bones.back())
	var head_scale := head_pose.basis.get_scale()
	head_pose.basis = (world.basis.orthonormalized().inverse()*aim*lava._head_alignment.inverse()).scaled_local(head_scale)
	skeleton.set_bone_global_pose(bones.back(),head_pose)
	if dragon.lava_held:
		lava.set_aimed_head_transform(world*skeleton.get_bone_global_pose(bones.back()))
