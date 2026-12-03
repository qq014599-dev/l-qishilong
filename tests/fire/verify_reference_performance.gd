extends SceneTree
var failures:=0
func _init() -> void:call_deferred("run")
func check(ok:bool,message:String) -> void:
	if not ok:failures+=1;push_error("REFERENCE_OPT: "+message)
func run() -> void:
	var world=load("res://game/world/main.tscn").instantiate()
	world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"));root.add_child(world)
	for i in 65:await physics_frame
	var perf=world.get_node_or_null("ReferenceFirePerformance")
	if perf==null:
		check(false,"reference flame needs an opt-in performance adapter")
		world.queue_free();await process_frame;quit(1);return
	var reference=world.get_node("ReferenceFireDebug")
	var dragon=world.get_node("Dragon")
	var settings:Dictionary=dragon.lava_breath.settings.duplicate(true)
	world.get_node("CharacterDragonFlow")._complete_mount()
	reference.set_mode(1)
	var click:=InputEventMouseButton.new();click.button_index=MOUSE_BUTTON_RIGHT;click.pressed=true;dragon._unhandled_input(click)
	for i in 140:await physics_frame
	check(dragon.lava_held and dragon.lava_breath.is_active(),"hold and aiming timing must stay active")
	check(not dragon.lava_breath.is_physics_processing(),"hidden lava simulation must not run alongside exclusive reference fire")
	check(dragon.lava_breath._blobs.is_empty(),"hidden lava must not accumulate unseen particles")
	check(reference.jet.get_jet_count()>0,"reference stream must continue emitting")
	check(reference.jet._material.get_shader_parameter("noise_texture")!=null,"optimized shader must retain the original flame noise texture")
	check(reference.jet.multimesh.visible_instance_count<=perf.render_budget,"render budget must be bounded independently of damage packets")
	check(dragon.lava_breath.settings==settings,"optimization must not rewrite original lava parameters")
	click.pressed=false;dragon._unhandled_input(click)
	for i in 200:await physics_frame
	check(reference.jet.get_jet_count()==0,"release drains optimized stream")
	dragon.lava_breath.start_burst()
	for i in 40:reference._physics_process(0.1)
	check(not dragon.lava_breath.is_active() and dragon.lava_breath._delay==0,"single-burst delay and duration must still expire")
	reference.set_mode(reference.VOLUME)
	var volume = reference.jet
	perf.set_enabled(false)
	check(reference.jet==volume and not dragon.lava_breath.is_physics_processing(),"video optimization toggle must not change volume mode or re-enable retired lava")
	reference.set_mode(reference.VIDEO)
	perf.set_enabled(false)
	check(reference.jet==perf.original_jet,"disabling must restore the original jet implementation")
	perf.set_enabled(true)
	reference.set_mode(1)
	await physics_frame
	var original=perf.original_jet
	var group=perf._group
	perf.queue_free()
	for i in 3:await process_frame
	check(reference.jet==original and original.visible,"removing adapter must restore visible original flame implementation")
	check(not is_instance_valid(group),"removing adapter must clean up its external debug controls")
	print("REFERENCE_OPT failures=",failures)
	world.queue_free();await process_frame;quit(1 if failures else 0)
