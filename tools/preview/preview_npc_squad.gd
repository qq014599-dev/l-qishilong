extends SceneTree
## Real scene inspection: 500 cubes in moving rectangular formations.

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"))
	root.add_child(world)
	for frame in 120:
		await physics_frame
	var dragon = world.get_node("Dragon")
	world.get_node("CharacterDragonFlow")._complete_mount()
	world.get_node("CharacterDragonFlow").set_process(false)
	dragon.set_physics_process(false)
	dragon.set_process_input(false)
	dragon.set_process_unhandled_input(false)
	for node in ["UI", "InteractionHUD", "RuntimeTuning", "Dragon/HUD"]:
		world.get_node(node).hide()
	var squad = world.get_node("NPCSquad")
	squad.configure(true, 500)
	var camera := Camera3D.new()
	camera.fov = 60.0
	world.add_child(camera)
	camera.global_position = dragon.global_position + Vector3(0, 78, 53)
	camera.look_at(dragon.global_position + Vector3.UP * 2.0)
	camera.current = true
	var total_ms := 0.0
	for frame in 30:
		await physics_frame
		total_ms += squad.last_tick_ms
		camera.current = true
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://artifacts/screenshots/npc_squad_500.png")
	print("NPC_PREVIEW count=%d tick_average_ms=%.2f stages=%s fps=%d" % [squad.get_active_count(), total_ms / 30.0, squad.tick_stages, Engine.get_frames_per_second()])
	# Charge into a real existing formation and record physical cube flight.
	var victim: RigidBody3D = squad.bodies[0]
	var target: Vector3 = victim.global_position - Vector3.UP * squad.CUBE_SIZE * 0.5
	dragon.global_position = target - Vector3(12, 0, 0)
	squad.reset_dragon_motion()
	dragon.global_position = target + Vector3(12, 0, 0)
	for frame in 14:
		await physics_frame
	camera.global_position = target + Vector3(22, 18, 27)
	camera.look_at(target + Vector3.UP * 3.0)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://artifacts/screenshots/npc_squad_knockback.png")
	print("NPC_PREVIEW knocked=%d" % squad.get_knocked_count())
	var panel = world.get_node("RuntimeTuning")
	panel.show()
	var shortcut := InputEventKey.new()
	shortcut.physical_keycode = KEY_F2
	shortcut.ctrl_pressed = true
	shortcut.pressed = true
	panel._input(shortcut)
	for frame in 4:
		await process_frame
	assert(panel._npc_enabled.button_pressed and panel._npc_count_buttons[500].button_pressed, "NPC panel must reflect the active 500-soldier preset")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://artifacts/screenshots/npc_squad_debug.png")
	world.queue_free()
	await process_frame
	quit()
