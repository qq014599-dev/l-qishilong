extends SceneTree
var failures := 0
func _init() -> void:
	call_deferred("_run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("NECK_EXTENSION: "+message)
func _run() -> void:
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"))
	root.add_child(world)
	for frame in 75:
		await physics_frame
	world.get_node("MergedWorld").travel_to(2)
	for frame in 35:
		await physics_frame
	var dragon = world.get_node("Dragon")
	var low = world.get_node("LowBreathDebug")
	var skeleton: Skeleton3D = dragon.lava_breath._skeleton
	var observed := {"length":0.0,"root":Vector3.ZERO,"head":Vector3.ZERO,"local":{}}
	low.modifier.modification_processed.connect(func() -> void:
		observed.length = 0.0
		for i in range(low.modifier.bones.size()-1):
			var a: Vector3 = skeleton.global_transform*skeleton.get_bone_global_pose(low.modifier.bones[i]).origin
			var b: Vector3 = skeleton.global_transform*skeleton.get_bone_global_pose(low.modifier.bones[i+1]).origin
			observed.length += a.distance_to(b)
		observed.root = skeleton.global_transform*skeleton.get_bone_global_pose(low.modifier.bones[0]).origin
		observed.head = skeleton.global_transform*skeleton.get_bone_global_pose(low.modifier.bones.back()).origin
		for bone in low.modifier.bones:
			observed.local[bone] = skeleton.get_bone_pose_position(bone))
	await physics_frame
	var normal_length: float = observed.length
	var normal_positions: Dictionary = observed.local.duplicate()
	world.get_node("CharacterDragonFlow")._complete_mount()
	dragon.set_process_input(false)
	dragon.set_process_unhandled_input(false)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	dragon._unhandled_input(click)
	for frame in 80:
		await physics_frame
	for i in 8:
		var scroll := InputEventMouseButton.new()
		scroll.button_index = MOUSE_BUTTON_WHEEL_UP
		scroll.pressed = true
		Input.parse_input_event(scroll)
	for frame in 150:
		await physics_frame
	var offset: Vector3 = observed.head-observed.root
	var horizontal := Vector2(offset.x,offset.z).length()
	var mouth: Transform3D = dragon.lava_breath.get_mouth_transform()
	print("NECK_EXTENSION shape length=%.3f normal=%.3f forward=%.3f drop=%.3f mouth_y=%.3f" % [observed.length,normal_length,horizontal,-offset.y,mouth.origin.y])
	check(horizontal>4.5,"lowered neck must reach forward instead of folding almost vertically")
	check(absf(offset.y)/maxf(horizontal,0.01)<1.35,"neck slope must form a shallower forward arc")
	check(observed.length>normal_length*1.2 and observed.length<normal_length*1.8,"extension must be visible and bounded")
	check(mouth.origin.y>0.65 and mouth.origin.y<2.2 and absf((-mouth.basis.z).y)<0.08,"longer neck must keep a low horizontal nozzle")
	for frame in 180:
		await physics_frame
	check(observed.length<normal_length*1.8,"holding for more frames must not accumulate extra length")
	click.pressed = false
	dragon._unhandled_input(click)
	for frame in 160:
		await physics_frame
	check(absf(observed.length-normal_length)<0.02,"release must restore normal neck length")
	for bone in normal_positions:
		check(Vector3(observed.local[bone]).distance_to(normal_positions[bone])<0.001,"release must restore authored bone offsets")
	print("NECK_EXTENSION failures=%d" % failures)
	world.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
