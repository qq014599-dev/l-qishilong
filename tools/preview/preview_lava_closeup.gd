extends SceneTree
## Real rendered inspection of the game emitter, with a close camera and a
## temporary basalt platform. Does not change the playable scene or defaults.

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"))
	root.add_child(world)
	for frame in 120:
		await physics_frame
	var dragon = world.get_node("Dragon")
	var flow = world.get_node("CharacterDragonFlow")
	flow._complete_mount()
	dragon.set_process_input(false)
	dragon.set_process_unhandled_input(false)
	dragon.position.y += 45.0
	dragon.flight_mode = true
	world.get_node("UI").hide()
	world.get_node("InteractionHUD").hide()
	world.get_node("RuntimeTuning").hide()
	dragon.get_node("HUD").hide()
	var platform := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(160, 1, 160)
	collider.shape = box
	platform.add_child(collider)
	var mesh := MeshInstance3D.new()
	var ground_mesh := BoxMesh.new()
	ground_mesh.size = box.size
	mesh.mesh = ground_mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.065, 0.055, 0.045)
	material.roughness = 0.95
	mesh.material_override = material
	platform.add_child(mesh)
	world.add_child(platform)
	platform.global_position = dragon.global_position - Vector3(0, 2, 0)
	var camera := Camera3D.new()
	camera.fov = 48.0
	world.add_child(camera)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	dragon._unhandled_input(click)
	# Use the inspection camera for these reference frames, while leaving the
	# actual nozzle/neck animation and particle simulation running normally.
	dragon.aim_camera.set_process(false)
	dragon.aim_camera.set_physics_process(false)
	dragon.aim_camera.crosshair.hide()
	# Hold translation for inspection; animation and the fluid remain live.
	dragon.set_physics_process(false)
	for frame in 175:
		await physics_frame
		var mouth: Transform3D = dragon.lava_breath.get_mouth_transform()
		var forward := -mouth.basis.z
		var side := mouth.basis.x
		var target := mouth.origin + forward * 7.0 - Vector3(0, 1, 0)
		camera.global_position = target + side * 17.0 + Vector3(0, 6, 0) - forward * 3.0
		camera.look_at(target)
		camera.current = true
		if frame == 110 or frame == 160:
			print("LAVA_CLOSEUP frame=%d vertices=%d flames=%d build_ms=%.1f fps=%d" % [frame, dragon.lava_breath._surface_vertex_count, dragon.lava_breath.flames.get_particle_count(), dragon.lava_breath._surface_builder.build_milliseconds, Engine.get_frames_per_second()])
			print("FIRE_PROFILE cpu_ms=%.2f process_ms=%.2f physics_ms=%.2f" % [dragon.lava_breath.flames.update_ms,Performance.get_monitor(Performance.TIME_PROCESS)*1000,Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000])
			if frame == 160:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://artifacts/screenshots/lava_closeup_160.png")
	world.queue_free()
	await process_frame
	quit()
