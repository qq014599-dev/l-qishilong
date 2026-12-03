extends SceneTree
func _init() -> void:call_deferred("run")
func run() -> void:
	if DisplayServer.get_name()=="headless":
		push_error("CASTLE_PERF_TEST requires graphics to inspect MultiMesh instance transforms")
		quit(1);return
	var world=load("res://game/world/main.tscn").instantiate();root.add_child(world)
	for i in 45:await physics_frame
	var castle=world.get_node("DestructibleCastle")
	castle.set_physics_process(false)
	if castle.get("last_fire_candidates")==null:
		push_error("CASTLE_PERF: fire queries must use a spatial broad phase rather than all 648 blocks")
		world.queue_free();await process_frame;quit(1);return
	if castle._batches.size()>=castle.pieces.size()/3:
		push_error("CASTLE_PERF: intact structure must share instanced draws")
		quit(1);return
	var first:Dictionary=castle.pieces[0]
	castle.break_piece(0,Vector3.UP)
	if not first.visual.visible or first.batch.multimesh.get_instance_transform(first.slot).basis.determinant()!=0:
		push_error("CASTLE_PERF: released debris must not leave a static ghost duplicate")
		quit(1);return
	var chips: MultiMeshInstance3D = castle.get_node("StoneChips")
	var chip_start := chips.multimesh.get_instance_transform(0)
	chips.advance(0.1)
	if chip_start.basis.determinant()<=0 or chips.multimesh.get_instance_transform(0).is_equal_approx(chip_start):
		push_error("CASTLE_PERF: stone chips must render and move in the shared batch")
		quit(1);return
	castle.rebuild()
	if first.visual.visible or not first.batch.multimesh.get_instance_transform(first.slot).is_equal_approx(first.home * first.visual.transform):
		push_error("CASTLE_PERF: rebuild must restore batched home pose")
		quit(1);return
	var point:Vector3=castle.pieces[castle.find_ground_piece()].body.global_position
	var packet:Dictionary={"from":point+Vector3(0,0,3),"to":point,"radius":0.8,"direction":Vector3.FORWARD}
	# Keep geometry intact while comparing candidate counts for duplicate packets.
	castle.settings[&"fire_impact"] = false
	castle.apply_fire_segments(0.01,[packet])
	var candidates:int=castle.last_fire_candidates
	if candidates>=castle.pieces.size()/3:
		push_error("CASTLE_PERF: local flame should inspect only nearby chunks")
		quit(1);return
	castle.apply_fire_segments(0.01,[packet,packet,packet,packet])
	if castle.last_fire_candidates!=candidates:
		push_error("CASTLE_PERF: identical flame packets should share their query")
		quit(1);return
	castle.rebuild()
	for i in castle.pieces.size():castle.break_piece(i,Vector3.UP)
	castle.apply_fire_segments(0.01,[packet])
	if castle.last_fire_candidates!=0:
		push_error("CASTLE_PERF: fully broken castle should skip damage queries")
		quit(1);return
	print("CASTLE_PERF_TEST failures=0 local_candidates=",candidates)
	world.queue_free();await process_frame;quit()
