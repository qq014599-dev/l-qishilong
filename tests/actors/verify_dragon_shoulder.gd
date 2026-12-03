extends SceneTree

var failures := 0
func _init() -> void:
	call_deferred("_run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("SHOULDER_VERIFY: " + message)

func scroll(button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	Input.parse_input_event(event)

func _run() -> void:
	if not ResourceLoader.exists("res://game/actors/dragon/dragon_aim_camera.gd"):
		check(false, "shoulder aim camera is missing")
		quit(1)
		return
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"))
	root.add_child(world)
	for frame in 120:
		await physics_frame
	var dragon = world.get_node("Dragon")
	var base_position: Vector3 = dragon.global_position
	var platform := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(200, 1, 200)
	collision.shape = shape
	platform.add_child(collision)
	world.add_child(platform)
	platform.global_position = base_position + Vector3.UP * 25.0
	dragon.global_position += Vector3.UP * 27.0
	for frame in 90:
		await physics_frame
	world.get_node("CharacterDragonFlow")._complete_mount()
	dragon.set_process_input(false)
	dragon.set_process_unhandled_input(false)
	var lava = dragon.lava_breath
	var observed := {"head": Vector3.FORWARD}
	lava._aim_modifier.modification_processed.connect(func() -> void:
		var pose: Transform3D = lava._skeleton.global_transform * lava._skeleton.get_bone_global_pose(lava._head)
		observed.head = -(pose.basis.orthonormalized() * lava._head_alignment).z)
	lava.apply_setting(&"lava_limit", 100.0)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_RIGHT
	down.pressed = true
	var up := down.duplicate() as InputEventMouseButton
	up.pressed = false
	dragon._unhandled_input(down)
	for frame in 5:
		await physics_frame
	check(dragon.aim_camera.camera.current, "right hold must select the shoulder camera")
	check(dragon.aim_camera.crosshair.visible, "right hold must show a crosshair")
	check(dragon.aim_camera.crosshair.get_global_rect().get_center().distance_to(root.get_visible_rect().get_center()) < 1.0, "crosshair must stay at screen center")
	check(not dragon.action_locked, "held breath must not lock locomotion")
	var pullback: SpinBox = world.get_node("RuntimeTuning")._spin_boxes.get(&"lava_cam_ground_back")
	check(pullback != null, "ground pullback must be exposed as a Debug setting")
	if pullback != null:
		var view: Camera3D = dragon.aim_camera.camera
		var near_position := view.global_position
		var back := view.global_basis.z
		var target: Vector3 = dragon.aim_camera.get_target_point()
		var expected: float = pullback.value * dragon.dragon_size_multiplier
		for frame in 45:
			await physics_frame
		check(view.global_position.distance_to(near_position) < 0.1, "holding fire alone must stay at neutral framing")
		scroll(MOUSE_BUTTON_WHEEL_DOWN)
		for frame in 2:
			await physics_frame
		var first_step := (view.global_position - near_position).dot(back)
		check(first_step > 0.0 and first_step < expected * 0.5, "ground pullback must start smoothly")
		for step in 7:
			scroll(MOUSE_BUTTON_WHEEL_DOWN)
		for frame in 58:
			await physics_frame
		check(absf((view.global_position - near_position).dot(back) - expected) < 0.1, "ground camera must honor the Debug distance")
		var aim_delta: Vector3 = dragon.aim_camera.get_target_point() - target
		check(aim_delta.cross(back).length() < 0.1, "pullback must preserve the center aim line")
		for step in 7:
			scroll(MOUSE_BUTTON_WHEEL_UP)
		for frame in 60:
			await physics_frame
		check(view.global_position.distance_to(near_position) < 0.1, "forward scroll must return the zoom to neutral")
	var before_position: Vector3 = dragon.position
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.physical_keycode = KEY_W
	key.pressed = true
	Input.parse_input_event(key)
	for frame in 35:
		await physics_frame
	check(dragon.position.distance_to(before_position) > 0.5, "dragon must move while spraying")
	check("Trot_Forward" in String(dragon.current_action) or "Walk_Forward" in String(dragon.current_action), "walking animation must continue under breath pose")
	check(lava.is_active(), "walking must not cancel spray")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://artifacts/screenshots/dragon_shoulder_walk.png")
	key.pressed = false
	Input.parse_input_event(key)
	for frame in 20:
		await physics_frame
	var before: Vector3 = -lava.get_mouth_transform().basis.z
	dragon.camera_pitch = deg_to_rad(70.0)
	dragon.camera_yaw = dragon.global_rotation.y + deg_to_rad(75.0)
	dragon._update_camera_pivot_rotation()
	await physics_frame
	var one_frame: Vector3 = -lava.get_mouth_transform().basis.z
	check(before.angle_to(one_frame) < deg_to_rad(8.0), "neck must turn gradually instead of snapping")
	for frame in 160:
		await physics_frame
	var aimed: Vector3 = -lava.get_mouth_transform().basis.z
	check(aimed.y > 0.65, "dragon must aim upward, not only at the ground")
	check(aimed.dot(-dragon.aim_camera.camera.global_basis.z) > 0.85, "spray must follow the center reticle ray")
	var cam_before: Vector3 = dragon.aim_camera.camera.global_position
	lava.apply_setting(&"lava_cam_x", float(lava.settings[&"lava_cam_x"]) + 1.0)
	for frame in 3:
		await physics_frame
	check(dragon.aim_camera.camera.global_position.distance_to(cam_before) > 1.0, "debug camera XYZ must apply live")
	lava.apply_setting(&"lava_cam_yaw", 15.0)
	for frame in 3:
		await physics_frame
	var rotation_offset: Basis = (Basis(Vector3.UP, dragon.camera_yaw) * Basis(Vector3.RIGHT, dragon.camera_pitch)).inverse() * dragon.aim_camera.camera.global_basis
	check(rotation_offset.get_euler().length() > 0.2, "debug camera direction must apply live")
	lava.apply_setting(&"lava_cam_yaw", 0.0)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://artifacts/screenshots/dragon_shoulder_preview.png")
	dragon.camera_pitch = deg_to_rad(-45.0)
	dragon.camera_yaw = dragon.global_rotation.y - deg_to_rad(100.0)
	dragon._update_camera_pivot_rotation()
	for frame in 190:
		await physics_frame
	var left_down: Vector3 = -lava.get_mouth_transform().basis.z
	check(left_down.y < -0.4, "dragon must also sweep down and left")
	var physical_target: Vector3 = (dragon.aim_camera.get_target_point() - lava.get_mouth_transform().origin).normalized()
	print("SHOULDER_AIM ground_dot=%.3f camera_dot=%.3f" % [left_down.dot(physical_target), left_down.dot(-dragon.aim_camera.camera.global_basis.z)])
	check(left_down.dot(physical_target) > 0.9, "large left sweep must follow the reticle target point")
	var release_before: Vector3 = observed.head
	dragon._unhandled_input(up)
	for frame in 3:
		await physics_frame
	check(not dragon.aim_camera.crosshair.visible, "release must hide the reticle")
	check(dragon.get_follow_camera().current, "release must restore the normal camera")
	check(not lava.is_active(), "release must stop emission")
	check(release_before.angle_to(observed.head) < deg_to_rad(20.0), "neck must ease back after release instead of snapping")
	for frame in 25:
		await physics_frame
	var reenter_before: Vector3 = observed.head
	dragon._unhandled_input(down)
	for frame in 2:
		await physics_frame
	check(reenter_before.angle_to(observed.head) < deg_to_rad(15.0), "re-press during recentering must not snap to the old aim")
	dragon._unhandled_input(up)
	print("SHOULDER_VERIFY failures=%d upward=%.3f" % [failures, aimed.y])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
