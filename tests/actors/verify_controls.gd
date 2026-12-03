extends SceneTree

# 这是一份自动测试脚本，不参与正式游戏。
# 它会加载主场景，直接调用移动动画函数，并检查结果是否与输入方向一致。


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	var packed := load(ProjectSettings.get_setting("application/run/main_scene")) as PackedScene
	if packed == null:
		_fail("configured main scene could not be loaded")
		return

	var main := packed.instantiate()
	get_root().add_child(main)
	var dragon := main.get_node("Dragon")

	# 等待模型实例化，并让角色先落到地面。
	for frame in 120:
		await physics_frame

	var cases := [
		{"name": "forward run", "input": Vector2(0, -1), "sprint": true, "expected": "Run_Forward"},
		{"name": "backward", "input": Vector2(0, 1), "sprint": false, "expected": "WalkBack"},
		{"name": "left run", "input": Vector2(-1, 0), "sprint": true, "expected": "Run_Left"},
		{"name": "right run", "input": Vector2(1, 0), "sprint": true, "expected": "Run_Right"},
	]

	for test_case in cases:
		dragon.set("action_locked", false)
		dragon.call("_update_locomotion", test_case.input, test_case.sprint, false, 1.0 / 60.0)
		var actual := String(dragon.get("current_action"))
		if test_case.expected not in actual:
			_fail("%s expected %s but played %s" % [test_case.name, test_case.expected, actual])
			return
		print("CONTROL_VERIFY %s=%s" % [test_case.name, actual])

	# 名字正确还不够。这里继续等待若干帧，并比较全部骨骼前后的姿态。
	# 只要多个骨骼发生变化，就证明不是“静态姿势”，而是真的在播放动画。
	dragon.set("action_locked", false)
	dragon.call("_update_locomotion", Vector2(0, -1), true, false, 1.0 / 60.0)
	var skeletons := main.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		_fail("Skeleton3D was not found")
		return
	var skeleton := skeletons[0] as Skeleton3D
	await process_frame
	var before_poses: Array[Transform3D] = []
	for bone_index in skeleton.get_bone_count():
		before_poses.append(skeleton.get_bone_global_pose(bone_index))
	for frame in 20:
		await process_frame
	var moved_bones := 0
	for bone_index in skeleton.get_bone_count():
		if not before_poses[bone_index].is_equal_approx(skeleton.get_bone_global_pose(bone_index)):
			moved_bones += 1
	if moved_bones == 0:
		_fail("animation name changed, but no bone pose moved")
		return
	print("CONTROL_VERIFY animated_bones=%d" % moved_bones)

	# F 曾经因为严格数组类型而报错。现在直接调用一次，确认它可以安全起飞。
	dragon.call("_handle_key", KEY_F)
	if not bool(dragon.get("flight_mode")):
		_fail("F fallback did not enter flight mode")
		return

	# 连续推进飞行函数，确认速度曲线是递增的，而不是瞬间到最大速度。
	var speed_before := float(dragon.get("current_flight_speed"))
	for step in 10:
		dragon.call("_apply_flight_movement", Vector3(0, 0, -1), false, true, 0.1)
	var speed_after := float(dragon.get("current_flight_speed"))
	if speed_after <= speed_before:
		_fail("flight speed curve did not accelerate")
		return
	dragon.call("_finish_landing")
	if bool(dragon.get("flight_mode")):
		_fail("landing did not return to ground mode")
		return
	print("CONTROL_VERIFY flight_curve=%.2f_to_%.2f landing=ok" % [speed_before, speed_after])

	# 调用与按钮相同的函数，再检查相机是否隐藏了龙的可见层。
	dragon.call("_toggle_view")
	var camera := dragon.get_node("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	if not bool(dragon.get("first_person")) or camera.get_cull_mask_value(2):
		_fail("first-person camera did not hide dragon visual layer")
		return
	print("CONTROL_VERIFY first_person=ok")
	quit(0)


func _fail(message: String) -> void:
	push_error("CONTROL_VERIFY " + message)
	quit(1)
