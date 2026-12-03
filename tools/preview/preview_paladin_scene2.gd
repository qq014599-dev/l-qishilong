extends SceneTree
func _init() -> void:
	call_deferred("_run")
func _run() -> void:
	var world = load("res://game/world/main.tscn").instantiate()
	root.add_child(world)
	for i in 45:
		await physics_frame
	var dragon = world.get_node("Dragon")
	dragon.set_physics_process(false)
	world.get_node("CharacterDragonFlow").set_process(false)
	for path in ["UI", "InteractionHUD", "RuntimeTuning", "Dragon/HUD"]:
		world.get_node(path).hide()
	var squad = world.get_node("NPCSquad")
	squad.configure(true,500)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.global_position = Vector3(0,70,58)
	camera.look_at(Vector3(0,2,0))
	camera.current = true
	for i in 40:
		await physics_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://artifacts/screenshots/paladin_scene2_500.png")
	var position: Vector3 = squad.bodies[0].position
	camera.global_position = position + Vector3(3,2.5,5)
	camera.look_at(position + Vector3.UP * 0.3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://artifacts/screenshots/paladin_closeup.png")
	print("PALADIN_PREVIEW fps=%d count=%d ms=%.2f" % [Engine.get_frames_per_second(),squad.get_active_count(),squad.last_tick_ms])
	world.queue_free()
	await process_frame
	quit()
