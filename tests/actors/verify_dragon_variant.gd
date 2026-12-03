extends SceneTree

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var flintscale := "--flintscale" in OS.get_cmdline_user_args()
	var scene := "res://game/world/flintscale_world.tscn" if flintscale else "res://game/world/main.tscn"
	var world: Node = load(scene).instantiate()
	root.add_child(world)
	var original: Node = load("res://game/actors/dragon/dragon.tscn").instantiate()
	original.position = Vector3(0, 500, 0)
	root.add_child(original)
	await process_frame

	var dragon: Node = world.get_node("Dragon")
	if flintscale:
		_check(dragon.get_node("VisualRoot").get_child(0).scene_file_path == "res://assets/dragons/flintscale.glb",
			"The third dragon scene should supply the playable dragon.")
		var workshop := world.get_node("DragonWorkshop")
		workshop.open()
		await process_frame
		_check(workshop._preview.model_scene.resource_path == "res://assets/dragons/flintscale.glb",
			"The third dragon should also appear in the workshop.")
		_check(workshop.profile_path == "user://flintscale_shape.cfg", "Each dragon should have its own workshop profile.")
		workshop._close()
	var mount: DragonMount = dragon.get_node("DragonMountComponent")
	var original_mount: DragonMount = original.get_node("DragonMountComponent")
	var baseline: Vector3 = original_mount.get_mount_interaction_debug_data()[&"dragon_visual_size"]
	var size: Vector3 = mount.get_mount_interaction_debug_data()[&"dragon_visual_size"]
	_check(size.x >= baseline.x * 1.45 and size.z >= baseline.z * 1.35,
		"The world dragon needs a larger wingspan and body length.")
	_check(_neck_length(dragon) >= _neck_length(original) * 1.5, "The animated neck needs longer bones.")
	_check(mount.is_seat_ready() and original_mount.is_seat_ready(), "Both dragons need an animated rider seat.")
	var player: AnimationPlayer = dragon.animation_player
	_check(player != null and player.has_animation(&"WD_C_Idle"), "The new dragon needs the shared locomotion animations.")
	original.queue_free()

	var flow: Node = world.get_node("CharacterDragonFlow")
	for frame in 150:
		await physics_frame
		if flow._can_begin_mount():
			break
	_check(flow._can_begin_mount(), "The rider should be able to mount from the starting area.")
	_press_e()
	for frame in 360:
		await physics_frame
		if flow.mounted:
			break
	_check(flow.mounted, "The normal E input should complete the mount sequence.")
	if flow.mounted:
		_check(flow.player.global_position.distance_to(mount.get_rider_seat().global_position) < 0.1,
			"The rider should follow the new dragon's seat.")
		_press_e()
		for frame in 120:
			await physics_frame
			if flow.mount_state == flow.MountState.ON_FOOT:
				break
		_check(flow.mount_state == flow.MountState.ON_FOOT, "E should dismount safely on the ground.")

	print("DRAGON_VARIANT original=", baseline, " new=", size, " failures=", failures)
	world.queue_free()
	await process_frame
	quit(1 if failures else 0)


func _neck_length(dragon: Node) -> float:
	var skeleton := dragon.get_node("VisualRoot").find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var length := 0.0
	for name in ["Neck1", "Neck2", "Neck3", "Neck4", "Head"]:
		var bone := skeleton.find_bone(name)
		if bone < 0:
			return 0.0
		length += skeleton.get_bone_rest(bone).origin.length()
	return length


func _press_e() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = true
	Input.parse_input_event(key)
	key = key.duplicate() as InputEventKey
	key.pressed = false
	Input.parse_input_event(key)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("DRAGON_VARIANT " + message)
