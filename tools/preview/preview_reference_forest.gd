extends SceneTree
func _init() -> void:
	call_deferred("_run")
func _run() -> void:
	for key in [&"reference_forest_state",&"battlefield_atmosphere_state"]:
		if has_meta(key):
			remove_meta(key)
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"))
	root.add_child(world)
	for frame in 80:
		await physics_frame
	var dragon = world.get_node("Dragon")
	world.get_node("CharacterDragonFlow")._complete_mount()
	dragon.set_process_input(false)
	dragon.set_process_unhandled_input(false)
	dragon.aim_camera.set_process(false)
	dragon.aim_camera.set_physics_process(false)
	for path in ["UI","InteractionHUD","RuntimeTuning","Dragon/HUD"]:
		world.get_node(path).hide()
	var squad = world.get_node("NPCSquad")
	squad.configure(true,500)
	var debug = world.get_node("ReferenceForestDebug")
	debug.set_trees_enabled(true)
	var camera := Camera3D.new()
	camera.fov = 72
	camera.far = 3000
	world.add_child(camera)
	camera.global_position = dragon.global_position+Vector3(0,44,78)
	camera.look_at(dragon.global_position+Vector3(0,2,-25))
	for frame in 260:
		await physics_frame
		camera.current = true
		if frame==50:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://artifacts/screenshots/reference_forest_trees.png")
		if frame==60:
			debug.set_atmosphere_enabled(true)
		if frame==125:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://artifacts/screenshots/reference_forest_overview.png")
			print("FOREST_PREVIEW trees=%d soldiers=%d fps=%d" % [debug.forest.actual_count,squad.get_active_count(),Engine.get_frames_per_second()])
		if frame==135:
			camera.global_position = debug.forest.anchor+Vector3(12,4,88)
			camera.look_at(debug.forest.anchor+Vector3(-8,9,25))
		if frame==185:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://artifacts/screenshots/reference_forest_close.png")
		if frame==195:
			world.get_node("RuntimeTuning").show()
			var event := InputEventKey.new()
			event.physical_keycode = KEY_F4
			event.ctrl_pressed = true
			event.pressed = true
			debug._input(event)
		if frame==230:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://artifacts/screenshots/reference_forest_debug.png")
	world.queue_free()
	await process_frame
	quit()
