extends SceneTree
var failures:=0
func _init() -> void:call_deferred("run")
func check(ok:bool,message:String) -> void:
	if not ok:failures+=1;push_error("AIR_CAMERA: "+message)
func click(dragon:Node,pressed:bool) -> void:
	var event:=InputEventMouseButton.new();event.button_index=MOUSE_BUTTON_RIGHT;event.pressed=pressed;dragon._unhandled_input(event)
func run() -> void:
	var world=load("res://game/world/main.tscn").instantiate();world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"));root.add_child(world)
	for i in 70:await physics_frame
	world.get_node("CharacterDragonFlow")._complete_mount()
	world.get_node("ReferenceFireDebug").set_mode(1)
	var dragon=world.get_node("Dragon");var air=world.get_node("FlightCombatDebug")
	dragon.global_position.y+=400;dragon.flight_mode=true;dragon.flight_elapsed_time=8;dragon.action_locked=false
	var key:=InputEventKey.new();key.keycode=KEY_W;key.physical_keycode=KEY_W;key.pressed=true;Input.parse_input_event(key)
	for i in 90:await physics_frame
	await process_frame
	var original:Camera3D=root.get_camera_3d()
	var position_before:Vector3=original.global_position
	var basis_before:Basis=original.global_basis
	var initial_length:float=dragon.spring_arm.spring_length
	click(dragon,true)
	check(root.get_camera_3d()==original,"press must keep the same active flying camera")
	check(root.get_camera_3d().global_position.distance_to(position_before)<0.01,"press must not teleport the view")
	check(root.get_camera_3d().global_basis.is_equal_approx(basis_before),"press must not reset the viewing direction")
	var max_step:=0.0;var previous:Vector3=original.global_position-dragon.global_position
	for i in 90:
		await physics_frame;await process_frame
		var relative:Vector3=original.global_position-dragon.global_position
		max_step=maxf(max_step,relative.distance_to(previous));previous=relative
		check(root.get_camera_3d()==original,"held fire must retain the original camera")
	check(dragon.spring_arm.spring_length>initial_length+10,"held fire must pull the flying camera back")
	check(max_step<6,"pullback must be continuous, with no large one-frame jump")
	dragon._apply_camera_motion(Vector2(220,80))
	for i in 30:await physics_frame
	var before_release:Basis=original.global_basis
	click(dragon,false)
	check(root.get_camera_3d()==original,"release must keep the same camera")
	check(original.global_basis.is_equal_approx(before_release),"release must not snap to the retained flight heading")
	for i in 110:await physics_frame
	check(absf(dragon.spring_arm.spring_length-initial_length)<0.1,"release must restore the previous flying distance")
	# Interrupt a return with another press; it must continue from the current view.
	click(dragon,true)
	for i in 20:await physics_frame
	click(dragon,false)
	for i in 5:await physics_frame
	position_before=original.global_position
	click(dragon,true)
	check(root.get_camera_3d()==original and original.global_position.distance_to(position_before)<0.01,"rapid re-press must not restart the camera")
	click(dragon,false)
	for i in 110:await physics_frame
	click(dragon,true)
	for i in 20:await physics_frame
	click(dragon,false)
	# Ordinary view controls must still work during the smooth return.
	var wheel:=InputEventMouseButton.new();wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN;wheel.pressed=true;Input.parse_input_event(wheel)
	for i in 110:await physics_frame
	check(absf(dragon.spring_arm.spring_length-initial_length-dragon.dragon_size_multiplier)<0.1,"normal wheel zoom during return must not be discarded")
	click(dragon,true)
	for i in 20:await physics_frame
	click(dragon,false);dragon._toggle_view()
	for i in 6:await physics_frame
	check(dragon.first_person and dragon.spring_arm.spring_length<dragon.dragon_size_multiplier,"B during return must preserve the first-person rig")
	dragon._toggle_view()
	dragon._finish_landing();click(dragon,true)
	check(root.get_camera_3d()==dragon.aim_camera.camera,"ground fire must retain the original shoulder camera")
	click(dragon,false)
	print("AIR_CAMERA failures=",failures," max_relative_step=",max_step)
	world.queue_free();await process_frame;quit(1 if failures else 0)
