extends SceneTree
func _init() -> void:
	call_deferred("_run")
func _run() -> void:
	if has_meta(&"battlefield_atmosphere_state"):
		remove_meta(&"battlefield_atmosphere_state")
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"))
	root.add_child(world)
	for frame in 70:
		await physics_frame
	var dragon = world.get_node("Dragon")
	world.get_node("CharacterDragonFlow")._complete_mount()
	dragon.set_process_input(false)
	dragon.set_process_unhandled_input(false)
	for path in ["UI","InteractionHUD","RuntimeTuning","Dragon/HUD"]:
		world.get_node(path).hide()
	dragon.aim_camera.set_process(false)
	dragon.aim_camera.set_physics_process(false)
	var squad = world.get_node("NPCSquad")
	squad.configure(true,500)
	var atmosphere = world.get_node("BattlefieldAtmosphereDebug")
	if "--no-glow" in OS.get_cmdline_user_args():
		atmosphere.set_feature(&"glow",false)
	if "--no-sunlight" in OS.get_cmdline_user_args():
		atmosphere.set_feature(&"sunlight",false)
	if "--no-fog" in OS.get_cmdline_user_args():
		atmosphere.set_feature(&"fog",false)
	var before_image: Image
	var camera := Camera3D.new()
	camera.fov = 72
	camera.far = 3000
	world.add_child(camera)
	# Same camera, geometry and frozen pose in before/after for an honest comparison.
	camera.global_position = dragon.global_position+Vector3(24,25,38)
	camera.look_at(dragon.global_position+Vector3(0,1,-20))
	for frame in 260:
		await physics_frame
		camera.current = true
		if frame==85:
			dragon.set_physics_process(false)
			squad.set_physics_process(false)
		if frame==100:
			await RenderingServer.frame_post_draw
			before_image = root.get_texture().get_image()
			before_image.save_png("res://artifacts/screenshots/battlefield_atmosphere_before.png")
		if frame==110:
			atmosphere.set_enabled(true)
		if frame==175:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://artifacts/screenshots/battlefield_atmosphere_after.png")
			print("ATMOSPHERE_PREVIEW fps=%d cards=%d glare=%.2f" % [Engine.get_frames_per_second(),atmosphere.mist.get_card_count(),atmosphere.glare.visibility_weight])
		if frame==185:
			world.get_node("RuntimeTuning").show()
			var key := InputEventKey.new()
			key.physical_keycode = KEY_F3
			key.ctrl_pressed = true
			key.pressed = true
			atmosphere._input(key)
		if frame==220:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://artifacts/screenshots/battlefield_atmosphere_debug.png")
		if frame==230:
			world.get_node("RuntimeTuning").hide()
			atmosphere.set_enabled(false)
		if frame==250:
			await RenderingServer.frame_post_draw
			var restored := root.get_texture().get_image()
			restored.save_png("res://artifacts/screenshots/battlefield_atmosphere_restored.png")
			var total_error := 0.0
			for x in range(0,1280,8):
				for y in range(0,720,8):
					var a := before_image.get_pixel(x,y)
					var b := restored.get_pixel(x,y)
					total_error += absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)
			print("ATMOSPHERE_RESTORE mean_rgb_error=%.6f" % (total_error/(160.0*90.0*3.0)))
	world.queue_free()
	await process_frame
	quit()
