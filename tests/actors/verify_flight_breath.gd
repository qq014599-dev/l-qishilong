extends SceneTree
## Regression: looking sideways during airborne breath must never steer flight.

var failures := 0

func _init() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FLIGHT_BREATH: " + message)

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func horizontal(vector: Vector3) -> Vector3:
	return Vector3(vector.x, 0.0, vector.z).normalized()

func _run() -> void:
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"))
	root.add_child(world)
	for frame in 120:
		await physics_frame
	var dragon = world.get_node("Dragon")
	world.get_node("CharacterDragonFlow")._complete_mount()
	dragon.set_process_input(false)
	dragon.set_process_unhandled_input(false)
	dragon.global_position.y += 200.0
	dragon.flight_mode = true
	dragon.action_locked = false
	dragon.camera_pitch = 0.4
	dragon._update_camera_pivot_rotation()
	var lava = dragon.lava_breath
	lava.apply_setting(&"lava_limit", 100.0)
	key(KEY_W, true)
	for frame in 120:
		await physics_frame
	# Sample the real modified skeleton before Godot restores the animation pose.
	var observed_turn := {"head_yaw": 0.0, "neck": Quaternion.IDENTITY}
	lava._aim_modifier.modification_processed.connect(func() -> void:
		var skeleton: Skeleton3D = lava._skeleton
		var head := skeleton.global_basis.orthonormalized() * skeleton.get_bone_global_pose(lava._head).basis.orthonormalized() * Basis(lava._head_alignment)
		observed_turn.head_yaw = atan2(head.z.x, head.z.z)
		observed_turn.neck = skeleton.get_bone_pose_rotation(skeleton.find_bone("Neck")))
	for frame in 5:
		await process_frame
	var start_heading := horizontal(dragon.velocity)
	var start_yaw: float = dragon.global_rotation.y
	var initial_lead := angle_difference(start_yaw, float(observed_turn.head_yaw))
	var initial_neck: Quaternion = observed_turn.neck
	dragon._apply_camera_motion(Vector2(-deg_to_rad(65.0) / 0.003, 0.0))
	for frame in 2:
		await physics_frame
	check(horizontal(dragon.velocity).angle_to(start_heading) < deg_to_rad(5.0), "cruise must keep its heading when the mouse starts a turn")
	var max_lead := 0.0
	var neck_turn := 0.0
	var bank := 0.0
	for frame in 100:
		await physics_frame
		var current_lead := angle_difference(float(dragon.global_rotation.y), float(observed_turn.head_yaw))
		max_lead = maxf(max_lead, current_lead - initial_lead)
		neck_turn = maxf(neck_turn, initial_neck.angle_to(observed_turn.neck))
		bank = maxf(bank, -dragon.visual_root.basis.x.normalized().y)
	check(max_lead > deg_to_rad(12.0) and neck_turn > deg_to_rad(7.0), "the head and neck must visibly lead the body into a cruise turn")
	check(absf(angle_difference(float(dragon.global_rotation.y), float(dragon.camera_yaw))) < deg_to_rad(5.0), "body must follow the steering target after the arc")
	check(horizontal(dragon.velocity).dot(horizontal(-dragon.global_basis.z)) > 0.999, "forward cruise path must follow the body through the turn")
	check(bank > 0.08, "a left turn must lower the inside wing")
	print("FLIGHT_TURN head_lead=%.1f neck_turn=%.1f bank=%.1f" % [rad_to_deg(max_lead), rad_to_deg(neck_turn), rad_to_deg(asin(clampf(bank,0.0,1.0)))])
	# Start aiming during a fresh turn, while the camera and flight heading differ.
	dragon._apply_camera_motion(Vector2(deg_to_rad(35.0) / 0.003, 0.0))
	for frame in 6:
		await physics_frame
	var forward := horizontal(dragon.velocity)
	var body_yaw: float = dragon.rotation.y
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_RIGHT
	down.pressed = true
	var up := down.duplicate() as InputEventMouseButton
	up.pressed = false
	dragon._unhandled_input(down)
	await physics_frame
	check(horizontal(dragon.velocity).dot(forward) > 0.999, "pressing fire mid-turn must keep the current course")
	dragon.camera_yaw = body_yaw
	dragon._update_camera_pivot_rotation()
	# Wings/spine must stay on the flight clip, even after neck postprocessing.
	var observed := {"body_samples": 0, "body_errors": 0, "wing_motion": 0.0, "enabled": true}
	var previous := {}
	lava._aim_modifier.modification_processed.connect(func() -> void:
		if not dragon.lava_held or not dragon.flight_mode or not observed.enabled:
			return
		var clip: Animation = dragon.animation_player.get_animation(dragon.current_action)
		for track in clip.get_track_count():
			if clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
				continue
			var path := clip.track_get_path(track)
			if path.get_subname_count() == 0:
				continue
			var bone_name := String(path.get_subname(0))
			var is_wing := "UpperArm" in bone_name or "Forearm" in bone_name
			if not (bone_name.begins_with("Spine") or is_wing):
				continue
			var bone: int = lava._skeleton.find_bone(bone_name)
			if bone < 0:
				continue
			var actual: Quaternion = lava._skeleton.get_bone_pose_rotation(bone)
			var expected := clip.rotation_track_interpolate(track, dragon.animation_player.current_animation_position)
			observed.body_samples += 1
			if actual.angle_to(expected) > 0.015:
				observed.body_errors += 1
			if is_wing and previous.has(bone):
				observed.wing_motion += actual.angle_to(previous[bone])
			previous[bone] = actual)
	for side in [-1.0, 1.0]:
		var start: Vector3 = dragon.global_position
		var yaw_motion := -deg_to_rad(80.0) if side < 0.0 else deg_to_rad(160.0)
		dragon._apply_camera_motion(Vector2(yaw_motion / 0.003, 0.0))
		for frame in 210:
			await physics_frame
		var mouth_forward: Vector3 = -lava.get_mouth_transform().basis.z
		var lateral: float = horizontal(mouth_forward).dot(forward.cross(Vector3.UP))
		var travel := horizontal(dragon.global_position - start)
		print("FLIGHT_BREATH side=%.0f path_dot=%.4f head_side=%.3f action=%s" % [side, travel.dot(forward), lateral, dragon.current_action])
		print("FLIGHT_INPUT W=%s A=%s S=%s D=%s mouse=%s paused=%s" % [Input.is_key_pressed(KEY_W),Input.is_key_pressed(KEY_A),Input.is_key_pressed(KEY_S),Input.is_key_pressed(KEY_D),Input.mouse_mode,dragon.tuning_paused])
		check(horizontal(dragon.velocity).dot(forward) > 0.999, "mouse aim must not change flight velocity")
		check(travel.dot(forward) > 0.999, "mouse aim must not bend the travelled path")
		check(absf(angle_difference(body_yaw, dragon.rotation.y)) < 0.02, "neck aim must not rotate the body")
		check(lateral * side > 0.7, "head/nozzle must turn to either side of the flying body")
		check("Fly_Forward" in String(dragon.current_action), "forward wing/body animation must continue while breathing")
		check(lava.is_active() and not dragon.action_locked, "breath must remain continuous without locking flight")
		check(dragon.get_w_forward_direction().dot(forward) > 0.999, "mounted rider direction must agree with flight controls")
	check(observed.body_samples > 100, "must inspect real wing/spine animation samples")
	check(observed.body_errors == 0, "neck/mouth modifier must leave wing and spine animation untouched")
	check(observed.wing_motion > 0.5, "wing animation must keep moving during breath")
	observed.enabled = false
	key(KEY_W, false)
	key(KEY_D, true)
	key(KEY_E, true)
	for frame in 30:
		await physics_frame
	check(horizontal(dragon.velocity).dot(forward.cross(Vector3.UP)) > 0.999, "D must still move sideways relative to the retained flight direction")
	check(dragon.velocity.y > 1.0 and "Fly_Right" in String(dragon.current_action), "ascent and sideways flight animation must remain responsive")
	key(KEY_D, false)
	key(KEY_E, false)
	key(KEY_W, true)
	dragon._unhandled_input(up)
	for frame in 4:
		await physics_frame
	check(horizontal(dragon.velocity).dot(forward) > 0.999, "releasing breath must not suddenly steer toward the sideways aim")
	check(not lava.is_active(), "release must stop emission")
	dragon._apply_camera_motion(Vector2(-deg_to_rad(50.0) / 0.003, 0.0))
	for frame in 6:
		await physics_frame
	var finite_course := horizontal(dragon.velocity)
	dragon._trigger_lava_breath(false)
	check(lava.is_active(), "the finite breath must start during a cruise turn")
	dragon._apply_camera_motion(Vector2(deg_to_rad(60.0) / 0.003, 0.0))
	for frame in 8:
		await physics_frame
	check(horizontal(dragon.velocity).dot(finite_course) > 0.999, "finite breath must also keep the course through its windup")
	# Taking off from an already-held ground breath also separates the two frames.
	dragon._unhandled_input(down)
	dragon._finish_landing()
	var takeoff_forward: Vector3 = dragon.get_w_forward_direction()
	dragon._begin_flight()
	dragon._apply_camera_motion(Vector2(-400.0, 0.0))
	for frame in 30:
		await physics_frame
	check(horizontal(dragon.velocity).dot(takeoff_forward) > 0.999, "takeoff while holding must retain flight direction independently of subsequent aim")
	dragon._unhandled_input(up)
	key(KEY_W, false)
	for frame in 15:
		await physics_frame
	var right_start: float = dragon.rotation.y
	key(KEY_D, true)
	for frame in 45:
		await physics_frame
	var right_turn := angle_difference(right_start, float(dragon.rotation.y))
	check(right_turn < deg_to_rad(-10.0) and right_turn > deg_to_rad(-35.0), "D alone must steer right gradually")
	check(horizontal(dragon.velocity).dot(horizontal(-dragon.global_basis.z)) > 0.999 and "Fly_Forward" in String(dragon.current_action),
		"D alone must fly along the arc with forward animation")
	var target_before_mouse: float = dragon.camera_yaw
	dragon._apply_camera_motion(Vector2(-deg_to_rad(34.0) / 0.003, 0.0))
	var target_after_mouse: float = dragon.camera_yaw
	for frame in 7:
		await physics_frame
	check(angle_difference(target_before_mouse, target_after_mouse) > deg_to_rad(33.0), "mouse must still steer while D is held")
	check(angle_difference(target_after_mouse, float(dragon.camera_yaw)) < deg_to_rad(-2.0), "D must still steer after simultaneous mouse motion")
	key(KEY_D, false)
	for frame in 75:
		await physics_frame
	var left_start: float = dragon.rotation.y
	dragon.camera_yaw = left_start
	dragon._update_camera_pivot_rotation()
	key(KEY_W, true)
	key(KEY_A, true)
	for frame in 45:
		await physics_frame
	var left_turn := angle_difference(left_start, float(dragon.rotation.y))
	check(left_turn > deg_to_rad(10.0) and left_turn < deg_to_rad(35.0), "W+A must steer left gradually")
	check(horizontal(dragon.velocity).dot(horizontal(-dragon.global_basis.z)) > 0.999, "W+A must stay on the forward arc")
	key(KEY_W, false)
	key(KEY_A, false)
	print("KEYBOARD_FLIGHT right=%.1f left=%.1f" % [rad_to_deg(right_turn), rad_to_deg(left_turn)])
	print("FLIGHT_BREATH_VERIFY failures=%d body_samples=%d body_errors=%d wing_motion=%.2f" % [failures, observed.body_samples, observed.body_errors, observed.wing_motion])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
