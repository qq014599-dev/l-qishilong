extends SceneTree

var failures := 0

func _init() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("MELEE: " + message)

func run() -> void:
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	for i in 45:
		await physics_frame
	world.get_node("MergedWorld").travel_to(2)
	var squad = world.get_node("NPCSquad")
	var panel = world.get_node("RuntimeTuning")
	var debug = world.get_node("SoldierFearDebug")
	var melee = debug.melee
	check(debug.mode == 3, "showing soldiers should default to the two-sided battle")
	panel._npc_count_buttons[10].pressed.emit()
	check(squad.get_active_count() == 10 and melee._living == [5, 5], "the preset must split evenly between armies")
	check(squad.bodies[0].global_position.distance_to(squad.bodies[5].global_position) > 9.0, "armies must deploy apart")
	if DisplayServer.get_name() != "headless":
		var blue: Color = squad.visuals.multimesh.get_instance_color(0)
		var red: Color = squad.visuals.multimesh.get_instance_color(5)
		check(blue.b > blue.r and red.r > red.b, "the live instance colors must distinguish the armies")
	for i in 300:
		await physics_frame
	check(melee.strikes > 10 and melee.casualties[0] > 0 and melee.casualties[1] > 0, "both armies must fight and suffer actual losses")
	var fallen: int = squad.melee_down.keys()[0] if not squad.melee_down.is_empty() else -1
	if fallen >= 0:
		var at: Vector3 = squad.bodies[fallen].global_position
		for i in 20:
			await physics_frame
		check(squad.bodies[fallen].collision_layer == 0 and squad.bodies[fallen].global_position.is_equal_approx(at),
			"defeated soldiers must remain down without blocking survivors")
	print("MELEE_SMALL strikes=", melee.strikes, " casualties=", melee.casualties)
	panel._npc_count_buttons[500].pressed.emit()
	check(melee.casualties == [0, 0] and squad.melee_down.is_empty() and melee._living == [250, 250], "changing the preset must redeploy and reset both sides")
	var samples: Array[float] = []
	for i in 180:
		await physics_frame
		samples.append(squad.last_tick_ms)
	samples.sort()
	check(melee.strikes > 0 and squad.visuals.multimesh.instance_count == 500, "500 troops must engage using the existing instance budget")
	print("MELEE_LARGE strikes=", melee.strikes, " casualties=", melee.casualties, " cpu_p95_ms=", samples[170])
	panel._npc_count_buttons[10].pressed.emit()
	for i in [1, 2, 3, 4, 6, 7, 8, 9]:
		melee._fall(squad, i)
	var blue_body: RigidBody3D = squad.bodies[0]
	var red_body: RigidBody3D = squad.bodies[5]
	var axis: Vector3 = melee._axis
	red_body.global_position = blue_body.global_position + axis.cross(Vector3.UP) * 28.0
	melee._rally[0] = blue_body.global_position
	melee._rally[5] = red_body.global_position
	for i in 100:
		await physics_frame
	check(blue_body.global_position.distance_to(red_body.global_position) < 23.0, "scattered survivors must pursue enemies beyond the local search range")
	squad.fire_down[5] = true
	squad._knocked[5] = 0.0
	for i in 15:
		await physics_frame
	check(melee._living == [1, 0], "permanent fire casualties must not count as living soldiers")
	debug.set_mode(2)
	check(squad.formation_behavior == debug.front_behavior and squad.melee_down.is_empty(), "the old formation must remain selectable with fresh troops")
	print("MELEE failures=", failures)
	world.queue_free()
	await process_frame
	quit(1 if failures else 0)
