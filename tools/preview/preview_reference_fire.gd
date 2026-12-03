extends SceneTree
## Renders the new optional effect using the actual held breath/nozzle in Scene2.
func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"))
	root.add_child(world)
	for frame in 80:
		await physics_frame
	var dragon = world.get_node("Dragon")
	var extension = world.get_node("ReferenceFireDebug")
	var squad = world.get_node("NPCSquad")
	world.get_node("CharacterDragonFlow")._complete_mount()
	dragon.set_process_input(false)
	dragon.set_process_unhandled_input(false)
	world.get_node("UI").hide()
	world.get_node("InteractionHUD").hide()
	world.get_node("RuntimeTuning").hide()
	dragon.get_node("HUD").hide()
	extension.set_mode(1)
	extension.set_combat_enabled(true)
	squad.configure(true,500)
	world.get_node("Player").walk_speed = 0
	var camera := Camera3D.new()
	camera.fov = 55
	world.add_child(camera)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	dragon._unhandled_input(click)
	dragon.aim_camera.set_process(false)
	dragon.aim_camera.set_physics_process(false)
	dragon.aim_camera.crosshair.hide()
	dragon.set_physics_process(false)
	var last_mouth: Transform3D = dragon.lava_breath.get_mouth_transform()
	# Place the demonstration line in front of the actual mouth, on the flat floor.
	for i in 70:
		var point: Vector3 = last_mouth.origin-last_mouth.basis.z*(8.0+float(i/10)*2.0)+last_mouth.basis.x*(float(i%10)-4.5)*1.4
		point.y = 0.675
		squad.bodies[i].global_position = point
	for frame in 205:
		await physics_frame
		var mouth: Transform3D = dragon.lava_breath.get_mouth_transform()
		var target := mouth.origin-mouth.basis.z*12
		camera.global_position = target+mouth.basis.x*24+Vector3.UP*12+mouth.basis.z*5
		camera.look_at(target-Vector3.UP*2)
		camera.current = true
		if frame in [55,140,195]:
			print("REFERENCE_PREVIEW frame=%d fps=%d jet=%d impact=%d smoke=%d burning=%d down=%d effect_ms=%.2f combat_ms=%.2f npc_ms=%.2f physics_ms=%.2f" % [frame,Engine.get_frames_per_second(),extension.jet.get_jet_count(),extension.jet.get_impact_count(),extension.jet.smoke.particles.size(),extension.combat.get_burning_count(),extension.combat.get_down_count(),extension.jet.update_ms,extension.combat.update_ms,squad.last_tick_ms,Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000])
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://artifacts/screenshots/reference_fire_%d.png" % frame)
	world.queue_free()
	await process_frame
	quit()
