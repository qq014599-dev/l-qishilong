extends SceneTree
func _init() -> void:call_deferred("run")
func run() -> void:
	var world=load("res://game/world/main.tscn").instantiate();root.add_child(world)
	for i in 50:await physics_frame
	for path in ["UI","InteractionHUD","RuntimeTuning","Dragon/HUD"]:world.get_node(path).hide()
	var camera:=Camera3D.new();world.add_child(camera)
	camera.far=12000;camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.size=4000
	camera.position=Vector3(2400,2900,2200);camera.look_at(Vector3(350,0,-600));camera.current=true
	for i in 6:await process_frame
	await RenderingServer.frame_post_draw;root.get_texture().get_image().save_png("res://artifacts/screenshots/merged_world_overview.png")
	world.get_node("MergedWorld").travel_to(2)
	var squad=world.get_node("NPCSquad");squad.configure(true,500)
	var dragon=world.get_node("Dragon")
	camera.projection=Camera3D.PROJECTION_PERSPECTIVE;camera.fov=65
	camera.position=dragon.global_position+Vector3(160,150,150);camera.look_at(dragon.global_position+Vector3(-100,0,0));camera.current=true
	for i in 15:await physics_frame
	await RenderingServer.frame_post_draw;root.get_texture().get_image().save_png("res://artifacts/screenshots/merged_world_formations.png")
	print("MERGED_PREVIEW done castle_scale=",world.get_node("DestructibleCastle").settings[&"castle_size"]," soldiers=",squad.get_active_count())
	world.queue_free();await process_frame;quit()
