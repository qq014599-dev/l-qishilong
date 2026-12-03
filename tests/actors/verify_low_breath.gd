extends SceneTree
var failures := 0
func _init() -> void:
	call_deferred("_run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("LOW_BREATH: "+message)
func wheel(button: MouseButton, count: int = 1) -> void:
	for i in count:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = true
		Input.parse_input_event(event)
		await physics_frame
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
	var lava = dragon.lava_breath
	var skeleton: Skeleton3D = lava._skeleton
	for name in ["Neck","Neck1","Neck2","Neck3","Neck4","Head"]:
		var bone := skeleton.find_bone(name)
		print("NECK_GEOMETRY %s %s" % [name,skeleton.global_transform*skeleton.get_bone_global_rest(bone).origin])
	if not world.has_node("LowBreathDebug"):
		check(false,"wheel-controlled low neck extension must exist without replacing old fire")
		world.queue_free()
		await process_frame
		quit(1)
		return
	var low = world.get_node("LowBreathDebug")
	var observed := {"links":[],"body":{},"min_ratio":1.0,"max_ratio":1.0,"body_error":0.0,"positions":[]}
	lava._aim_modifier.modification_processed.connect(func() -> void:
		observed.links = []
		observed.body = {}
		for i in range(low.modifier.bones.size()-1):
			var a: Vector3 = skeleton.global_transform*skeleton.get_bone_global_pose(low.modifier.bones[i]).origin
			var b: Vector3 = skeleton.global_transform*skeleton.get_bone_global_pose(low.modifier.bones[i+1]).origin
			observed.links.append(a.distance_to(b))
		for i in skeleton.get_bone_count():
			if i not in low.modifier.bones:
				observed.body[i] = skeleton.get_bone_pose(i))
	low.modifier.modification_processed.connect(func() -> void:
		observed.positions = []
		for bone in low.modifier.bones:
			observed.positions.append(skeleton.global_transform*skeleton.get_bone_global_pose(bone).origin)
		for i in observed.links.size():
			var a: Vector3 = skeleton.global_transform*skeleton.get_bone_global_pose(low.modifier.bones[i]).origin
			var b: Vector3 = skeleton.global_transform*skeleton.get_bone_global_pose(low.modifier.bones[i+1]).origin
			var ratio: float = a.distance_to(b)/maxf(observed.links[i],0.001)
			observed.min_ratio = minf(observed.min_ratio,ratio)
			observed.max_ratio = maxf(observed.max_ratio,ratio)
		for i in observed.body:
			var before_pose: Transform3D = observed.body[i]
			var after_pose := skeleton.get_bone_pose(i)
			# Compare the actual local pose components. Quaternion angle_to uses
			# acos and can report ~0.001 radians even for identical float bases.
			var error := before_pose.origin.distance_to(after_pose.origin)+before_pose.basis.x.distance_to(after_pose.basis.x)+before_pose.basis.y.distance_to(after_pose.basis.y)+before_pose.basis.z.distance_to(after_pose.basis.z)
			observed.body_error = maxf(observed.body_error,error))
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	check(low.amount==0.0,"unmounted wheel must not activate low breath")
	world.get_node("CharacterDragonFlow")._complete_mount()
	dragon.set_process_input(false)
	dragon.set_process_unhandled_input(false)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	dragon._unhandled_input(click)
	for frame in 100:
		await physics_frame
	var before: Transform3D = lava.get_mouth_transform()
	var zoom: float = dragon.spring_arm.spring_length
	await wheel(MOUSE_BUTTON_WHEEL_UP,8)
	for frame in 160:
		await physics_frame
	var after: Transform3D = lava.get_mouth_transform()
	print("LOW_BREATH_HEIGHT before=%.3f after=%.3f pitch=%.3f amount=%.2f" % [before.origin.y,after.origin.y,(-after.basis.z).y,low.amount])
	print("LOW_GEOMETRY ground=%.2f positions=%s links=%s" % [low.ground_height,observed.positions,observed.links])
	print("LOW_SKELETON link_ratios=%.3f..%.3f body_error=%.7f" % [observed.min_ratio,observed.max_ratio,observed.body_error])
	check(low.amount>0.99 and low.get_zoom_fraction()==0.0,"wheel forward must lower the head without pulling back")
	check(after.origin.y<before.origin.y-1.0,"neck pose must lower the real dragon mouth, not just the particles")
	check(after.origin.y>0.65 and after.origin.y<2.5,"flat-ground nozzle should approach soldier height without entering the ground")
	check(absf((-after.basis.z).y)<0.08,"lowered dragon must breathe forward instead of steeply downward")
	check(is_equal_approx(dragon.spring_arm.spring_length,zoom),"aim wheel must not also change camera zoom")
	# User requested a longer, shallower low neck. Stretch stays bounded to the
	# explicit new setting; root/body/skull scaling must not change.
	check(observed.min_ratio>0.99 and observed.max_ratio<=float(low.settings[&"low_stretch"])+0.02,"neck extension must remain within the configured range")
	check(observed.body_error<0.001,"low neck must not alter body, leg or wing poses")
	var body_yaw: float = dragon.rotation.y
	var old_direction: Vector3 = -after.basis.z
	dragon._apply_camera_motion(Vector2(-200,0))
	for frame in 90:
		await physics_frame
	var turned: Vector3 = -lava.get_mouth_transform().basis.z
	check(turned.dot(old_direction)<0.95,"lowered head must still turn sideways with mouse aim")
	check(absf(angle_difference(body_yaw,dragon.rotation.y))<0.02,"sideways low aim must not rotate the stationary body")
	var start_position: Vector3 = dragon.global_position
	var walk := InputEventKey.new()
	walk.physical_keycode = KEY_W
	walk.keycode = KEY_W
	walk.pressed = true
	Input.parse_input_event(walk)
	for frame in 35:
		await physics_frame
	check(dragon.global_position.distance_to(start_position)>0.5,"low breath must allow walking")
	check("Trot_Forward" in String(dragon.current_action) or "Walk_Forward" in String(dragon.current_action),"walking animation must keep running under low neck")
	check(lava.is_active(),"walking must not interrupt held low breath")
	walk.pressed = false
	Input.parse_input_event(walk)
	await wheel(MOUSE_BUTTON_WHEEL_DOWN,7)
	for frame in 160:
		await physics_frame
	check(low.amount==0.0 and low.get_zoom_fraction()==0.0 and low.modifier.pose_weight<0.01,"reverse scroll must stop at the middle before zooming out")
	await wheel(MOUSE_BUTTON_WHEEL_DOWN,6)
	check(low.amount==0.0 and low.get_zoom_fraction()>0.8,"backward scroll from neutral must zoom without lowering")
	await wheel(MOUSE_BUTTON_WHEEL_UP,6)
	check(low.amount==0.0 and low.get_zoom_fraction()==0.0,"forward scroll must return from zoom to neutral first")
	await wheel(MOUSE_BUTTON_WHEEL_UP,3)
	click.pressed = false
	dragon._unhandled_input(click)
	for frame in 160:
		await physics_frame
	check(low.amount==0.0 and low.modifier.pose_weight<0.01,"release must return from low neck and reset the next hold")
	check(not lava.is_active(),"release must still stop normal breath")
	low.enabled = false
	click.pressed = true
	dragon._unhandled_input(click)
	await wheel(MOUSE_BUTTON_WHEEL_DOWN,4)
	check(low.amount==0.0 and low.get_zoom_fraction()>0.0,"turning off low neck must leave rear zoom usable")
	click.pressed = false
	dragon._unhandled_input(click)
	check(low.get_zoom_fraction()==0.0,"releasing fire must immediately reset the next hold to neutral")
	dragon.set_process_unhandled_input(true)
	var before_zoom: float = dragon.spring_arm.spring_length
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	check(dragon.spring_arm.spring_length>before_zoom,"wheel outside breath must retain original camera zoom")
	print("LOW_BREATH failures=%d" % failures)
	world.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
