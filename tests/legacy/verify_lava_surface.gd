extends SceneTree

func _init() -> void:
	if not ResourceLoader.exists("res://game/combat/fire/lava_surface.gd"):
		push_error("SURFACE_VERIFY: fused fluid surface renderer is missing")
		quit(1)
		return
	var builder = load("res://game/combat/fire/lava_surface.gd").new()
	# Overlapping samples must become a continuous surface, not instanced spheres.
	var samples: Array[Dictionary] = []
	for i in 12:
		samples.append({"position": Vector3(i * 0.2, 0, 0), "radius": 0.45, "heat": 1.0, "flatten": false})
	var arrays: Array = builder.build(samples, 0.22)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	if vertices.size() < 100 or normals.size() != vertices.size():
		push_error("SURFACE_VERIFY: missing fluid geometry")
		quit(1)
		return
	# Every longitudinal slice must have a surface: no bead-to-bead gaps.
	for slice in 20:
		var x: float = slice * 0.11
		var covered := false
		for vertex in vertices:
			if absf(vertex.x - x) < 0.12:
				covered = true
				break
		if not covered:
			push_error("SURFACE_VERIFY: gap in the fused stream")
			quit(1)
			return
	print("SURFACE_VERIFY fused_vertices=%d continuity=ok" % vertices.size())
	var tiny: Array[Dictionary] = [{"position": Vector3(0.15,0.15,0.15), "radius": 0.05, "heat": 1.0, "flatten": false}]
	var tiny_mesh: Array = builder.build(tiny, 0.3)
	if (tiny_mesh[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
		push_error("SURFACE_VERIFY: sub-voxel splash disappeared")
		quit(1)
		return
	print("SURFACE_VERIFY subvoxel_splash=visible")
	quit(0)
