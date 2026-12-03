extends SceneTree

var failures := 0

func _init() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("NPC_VERIFY: " + message)

func _run() -> void:
	if not ResourceLoader.exists("res://game/combat/soldiers/npc_squad.gd"):
		check(false, "dragon needs a surrounding soldier formation system")
		quit(1)
		return
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"))
	root.add_child(world)
	for frame in 120:
		await physics_frame
	var squad = world.get_node("NPCSquad")
	var dragon = world.get_node("Dragon")
	var panel = world.get_node("RuntimeTuning")
	# This regression checks the preserved rectangular formation explicitly.
	world.get_node("SoldierFearDebug").set_mode(0)
	check(not squad.enabled and squad.get_active_count() == 0, "soldiers must initially be hidden")
	# A large isolated floor makes collision and formation assertions independent
	# of terrain rocks, grass and asynchronous terrain collision patch loading.
	var floor_body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(300, 1, 300)
	collision.shape = shape
	floor_body.add_child(collision)
	world.add_child(floor_body)
	var origin: Vector3 = dragon.global_position + Vector3.UP * 45.0
	floor_body.global_position = origin - Vector3.UP * 0.5
	dragon.global_position = origin
	dragon.set_physics_process(false)
	squad.set_terrain_source(null)
	for frame in 2:
		await physics_frame
	var toggle := InputEventKey.new()
	toggle.physical_keycode = KEY_F2
	toggle.ctrl_pressed = true
	toggle.pressed = true
	panel._input(toggle)
	for frame in 4:
		await process_frame
	check(panel._panel.visible, "Ctrl+F2 must open soldier controls")
	check(absf(panel._scroll.scroll_vertical - panel._npc_heading.position.y) < 8.0, "Ctrl+F2 must focus the soldier section")
	for count in [10, 100, 500]:
		panel._npc_count_buttons[count].pressed.emit()
		for frame in 3:
			await physics_frame
		check(squad.enabled and squad.get_active_count() == count, "preset button must spawn exactly %d soldiers" % count)
		check(squad.visuals.multimesh.visible_instance_count == count, "draw count must match active colliders")
		var unique := {}
		for i in count:
			var body: RigidBody3D = squad.bodies[i]
			check(body.get_node("Collision").shape is BoxShape3D, "every placeholder needs a real box collision volume")
			unique[Vector2i(roundi(body.position.x * 10), roundi(body.position.z * 10))] = true
		check(unique.size() == count, "formation positions must not overlap at spawn")
		var columns := 10 if count == 500 else 5
		var a: Vector3 = squad.get_formation_target(0)
		var b: Vector3 = squad.get_formation_target(1)
		var c: Vector3 = squad.get_formation_target(2)
		var next_row: Vector3 = squad.get_formation_target(columns)
		check((b - a).distance_to(c - b) < 0.001, "formation columns must lie on a straight grid")
		check(absf((next_row - a).dot(b - a)) < 0.001, "formation rows and columns must be perpendicular")
	panel._toggle_panel()
	var first: Vector3 = squad.bodies[0].global_position
	for frame in 90:
		await physics_frame
	check(squad.bodies[0].global_position.distance_to(first) > 0.4, "soldiers must move around the dragon")
	print("NPC_500 tick_ms=%.2f" % squad.last_tick_ms)
	var target_before: Vector3 = squad.get_formation_target(0)
	dragon.global_position += Vector3(12, 0, 0)
	var target_after: Vector3 = squad.get_formation_target(0)
	check(target_after.distance_to(target_before + Vector3(12, 0, 0)) < 0.01, "formations must follow dragon XZ translation")
	# Crossing the actual capsule through one box must kick it, even when the
	# entire contact happens between physics frames.
	squad.configure(true, 10)
	for frame in 3:
		await physics_frame
	var victim: RigidBody3D = squad.bodies[0]
	var contact := Vector3(victim.global_position.x, origin.y, victim.global_position.z)
	dragon.global_position = contact - Vector3(15, 0, 0)
	squad.reset_dragon_motion()
	dragon.global_position = contact + Vector3(15, 0, 0)
	await physics_frame
	await physics_frame
	print("NPC_CONTACT knocked=%d victim_frozen=%s velocity=%s" % [squad.get_knocked_count(), victim.freeze, victim.linear_velocity])
	check(squad.get_knocked_count() > 0 and not victim.freeze, "dragon swept collision volume must knock a soldier into rigid-body flight")
	var start_y: float = victim.global_position.y
	for frame in 12:
		await physics_frame
	check(victim.global_position.y > start_y + 0.15, "knockback must visibly launch the cube above the floor")
	for frame in 330:
		await physics_frame
	check(victim.freeze and not squad._knocked.has(0), "landed soldiers must recover and return to marching")
	# A dragon above the battlefield must not hit a ground unit via XZ alone.
	squad.configure(true, 10)
	victim = squad.bodies[0]
	contact = Vector3(victim.global_position.x, origin.y + 70, victim.global_position.z)
	dragon.global_position = contact - Vector3(15, 0, 0)
	squad.reset_dragon_motion()
	dragon.global_position = contact + Vector3(15, 0, 0)
	for frame in 3:
		await physics_frame
	check(squad.get_knocked_count() == 0, "high flight must not knock ground soldiers")
	for count in [500, 10, 100, 500]:
		squad.configure(true, count)
		squad.configure(false, count)
		check(squad.get_active_count() == 0 and squad.visuals.multimesh.visible_instance_count == 0, "hide must remove all soldier rendering")
		for body in squad.bodies:
			check(body.collision_layer == 0 and body.freeze, "hidden pooled bodies must not collide or simulate")
	check(squad.bodies.size() <= 500, "switching counts must reuse a bounded body pool")
	print("NPC_VERIFY failures=%d pool=%d" % [failures, squad.bodies.size()])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
