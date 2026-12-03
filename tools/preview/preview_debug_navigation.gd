extends SceneTree
func _init() -> void:call_deferred("run")
func run() -> void:
	var world=load("res://game/world/main.tscn").instantiate()
	root.add_child(world)
	for i in 50:await physics_frame
	var panel=world.get_node("RuntimeTuning")
	var nav=world.get_node("DebugNavigation")
	panel._toggle_panel()
	for page in [&"general",&"camera",&"lava",&"scene",&"battlefield_environment"]:
		nav.select_page(page)
		for i in 5:await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://artifacts/screenshots/debug_ui_%s.png"%page)
		print("DEBUG_PREVIEW ",page," size=",panel._panel.size," scroll=",panel._scroll.size)
	world.queue_free();await process_frame;quit()
