extends SceneTree
var failures:=0
func _init() -> void:call_deferred("run")
func check(ok:bool,message:String) -> void:
	if not ok:failures+=1;push_error("CASTLE_SCALE: "+message)
func run() -> void:
	var world=load("res://game/world/main.tscn").instantiate();root.add_child(world)
	for i in 45:await physics_frame
	var castle=world.get_node("DestructibleCastle")
	if not castle.has_method("set_size_multiplier"):
		check(false,"scene debug needs a castle size setting")
		world.queue_free();await process_frame;quit(1);return
	castle.set_physics_process(false)
	# The merged scene starts at 3x. Measure the authored 1x geometry first.
	castle.set_size_multiplier(1.0)
	var first:Dictionary=castle.pieces[0]
	var home:Transform3D=first.home
	var dimensions:Vector3=first.body.get_child(0).shape.size
	var bounds:AABB=first.bounds
	for factor in [2.0,0.5,4.0,1.0]:
		castle.set_size_multiplier(factor)
		await physics_frame
		check(first.home.origin.is_equal_approx(home.origin*factor),"castle layout must scale around its center")
		check(first.body.get_child(0).shape.size.is_equal_approx(dimensions*factor),"physics collision must match model size")
		check(first.visual.scale.is_equal_approx(Vector3.ONE*factor),"individual debris visual scale must match")
		check(first.body.scale.is_equal_approx(Vector3.ONE),"rigid bodies must not inherit a scaled physics transform")
		check(first.bounds.size.is_equal_approx(bounds.size*factor),"damage broad phase must match resized walls")
		if DisplayServer.get_name()!="headless":
			var batched:Transform3D=first.batch.multimesh.get_instance_transform(first.slot)
			check(batched.is_equal_approx(first.body.transform*first.visual.transform),"batched visual must follow scale exactly")
		castle.apply_blast(first.body.global_position,0.25,1000,Vector3.LEFT)
		check(first.broken,"scaled damage bounds must match actual wall positions")
		check(first.visual.visible,"scaled broken chunk must still release into physics")
		castle.rebuild()
		check(castle.get_intact_count()==castle.pieces.size(),"rebuild preserves selected scale and restores all pieces")
	castle.set_size_multiplier(100.0)
	check(is_equal_approx(float(castle.settings[&"castle_size"]),4.0),"size must be bounded")
	print("CASTLE_SCALE failures=",failures)
	world.queue_free();await process_frame;quit(1 if failures else 0)
