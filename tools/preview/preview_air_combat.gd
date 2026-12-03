extends SceneTree
func _init() -> void:call_deferred("run")
func run() -> void:
	var world=load("res://game/world/main.tscn").instantiate();world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"));root.add_child(world)
	for i in 65:await physics_frame
	world.get_node("MergedWorld").travel_to(2)
	world.get_node("CharacterDragonFlow")._complete_mount()
	var dragon=world.get_node("Dragon");var air=world.get_node("FlightCombatDebug")
	world.get_node("ReferenceFireDebug").set_mode(1)
	world.get_node("ReferenceFireDebug").apply_setting(&"ref_range",65)
	dragon.global_position.y=50;dragon.flight_mode=true;dragon.action_locked=false;dragon.flight_elapsed_time=8
	air.set_hover(true)
	dragon.camera_pitch=-0.6;dragon._update_camera_pivot_rotation()
	for path in ["UI","InteractionHUD","RuntimeTuning","Dragon/HUD"]:world.get_node(path).hide()
	var click:=InputEventMouseButton.new();click.button_index=MOUSE_BUTTON_RIGHT;click.pressed=true;dragon._unhandled_input(click)
	for i in 150:await physics_frame
	await RenderingServer.frame_post_draw;root.get_texture().get_image().save_png("res://artifacts/screenshots/air_hover_breath.png")
	print("AIR_PREVIEW sink=",dragon.velocity.y," marker=",air._marker.visible," mouth=",-dragon.lava_breath.get_mouth_transform().basis.z)
	click.pressed=false;dragon._unhandled_input(click)
	for i in 80:await physics_frame
	world.get_node("RuntimeTuning").show();world.get_node("RuntimeTuning")._open_debug_section(&"flight")
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw;root.get_texture().get_image().save_png("res://artifacts/screenshots/air_combat_debug.png")
	world.queue_free();await process_frame;quit()
