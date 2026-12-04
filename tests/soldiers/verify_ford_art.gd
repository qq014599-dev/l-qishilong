extends SceneTree

func _initialize() -> void:
	call_deferred("verify")

func verify() -> void:
	var packed := load("res://game/labs/benchmark/BattleBenchmark.tscn") as PackedScene
	var lab := packed.instantiate()
	root.add_child(lab)
	lab.set_process(false)
	lab.set_physics_process(false)
	var failures := PackedStringArray()
	for path in ["FordArt/RiverValley", "FordArt/WeatheredTimberBridge", "FordArt/RiverSurface", "FordArt/RiverbankForest", "FordArt/BridgeStandard"]:
		var part := lab.get_node_or_null(path) as GeometryInstance3D
		if part == null:
			failures.append("Missing art: " + path)
	for child in lab.get_children():
		if child is MeshInstance3D and child.mesh is BoxMesh:
			failures.append("Exposed graybox scene block")
			break
	var close_mesh: Mesh = lab.squad.visuals.multimesh.mesh
	if not close_mesh is ArrayMesh or close_mesh.surface_get_material(0).albedo_texture == null:
		failures.append("Missing textured close-range soldier")
	for count in [256, 1024, 3072]:
		lab.total = count
		lab.restart()
		for batch in lab.batches:
			var mesh: Mesh = batch.multimesh.mesh
			if not mesh is ArrayMesh:
				failures.append("Large army still uses primitive proxy")
				break
			if mesh.surface_get_material(0).albedo_texture == null or mesh.surface_get_array_index_len(0) > 3600:
				failures.append("Large army mesh not textured or over 1200 faces")
				break
			if not is_finite(batch.multimesh.get_instance_transform(0).origin.y):
				failures.append("Invalid soldier elevation")
				break
	lab.free()
	if failures.is_empty():
		print("PASS: ford environment and textured soldier tiers")
	else:
		for failure in failures:
			printerr(failure)
	quit(int(not failures.is_empty()))
