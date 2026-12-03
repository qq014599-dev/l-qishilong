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
	var low = world.get_node("LowBreathDebug")
	var extension = world.get_node("ReferenceFireDebug")
	world.get_node("CharacterDragonFlow")._complete_mount()
	dragon.set_process_input(false)
	dragon.set_process_unhandled_input(false)
	world.get_node("UI").hide()
	world.get_node("InteractionHUD").hide()
	world.get_node("RuntimeTuning").hide()
	dragon.get_node("HUD").hide()
	extension.set_mode(1)
	extension.set_combat_enabled(true)
	var squad = world.get_node("NPCSquad")
	squad.configure(true,100)
	world.get_node("Player").walk_speed = 0
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	dragon._unhandled_input(click)
	dragon.aim_camera.set_process(false)
	dragon.aim_camera.set_physics_process(false)
	dragon.aim_camera.crosshair.hide()
	var mouth: Transform3D = dragon.lava_breath.get_mouth_transform()
	var forward := -mouth.basis.z
	forward.y = 0
	forward = forward.normalized()
	for i in 80:
		var p := mouth.origin+forward*(10.0+float(i/10)*2.0)+mouth.basis.x*(float(i%10)-4.5)*1.5
		p.y = 0.675
		squad.bodies[i].global_position = p
	var camera := Camera3D.new()
	camera.fov = 52
	world.add_child(camera)
	var target: Vector3 = dragon.global_position+forward*11+Vector3.UP*3
	camera.global_position = target+mouth.basis.x*26+Vector3.UP*9+forward*3
	camera.look_at(target)
	for frame in 250:
		await physics_frame
		camera.current = true
		if frame==75:
			for i in 8:
				var scroll := InputEventMouseButton.new()
				scroll.button_index = MOUSE_BUTTON_WHEEL_UP
				scroll.pressed = true
				Input.parse_input_event(scroll)
		if frame in [60,235]:
			print("LOW_PREVIEW frame=%d mouth=%s amount=%.2f pose=%.2f down=%d" % [frame,dragon.lava_breath.get_mouth_transform().origin,low.amount,low.modifier.pose_weight,extension.combat.get_down_count()])
			await RenderingServer.frame_post_draw
			var prefix := "low_breath_extended" if "--extended" in OS.get_cmdline_user_args() else "low_breath"
			root.get_texture().get_image().save_png("res://artifacts/screenshots/%s_%s.png" % [prefix,"before" if frame==60 else "after"])
	world.queue_free()
	await process_frame
	quit()
