extends SceneTree

var failures := 0

func _init() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("FORCE_FIELD: " + message)

func run() -> void:
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"))
	root.add_child(world)
	for i in 60:
		await physics_frame
	var fire = world.get_node("ReferenceFireDebug")
	var castle = world.get_node("DestructibleCastle")
	var dragon = world.get_node("Dragon")
	var video: MultiMeshInstance3D = fire.jet
	check(not world.has_node("HipFireDebug") and not dragon.lava_breath.is_physics_processing(), "retired effects must not run")
	fire.set_mode(fire.VOLUME)
	fire.set_physics_process(false)
	castle.set_physics_process(false)
	var settings: Dictionary = fire.get_active_settings()
	var jet = fire.jet
	var mouth := Transform3D(Basis(Vector3.UP, PI / 2.0), castle.global_position + Vector3(57, 15, 21))
	var exclude: Array[RID] = [dragon.get_rid()]
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = castle.global_position + Vector3(58, 23, 44)
	camera.look_at(castle.global_position + Vector3(48, 16, 21))
	camera.make_current()
	for path in ["UI", "InteractionHUD", "RuntimeTuning", "Dragon/HUD"]:
		world.get_node(path).hide()
	var costs: Array[float] = []
	for i in 155:
		await physics_frame
		jet.advance(1.0 / 60.0, true, mouth, Vector3.ZERO, settings, exclude)
		costs.append(jet.update_ms)
	costs.sort()
	check(jet.get_jet_count() > 0 and not jet.get_damage_segments().is_empty(), "volume jet must expose live collision samples")
	check(jet.get_impact_count() > 0, "volume jet must hit the physical wall")
	check(jet.multimesh.visible_instance_count <= int(settings[&"volume_budget"]), "render volume count must remain capped")
	var smoke := 0
	var curling := 0
	for packet in jet.particles:
		if packet.kind == 1 and packet.age > 0.5:
			smoke += 1
			if absf(packet.position.z - mouth.origin.z) > 0.6:
				curling += 1
	check(smoke > 0 and curling > 0, "impact gas must spread sideways and survive long enough to cool into smoke")
	print("FORCE_FIELD hot=", jet.get_jet_count(), " impact=", jet.get_impact_count(), " visible=", jet.multimesh.visible_instance_count,
		" cooling=", smoke, " cpu_p95_ms=", costs[147])
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://artifacts/work/reference_perf_work/force_field_preview.png")
	fire.set_mode(fire.VIDEO)
	check(fire.jet == video and video.visible and not jet.visible and jet.particles.is_empty(), "switching must restore video and clear the old jet")
	fire.set_mode(fire.VOLUME)
	check(fire.jet == jet and jet.visible and not video.visible, "volume should reactivate without a second visible jet")
	dragon.lava_breath._delay = 0.09
	dragon.lava_breath._remaining = 0.015
	fire._physics_process(0.1)
	fire._physics_process(0.1)
	check(jet.get_jet_count() == 2 and not dragon.lava_breath.is_active(), "a partial burst must only emit within its active time")
	dragon._handle_key(KEY_R)
	check(jet.particles.is_empty() and jet.get_damage_segments().is_empty(), "R must clear the active stream and stale damage packets")
	if DisplayServer.get_name() != "headless":
		dragon.global_position = castle.global_position + Vector3(70, 35, 0)
		world.get_node("CharacterDragonFlow")._complete_mount()
		dragon.flight_mode = true
		fire.set_physics_process(true)
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_RIGHT
		press.pressed = true
		dragon._unhandled_input(press)
		for i in 55:
			await physics_frame
		check(dragon.lava_held and jet.get_jet_count() > 0, "mounted right hold must emit the selected volume jet in flight")
		press.pressed = false
		dragon._unhandled_input(press)
		check(not dragon.lava_breath.is_active(), "releasing right mouse must stop new emission")
	print("FORCE_FIELD failures=", failures)
	world.queue_free()
	await process_frame
	quit(1 if failures else 0)
