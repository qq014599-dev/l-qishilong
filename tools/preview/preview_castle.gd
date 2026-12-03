extends SceneTree
func _init() -> void:call_deferred("run")
func run() -> void:
	var world=(load("res://game/world/main.tscn") as PackedScene).instantiate()
	world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"))
	root.add_child(world)
	for i in 65:await physics_frame
	var dragon=world.get_node("Dragon")
	var castle=world.get_node("DestructibleCastle")
	for path in ["UI","InteractionHUD","RuntimeTuning","Dragon/HUD"]:world.get_node(path).hide()
	dragon.global_position=Vector3(-16,0.1,0)
	dragon.rotation.y=PI/2
	castle.rebuild()
	var camera:=Camera3D.new()
	world.add_child(camera)
	camera.fov=60
	camera.position=Vector3(-5,28,43)
	camera.look_at(Vector3(-53,7,0))
	camera.current=true
	for i in 15:await physics_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://artifacts/screenshots/castle_intact.png")
	world.get_node("CharacterDragonFlow")._complete_mount()
	world.get_node("Dragon/HUD").hide()
	dragon.set_process_input(false)
	dragon.set_process_unhandled_input(false)
	dragon.aim_camera.set_process(false)
	dragon.aim_camera.set_physics_process(false)
	var fire=world.get_node("ReferenceFireDebug")
	fire.set_mode(fire.VOLUME)
	var click:=InputEventMouseButton.new();click.button_index=MOUSE_BUTTON_RIGHT;click.pressed=true
	dragon._unhandled_input(click)
	dragon.aim_camera.crosshair.hide()
	for i in 6:
		var wheel:=InputEventMouseButton.new();wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN;wheel.pressed=true;Input.parse_input_event(wheel)
	for frame in 360:
		await physics_frame
		camera.current=true
		if frame in [100,220,350]:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://artifacts/screenshots/castle_fire_%d.png"%frame)
			print("CASTLE_PREVIEW frame=",frame," intact=",castle.get_intact_count()," dynamic=",castle.get_dynamic_count()," fps=",Engine.get_frames_per_second()," mouth=",dragon.lava_breath.get_mouth_transform().origin)
	click.pressed=false;dragon._unhandled_input(click)
	castle.apply_blast(castle.global_position+Vector3(12,3,6),7.0,1000,Vector3(-1,0,-0.3))
	for frame in 180:
		await physics_frame
		camera.current=true
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://artifacts/screenshots/castle_ruins.png")
	castle.rebuild()
	for i in 8:await physics_frame
	var panel=world.get_node("RuntimeTuning")
	panel.show()
	panel._open_debug_section(&"scene")
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://artifacts/screenshots/castle_debug.png")
	world.queue_free()
	await process_frame
	quit()
