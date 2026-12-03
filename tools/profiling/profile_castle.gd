extends SceneTree
var samples:Array=[]
var stage_samples:Array=[]
func _init() -> void:call_deferred("run")
func report(label:String) -> void:
	if samples.is_empty():return
	samples.sort()
	var total:=0.0
	for s in samples:total+=s
	var stages:=Vector4.ZERO
	for s in stage_samples:stages+=s
	stages/=stage_samples.size()
	print("CASTLE_PERF ",label," frame_avg_ms=",snappedf(total/samples.size(),0.01)," frame_p95_ms=",snappedf(samples[int(samples.size()*0.95)],0.01)," stages_impact_fire_pieces_fx=",stages)
	samples.clear();stage_samples.clear()
func run() -> void:
	var world=load("res://game/world/main.tscn").instantiate()
	world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"))
	root.add_child(world)
	for i in 65:await physics_frame
	var dragon=world.get_node("Dragon")
	var castle=world.get_node("DestructibleCastle")
	for path in ["UI","InteractionHUD","RuntimeTuning","Dragon/HUD"]:world.get_node(path).hide()
	dragon.global_position=Vector3(-16,0.1,0);dragon.rotation.y=PI/2;castle.rebuild()
	world.get_node("CharacterDragonFlow")._complete_mount()
	world.get_node("Dragon/HUD").hide()
	dragon.set_process_input(false);dragon.set_process_unhandled_input(false)
	dragon.aim_camera.set_process(false);dragon.aim_camera.set_physics_process(false)
	var camera:=Camera3D.new();world.add_child(camera);camera.fov=60;camera.position=Vector3(-5,28,43);camera.look_at(Vector3(-53,7,0))
	var fire=world.get_node("ReferenceFireDebug")
	var use_video:bool="--video" in OS.get_cmdline_user_args()
	fire.set_mode(fire.VIDEO if use_video else fire.VOLUME)
	var click:=InputEventMouseButton.new();click.button_index=MOUSE_BUTTON_RIGHT;click.pressed=true
	dragon._unhandled_input(click);dragon.aim_camera.crosshair.hide()
	for i in 6:
		var wheel:=InputEventMouseButton.new();wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN;wheel.pressed=true;Input.parse_input_event(wheel)
	var previous:=Time.get_ticks_usec()
	for frame in 500:
		await process_frame
		camera.current=true
		var now:=Time.get_ticks_usec()
		if frame>70:samples.append((now-previous)/1000.0);stage_samples.append(castle.profile_stages)
		previous=now
		if frame==300:
			print("CASTLE_PERF_RENDER vertices=",dragon.lava_breath._surface_vertex_count," flame_ms=",dragon.lava_breath.flames.update_ms," process=",Performance.get_monitor(Performance.TIME_PROCESS)," physics=",Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)," primitives=",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)," calls=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			report("video_fire" if use_video else "volume_fire")
			castle.apply_blast(castle.global_position,25,1000,Vector3(-1,0.2,0))
		if frame==499:report("video_collapse" if use_video else "volume_collapse")
	click.pressed=false;dragon._unhandled_input(click)
	print("CASTLE_PERF intact=",castle.get_intact_count()," dynamic=",castle.get_dynamic_count())
	world.queue_free();await process_frame;quit()
