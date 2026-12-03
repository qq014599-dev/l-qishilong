extends SceneTree
var failures:=0
func _init() -> void:call_deferred("run")
func check(ok:bool,message:String) -> void:
	if not ok:failures+=1;push_error("MERGED_WORLD: "+message)
func run() -> void:
	var world=load("res://game/world/main.tscn").instantiate();root.add_child(world)
	for i in 60:await physics_frame
	check(world.has_node("Terrain3D") and world.has_node("MergedGrassland"),"mountains and surrounding grass must coexist")
	check(not world.has_node("Borders"),"old boundary walls must not prevent reaching outer grass")
	var castle=world.get_node("DestructibleCastle")
	check(is_equal_approx(float(castle.settings[&"castle_size"]),3.0),"outer castle must default to triple size")
	var ground=world.get_node("MergedGrassland")
	_check_mountain_outpost(world)
	check(not ground.mountain.has_point(Vector2(castle.position.x,castle.position.z)),"castle must stand in the outer grassland")
	check(absf(ground.get_ground_height(castle.position)-castle.position.y)<0.1,"castle must meet the grass floor")
	check(ground.get_ground_height(Vector3(256,0,-1800))>50,"central mountain height must remain intact")
	var hit:Dictionary=ground.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(-700,100,-1800),Vector3(-700,-20,-1800),1))
	check(not hit.is_empty() and absf(float(hit.position.y))<0.1,"outer grass must have real upward-facing collision")
	var squad=world.get_node("NPCSquad")
	var dragon=world.get_node("Dragon")
	for count in [10,100,500]:
		squad.configure(true,count)
		var forward:Vector3=-dragon.global_basis.z;forward.y=0;forward=forward.normalized()
		var minimum:=INF
		for i in count:
			var p:Vector3=squad.bodies[i].global_position
			minimum=minf(minimum,(p-dragon.global_position).dot(forward))
			check(absf(p.y-ground.get_ground_height(p)-squad.CUBE_SIZE*0.5-0.025)<0.1,"soldier must stand on actual merged terrain")
		check(minimum>60,"all spawned formations must be safely ahead of the dragon")
		var target:Vector3=squad.get_formation_target(0)
		dragon.global_position+=Vector3(10,0,0)
		check(target.is_equal_approx(squad.get_formation_target(0)),"deployed formations must not orbit or teleport with the dragon")
		dragon.global_position-=Vector3(10,0,0)
	var debug=world.get_node("SoldierFearDebug")
	debug._spins[&"fear_distance"].value=25
	debug.front_behavior._ensure_layout(squad)
	check(is_equal_approx(debug.front_behavior._keep,dragon.collision_shape.shape.radius+25),"front formation fear settings must update live")
	squad.configure(false,10)
	var flow=world.get_node("CharacterDragonFlow")
	flow._complete_mount();flow._begin_dismount()
	world.get_node("MergedWorld").travel_to(2)
	for i in 120:await physics_frame
	check(absf(dragon.global_position.x-(castle.position.x+125))<1,"queued travel should complete after dismounting")
	check(world.get_node("Player").global_position.distance_to(dragon.global_position)<35,"quick travel during dismount must not strand the player")
	print("MERGED_WORLD failures=",failures)
	world.queue_free();await process_frame;quit(1 if failures else 0)


func _check_mountain_outpost(world: Node) -> void:
	var outpost := world.get_node_or_null("MountainOutpost")
	check(outpost != null, "the mountain pass should load from the main scene")
	if outpost == null:
		return
	var terrain: Terrain3D = world.get_node("Terrain3D")
	for tile in [Vector2(-10, 8), Vector2(3, -54), outpost.LOOKOUT]:
		var trail: Vector3 = outpost.ground_at(tile)
		check(not terrain.data.get_control_auto(trail) and terrain.data.get_control_base_id(trail) == 0,
			"the routes and lookout should use the painted stone surface")
		check(terrain.data.get_color(trail).r < 0.98, "the stone trail should be tinted against the grassy edge")
		check(terrain.data.get_normal(trail).y > 0.72, "the center of the footpath should be walkable")
	var tower := outpost.get_node_or_null("RidgeWatchtower") as Node3D
	var lookout := outpost.get_node_or_null("ValleyLookout") as Node3D
	check(tower != null and lookout != null and outpost.has_node("TrailFork"),
		"the outpost should include the walk-in tower, lookout and route fork")
	var trees := outpost.get_node_or_null("RidgeWoodland") as MultiMeshInstance3D
	check(trees != null and trees.multimesh.instance_count >= 25, "the mountain sides should have woodland clusters")
	check(outpost.has_node("NorthHorizon") and outpost.has_node("WestHorizon"),
		"the view beyond the mountain and grassland should include distant terrain")
	if tower != null:
		var space := tower.get_world_3d().direct_space_state
		var floor_line := tower.global_position + Vector3.UP * 1.4
		var door := space.intersect_ray(PhysicsRayQueryParameters3D.create(floor_line + Vector3(0, 0, 6), floor_line, 1))
		var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(floor_line + Vector3(7, 0, 0), floor_line, 1))
		check(door.is_empty(), "the tower entrance must be open at walking height")
		check(not wall.is_empty() and tower.is_ancestor_of(wall.collider), "the tower walls should physically block movement")
