extends SceneTree
var failures:=0
func _init() -> void:call_deferred("run")
func check(ok:bool,message:String) -> void:
	if not ok:failures+=1;push_error("AIR_COMBAT: "+message)
func key(code:Key,pressed:bool) -> void:
	var event:=InputEventKey.new();event.keycode=code;event.physical_keycode=code;event.pressed=pressed;Input.parse_input_event(event)
func run() -> void:
	var world=load("res://game/world/main.tscn").instantiate();world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"));root.add_child(world)
	for i in 70:await physics_frame
	var air=world.get_node_or_null("FlightCombatDebug")
	if air==null:check(false,"dragon needs hover and airborne breath controls");world.queue_free();await process_frame;quit(1);return
	var dragon=world.get_node("Dragon")
	world.get_node("CharacterDragonFlow")._complete_mount()
	world.get_node("ReferenceFireDebug").set_mode(1)
	dragon.global_position.y+=240;dragon.flight_mode=true;dragon.flight_elapsed_time=8;dragon.action_locked=false
	key(KEY_W,true);key(KEY_SHIFT,true)
	for i in 120:await physics_frame
	var cruise:float=Vector2(dragon.velocity.x,dragon.velocity.z).length()
	var click:=InputEventMouseButton.new();click.button_index=MOUSE_BUTTON_RIGHT;click.pressed=true;dragon._unhandled_input(click)
	for i in 120:await physics_frame
	var slowed:float=Vector2(dragon.velocity.x,dragon.velocity.z).length()
	check(slowed<cruise*0.6 and slowed>cruise*0.3,"airborne breath must settle at its configured speed multiplier")
	check(air.breath_weight>0.99,"camera and speed should blend to airborne aiming")
	check(dragon.lava_held,"slowing must not stop continuous fire")
	var offset:Vector3=air.camera_offset(Vector3(-0.1,7.1,-1.0))
	check(offset.z>5 and offset.y>7.1,"airborne aiming must pull the camera back and upward")
	click.pressed=false;dragon._unhandled_input(click)
	for i in 120:await physics_frame
	check(Vector2(dragon.velocity.x,dragon.velocity.z).length()>cruise*0.95,"releasing breath restores cruise speed")
	key(KEY_V,true);await physics_frame;key(KEY_V,false)
	check(air.hovering,"V must enter hover without triggering the old death action")
	key(KEY_W,false);key(KEY_SHIFT,false)
	for i in 90:await physics_frame
	check(Vector2(dragon.velocity.x,dragon.velocity.z).length()<0.1,"hover without movement input must stop horizontal flight")
	check(absf(dragon.velocity.y+float(air.settings[&"hover_sink"]))<0.05,"hover sinks slowly in world metres, independent of dragon size")
	check("Fly_Stand" in String(dragon.current_action),"hover must keep the flapping flight idle animation")
	click.pressed=true;dragon._unhandled_input(click)
	var back:float=air.settings[&"camera_back"]
	var wheel:=InputEventMouseButton.new();wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN;wheel.pressed=true;Input.parse_input_event(wheel)
	for i in 6:await physics_frame
	check(air.settings[&"camera_back"]>back and world.get_node("LowBreathDebug").amount==0,"airborne wheel must adjust framing without flattening the neck")
	click.pressed=false;dragon._unhandled_input(click)
	key(KEY_SPACE,true)
	for i in 40:await physics_frame
	check(dragon.velocity.y>0,"hover can ascend")
	key(KEY_SPACE,false);key(KEY_Q,true)
	for i in 40:await physics_frame
	check(dragon.velocity.y< -1,"hover can descend")
	key(KEY_Q,false)
	dragon.lava_breath.apply_setting(&"lava_delay",3.0);dragon.lava_breath.apply_setting(&"lava_duration",4.0)
	dragon._trigger_lava_breath(false)
	var burst_rate:float=dragon.animation_player.speed_scale
	air.set_hover(false)
	await physics_frame
	check(is_equal_approx(float(dragon.animation_player.speed_scale),burst_rate),"exiting hover must not overwrite a finite attack animation's playback timing")
	dragon._finish_landing()
	await physics_frame
	check(not air.hovering,"landing clears hover state")
	check(world.get_node("DebugNavigation").pages.has(&"flight"),"flight settings must have their own Debug category")
	print("AIR_COMBAT failures=",failures," cruise=",cruise," breath=",slowed)
	world.queue_free();await process_frame;quit(1 if failures else 0)
