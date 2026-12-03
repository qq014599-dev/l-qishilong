extends SceneTree
var frames:Array[float]=[]
var jet_cost:=0.0
var flame_cost:=0.0
var count:=0
func _init() -> void:call_deferred("run")
func report(label:String,dragon:Node,reference:Node) -> void:
	if frames.is_empty():return
	frames.sort()
	var total:=0.0
	for value in frames:total+=value
	print("REFERENCE_PERF ",label," frame_ms=",snappedf(total/frames.size(),0.01)," p95_ms=",snappedf(frames[int(frames.size()*0.95)],0.01)," jet_ms=",snappedf(jet_cost/count,0.01)," hidden_flames_ms=",snappedf(flame_cost/count,0.01)," packets=",reference.jet.particles.size()," blobs=",dragon.lava_breath._blobs.size()," hidden_vertices=",dragon.lava_breath._surface_vertex_count)
	frames.clear();jet_cost=0;flame_cost=0;count=0
func run() -> void:
	var world=load("res://game/world/main.tscn").instantiate()
	world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"))
	root.add_child(world)
	for i in 65:await physics_frame
	world.get_node("DestructibleCastle").set_enabled(false)
	world.get_node("CharacterDragonFlow")._complete_mount()
	var dragon=world.get_node("Dragon")
	var reference=world.get_node("ReferenceFireDebug")
	reference.set_mode(1)
	if "--stress" in OS.get_cmdline_user_args():
		for pair in [[&"ref_rate",1400.0],[&"ref_speed",20.0],[&"ref_range",65.0],[&"ref_angle",35.0],[&"ref_far_radius",5.0]]:reference.apply_setting(pair[0],pair[1])
	if "--isolated" in OS.get_cmdline_user_args():
		dragon.lava_breath.settings[&"lava_rate"]=0.0
		dragon.lava_breath.settings[&"lava_flame_enabled"]=0.0
	for path in ["UI","InteractionHUD","RuntimeTuning","Dragon/HUD"]:world.get_node(path).hide()
	var click:=InputEventMouseButton.new();click.button_index=MOUSE_BUTTON_RIGHT;click.pressed=true
	dragon._unhandled_input(click)
	var began:=Time.get_ticks_usec()
	var previous:=began
	var reported:=false
	while Time.get_ticks_usec()-began<12000000:
		await process_frame
		var now:=Time.get_ticks_usec()
		var age:float=(now-began)/1000000.0
		if age>1:
			frames.append((now-previous)/1000.0);jet_cost+=reference.jet.update_ms;flame_cost+=dragon.lava_breath.flames.update_ms;count+=1
		previous=now
		if age>4 and not reported:report("early",dragon,reference);reported=true
	report("held_12s",dragon,reference)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://artifacts/work/reference_perf_work/hold.png")
	click.pressed=false;dragon._unhandled_input(click)
	world.queue_free();await process_frame;quit()
