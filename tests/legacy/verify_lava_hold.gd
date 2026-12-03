extends SceneTree

var failures := 0
func _init() -> void:
	call_deferred("_run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("HOLD_VERIFY: " + message)
func _run() -> void:
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"))
	root.add_child(world)
	for frame in 120:
		await physics_frame
	var dragon = world.get_node("Dragon")
	world.get_node("CharacterDragonFlow")._complete_mount()
	# Synthetic events below exercise the real handlers without host mouse
	# movement changing the aim during the timed rendering assertions.
	dragon.set_process_input(false)
	dragon.set_process_unhandled_input(false)
	dragon.position.y += 100.0
	dragon.flight_mode = true
	var lava = dragon.lava_breath
	lava.apply_setting(&"lava_delay", 0.0)
	lava.apply_setting(&"lava_duration", 0.2)
	lava.apply_setting(&"lava_limit", 100.0)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_RIGHT
	down.pressed = true
	var up := down.duplicate() as InputEventMouseButton
	up.pressed = false
	dragon._unhandled_input(down)
	for frame in 450:
		await physics_frame
	check(lava.is_active(), "holding right click must outlast duration and animation")
	check(not dragon.action_locked and lava._aim_modifier._mouth_tracks.size() > 0, "holding must sustain the mouth overlay without locking the body")
	check(lava.get_blob_count() > 0, "holding must continue producing lava")
	# Give smoothing a fixed amount of simulation time, independent of render FPS.
	dragon.camera_yaw = dragon.global_rotation.y
	dragon.camera_pitch = -0.1
	dragon._update_camera_pivot_rotation()
	for frame in 30:
		await physics_frame
	# Capture the real modified skeleton from a fixed side camera.
	var preview := Camera3D.new()
	world.add_child(preview)
	var mouth: Vector3 = lava.get_mouth_transform().origin
	preview.global_position = mouth + dragon.global_basis.x * 15.0 + Vector3.UP * 5.0 + dragon.global_basis.z * 4.0
	preview.look_at(mouth - dragon.global_basis.z * 3.0)
	preview.current = true
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://artifacts/screenshots/lava_aim_before.png")
	var before: Vector3 = -lava.get_mouth_transform().basis.z
	dragon._apply_camera_motion(Vector2(-160, -65))
	for frame in 35:
		await physics_frame
	var after: Vector3 = -lava.get_mouth_transform().basis.z
	print("HOLD_AIM held=%s changed_dot=%.3f target_dot=%.3f" % [dragon.lava_held, before.dot(after), after.dot(-dragon.aim_camera.camera.global_basis.z)])
	check(before.dot(after) < 0.98, "mouse motion must turn the actual mouth bone")
	var target: Vector3 = -dragon.aim_camera.camera.global_basis.z
	check(after.dot(target) > 0.9, "mouth and spray must follow the camera aim")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://artifacts/screenshots/lava_aim_after.png")
	dragon.get_follow_camera().current = true
	dragon._unhandled_input(up)
	check(not lava.is_active(), "release must stop emission immediately")
	for repeat in 3:
		dragon._unhandled_input(down)
		check(lava.is_active(), "every new press must restart spray")
		dragon._unhandled_input(up)
		check(not lava.is_active(), "every release must stop spray")
	dragon._unhandled_input(down)
	world.get_node("RuntimeTuning")._toggle_panel()
	check(not lava.is_active(), "debug must stop held spray")
	world.get_node("RuntimeTuning")._toggle_panel()
	check(not lava.is_active(), "closing debug must require a fresh press")
	# Saturation must recycle old deposits, not silence a held emitter.
	lava.clear_lava()
	for i in 100:
		lava.spawn_blob(Vector3.ZERO, Vector3.ZERO)
	dragon._unhandled_input(down)
	for frame in 4:
		await physics_frame
	var fresh := false
	for blob in lava._blobs:
		if blob.position.distance_to(dragon.global_position) < 50.0:
			fresh = true
	check(fresh, "at capacity, new lava must replace old deposits")
	dragon.flight_mode = false
	dragon._begin_flight()
	check(lava.is_active(), "taking off must not stop a held spray")
	dragon._finish_landing()
	check(lava.is_active(), "landing must not stop a held spray")
	dragon.test_focus_notifications = true
	dragon._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not lava.is_active(), "losing focus must stop held spray")
	dragon._unhandled_input(down)
	lava.clear_lava()
	check(not lava.is_active() and not dragon.lava_held, "clearing lava must also release the animation lock")
	print("HOLD_VERIFY failures=%d" % failures)
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
