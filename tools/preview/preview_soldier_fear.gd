extends SceneTree
func _init() -> void:
	call_deferred("_run")
func _run() -> void:
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"))
	root.add_child(world)
	for frame in 80:
		await physics_frame
	var dragon = world.get_node("Dragon")
	var squad = world.get_node("NPCSquad")
	var fear = world.get_node("SoldierFearDebug")
	var extension = world.get_node("ReferenceFireDebug")
	world.get_node("CharacterDragonFlow")._complete_mount()
	dragon.set_process_input(false)
	dragon.set_process_unhandled_input(false)
	world.get_node("UI").hide()
	world.get_node("InteractionHUD").hide()
	world.get_node("RuntimeTuning").hide()
	dragon.get_node("HUD").hide()
	squad.configure(true,500)
	extension.set_mode(1)
	extension.set_combat_enabled(true)
	var mouth: Transform3D = dragon.lava_breath.get_mouth_transform()
	var forward := -mouth.basis.z
	forward.y = 0
	forward = forward.normalized()
	var camera := Camera3D.new()
	camera.fov = 66
	world.add_child(camera)
	var target: Vector3 = dragon.global_position+forward*8
	camera.global_position = dragon.global_position-forward*40+Vector3.UP*38+mouth.basis.x*7
	camera.look_at(target+Vector3.UP)
	dragon.aim_camera.set_process(false)
	dragon.aim_camera.set_physics_process(false)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	for frame in 275:
		await physics_frame
		camera.current = true
		if frame==155:
			dragon._unhandled_input(click)
			dragon.aim_camera.crosshair.hide()
			for i in 8:
				var wheel := InputEventMouseButton.new()
				wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
				wheel.pressed = true
				Input.parse_input_event(wheel)
		if frame in [130,245]:
			print("FEAR_PREVIEW frame=%d fps=%d afraid=%d tick_ms=%.2f knocked=%d down=%d" % [frame,Engine.get_frames_per_second(),fear.behavior.afraid_count,squad.last_tick_ms,squad.get_knocked_count(),extension.combat.get_down_count()])
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://artifacts/screenshots/soldier_fear_%s.png" % ("circle" if frame==130 else "fire"))
		if frame==250:
			click.pressed = false
			dragon._unhandled_input(click)
			world.get_node("RuntimeTuning").show()
			var toggle := InputEventKey.new()
			toggle.physical_keycode = KEY_F2
			toggle.ctrl_pressed = true
			toggle.pressed = true
			world.get_node("RuntimeTuning")._input(toggle)
		if frame==270:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://artifacts/screenshots/soldier_fear_debug.png")
	world.queue_free()
	await process_frame
	quit()
