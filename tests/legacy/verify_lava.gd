extends SceneTree

var failures := 0

func _init() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("LAVA_VERIFY: " + message)

func _run() -> void:
	if not ResourceLoader.exists("res://game/combat/fire/dragon_lava.gd"):
		check(false, "right-click lava component is missing")
		quit(1)
		return
	var packed := load("res://game/world/main.tscn") as PackedScene
	var world := packed.instantiate()
	world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"))
	root.add_child(world)
	await process_frame
	for frame in 120:
		await physics_frame
	var dragon = world.get_node("Dragon")
	var flow = world.get_node("CharacterDragonFlow")
	var panel = world.get_node("RuntimeTuning")
	var lava = dragon.get_node("LavaBreath")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	dragon._unhandled_input(click)
	check(not lava.is_active(), "on-foot right click must not spray")
	flow._complete_mount()
	dragon.set_process_input(false)
	dragon.set_process_unhandled_input(false)
	dragon._unhandled_input(click)
	check(lava.is_active(), "mounted right click must start a burst")
	check(not dragon.action_locked, "held spray must leave body locomotion unlocked")
	var mouth_before: Vector3 = lava.get_mouth_transform().origin
	dragon.position.x += 4.0
	check(absf(lava.get_mouth_transform().origin.x - mouth_before.x - 4.0) < 0.05, "mouth must follow dragon motion")
	dragon.position.x -= 4.0
	for frame in 100:
		await physics_frame
	check(lava.get_blob_count() > 0, "burst must produce visible lava")
	check(lava.flames.get_particle_count() > 0, "real lava simulation must also produce flame particles")
	print("LAVA_VERIFY blobs=%d settled=%d mouth=%s" % [lava.get_blob_count(), lava.get_settled_count(), lava.get_mouth_transform().origin])
	var preview_camera := Camera3D.new()
	world.add_child(preview_camera)
	preview_camera.global_position = dragon.global_position + Vector3(25, 16, 28)
	preview_camera.look_at(lava.get_mouth_transform().origin)
	preview_camera.current = true
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://artifacts/screenshots/lava_preview.png")
	var toggle := InputEventKey.new()
	toggle.physical_keycode = KEY_F1
	toggle.ctrl_pressed = true
	toggle.pressed = true
	panel._input(toggle)
	if DisplayServer.get_name() != "headless":
		for frame in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://artifacts/screenshots/lava_debug_preview.png")
	check(panel._panel.visible, "Ctrl+F1 must open debug")
	check(absf(panel._scroll.scroll_vertical - panel._lava_heading.position.y) < 5.0, "Ctrl+F1 must put lava parameters at the top")
	check(not lava.is_active(), "opening debug must cancel emission")
	panel._on_value_changed(42.0, &"lava_speed")
	check(is_equal_approx(lava.settings[&"lava_speed"], 42.0), "debug changes must reach the emitter")
	panel._spin_boxes[&"lava_flame_enabled"].value = 0.0
	for frame in 2:
		await physics_frame
	check(lava.flames.get_particle_count() == 0, "fire debug toggle must hide particles in the real scene")
	panel._spin_boxes[&"lava_flame_enabled"].value = 1.0
	for frame in 15:
		await physics_frame
	check(lava.flames.get_particle_count() > 0, "reenabling fire must ignite the existing hot lava")
	panel._toggle_panel()
	dragon._unhandled_input(click)
	check(lava.is_active(), "right click must work after closing debug")
	dragon.set_control_enabled(false)
	check(not lava.is_active(), "losing dragon control must cancel the burst")
	lava.clear_lava()
	check(lava.get_blob_count() == 0, "clear must release all lava")
	check(lava.flames.get_particle_count() == 0 and lava.flame_surface.is_empty(), "clear must release fire and stale surface emitters")
	# Flight locomotion must not replace an active breath animation.
	dragon.set_control_enabled(true)
	dragon.position.y += 30.0
	dragon.flight_mode = true
	dragon._unhandled_input(click)
	for frame in 85:
		await physics_frame
	check(lava.get_blob_count() > 0, "flight breath must keep emitting")
	check(dragon.lava_held and not dragon.action_locked, "flight must preserve the mouth overlay without locking the body")
	panel._input(toggle)
	check(dragon.flight_mode and dragon.aim_camera.camera.current, "debug must preserve flight and the shoulder preview camera")
	var held_position: Vector3 = dragon.global_position
	for frame in 5:
		await physics_frame
	check(dragon.global_position.is_equal_approx(held_position), "debug must hold the flying dragon in place")
	panel._toggle_panel()
	check(dragon.flight_mode and not dragon.tuning_paused, "closing debug must resume flight")
	# The maximum delay+duration exceeds the source animation length (5.83s).
	# Keep the breath alive through its configured duration, then finish normally.
	lava.clear_lava()
	lava.apply_setting(&"lava_delay", 3.0)
	lava.apply_setting(&"lava_duration", 4.0)
	dragon.position.y += 100.0
	dragon._handle_key(KEY_2)
	for frame in 380:
		await physics_frame
	check(lava.is_active() and lava.get_blob_count() > 0, "long debug bursts must outlast the original animation duration")
	for frame in 70:
		await physics_frame
	check(not lava.is_active(), "long debug bursts must end after their configured duration")
	dragon.set_control_enabled(false)
	lava.clear_lava()
	lava.apply_setting(&"lava_limit", 100.0)
	for blob in 150:
		lava.spawn_blob(Vector3.ZERO, Vector3.ZERO)
	check(lava.get_blob_count() == 100, "particle limit must bound allocation")
	lava.clear_lava()
	# A real physics floor checks swept collisions, independent of terrain height.
	var floor_body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	collision.shape = box
	floor_body.add_child(collision)
	root.add_child(floor_body)
	floor_body.position = Vector3(0, -0.5, 0)
	await physics_frame
	lava.set_physics_process(false)
	lava.spawn_blob(Vector3(0, 1, 0), Vector3(0, -80, 0))
	lava._physics_process(0.05)
	check(lava.get_settled_count() > 0, "fast lava must collide with the floor instead of tunneling")
	lava.apply_setting(&"lava_cooling", 0.2)
	lava.apply_setting(&"lava_lifetime", 0.3)
	# A controlled last-rendered surface makes this independent of whether the
	# background mesher happened to finish during the manual simulation steps.
	var cached_surface: Array = []
	cached_surface.resize(Mesh.ARRAY_MAX)
	cached_surface[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 1, 0)])
	cached_surface[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP])
	cached_surface[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2(1, 0)])
	lava.flame_surface = cached_surface
	for step in 10:
		lava._physics_process(0.05)
	check(lava.get_blob_count() == 0, "lava must expire to bound memory")
	check(lava.flame_surface.is_empty(), "natural expiration must discard the old flame emission surface")
	lava.flames.clear()
	lava.spawn_blob(Vector3(100, 15, 100), Vector3.ZERO)
	lava._physics_process(0.05)
	for particle in lava.flames._particles:
		check(particle.position.distance_to(Vector3(100, 15, 100)) < 10.0, "a new burst elsewhere must not ignite the previous burst's stale surface")
	print("LAVA_VERIFY failures=%d" % failures)
	world.queue_free()
	floor_body.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
