extends SceneTree
func _init() -> void:
	call_deferred("_run")
func _run() -> void:
	var world = load("res://game/world/main.tscn").instantiate()
	root.add_child(world)
	for i in 30:
		await physics_frame
	var squad = world.get_node("NPCSquad")
	var player = world.get_node("Player")
	squad.configure(true,10)
	squad.set_physics_process(false)
	if not squad.has_method("get_march_speed"):
		push_error("NPC_SPEED: soldier speed must follow the player's walking setting")
		world.queue_free()
		await process_frame
		quit(1)
		return
	for speed in [2.0, 4.5, 0.0]:
		player.walk_speed = speed
		assert(is_equal_approx(squad.get_march_speed(),speed), "walk speed must apply live")
		var before: Vector3 = squad.bodies[0].global_position
		world.get_node("Dragon").global_position.x += 20
		squad.reset_dragon_motion()
		squad._physics_process(1.0/60.0)
		var displacement: Vector3 = squad.bodies[0].global_position-before
		displacement.y = 0
		assert(displacement.length() <= speed/60.0 + 0.001, "chasing and separation must obey player walk speed")
	print("NPC_SPEED failures=0 live_walk=2,4.5,0")
	world.queue_free()
	await process_frame
	quit()
