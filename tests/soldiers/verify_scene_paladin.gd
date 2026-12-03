extends SceneTree
var failures := 0
func _init() -> void:
	call_deferred("_run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("SCENE_PALADIN: " + message)
func _run() -> void:
	if not ResourceLoader.exists("res://game/world/main.tscn"):
		check(false, "main world is missing")
		quit(1)
		return
	var world = load("res://game/world/main.tscn").instantiate()
	root.add_child(world)
	for i in 30:
		await physics_frame
	check(world.has_node("Terrain3D"), "central mountain must stay loaded")
	check(world.has_node("MergedGrassland"), "merged world needs a physical grassland")
	var travel = world.get_node("MergedWorld")
	travel.travel_to(travel.Location.CASTLE)
	var squad = world.get_node("NPCSquad")
	squad.configure(true, 500)
	check(squad.visuals.multimesh.mesh is ArrayMesh, "soldiers must use the supplied knight mesh")
	var mat = squad.visuals.multimesh.mesh.surface_get_material(0)
	check(mat is StandardMaterial3D and mat.albedo_texture != null, "knight material must have the supplied texture")
	check(squad.visuals.multimesh.visible_instance_count == 500, "all 500 knights must be instanced")
	for i in 12:
		await physics_frame
	var ground = world.get_node("MergedGrassland")
	var point: Vector3 = squad.bodies[0].global_position
	check(absf(point.y - ground.get_ground_height(point) - squad.CUBE_SIZE * 0.5 - 0.025) < 0.1, "knights must stand on the merged terrain")
	var panel = world.get_node("RuntimeTuning")
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F10
	event.ctrl_pressed = true
	event.pressed = true
	panel._input(event)
	for i in 4:
		await process_frame
	check(panel._panel.visible and panel._debug_section == &"scene", "Ctrl+F0 alias must open scene controls")
	check(panel._scene_buttons[2].button_pressed, "scene controls must show the current location")
	event.physical_keycode = KEY_0
	panel._input(event)
	check(not panel._panel.visible, "Ctrl+0 must also toggle the scene controls")
	for location in [travel.Location.MOUNTAIN, travel.Location.CASTLE]:
		panel._scene_buttons[location].pressed.emit()
		for i in 15:
			await physics_frame
		check(travel.current_location == location, "scene button must travel to the corresponding location")
		check(world.get_node("NPCSquad") == squad and squad.get_active_count() == 500, "travel must preserve the squad and its selected count")
	print("SCENE_PALADIN failures=%d" % failures)
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
