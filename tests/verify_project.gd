extends SceneTree


func _init() -> void:
	if not _dragon_shapes_are_local():
		push_error("VERIFY: resizing one dragon must not modify another instance's collision shapes")
		quit(1)
		return
	var packed := load("res://assets/Irval_Dragon_Textured.glb") as PackedScene
	if packed == null:
		push_error("VERIFY: GLB could not be loaded")
		quit(1)
		return
	var root := packed.instantiate()
	get_root().add_child(root)
	var players := root.find_children("*", "AnimationPlayer", true, false)
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	var animation_count := 0
	if not players.is_empty():
		animation_count = (players[0] as AnimationPlayer).get_animation_list().size()
	var textured_surfaces := 0
	var normal_mapped_surfaces := 0
	for node in meshes:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface_index in mesh_instance.mesh.get_surface_count():
			var material := mesh_instance.mesh.surface_get_material(surface_index)
			if material is StandardMaterial3D:
				var standard := material as StandardMaterial3D
				if standard.albedo_texture != null:
					textured_surfaces += 1
				if standard.normal_texture != null:
					normal_mapped_surfaces += 1
	print("GODOT_VERIFY animations=%d meshes=%d textured_surfaces=%d normal_mapped_surfaces=%d" % [animation_count, meshes.size(), textured_surfaces, normal_mapped_surfaces])
	if players.is_empty() or animation_count < 130 or meshes.is_empty() or textured_surfaces < 2 or normal_mapped_surfaces < 1:
		push_error("VERIFY: imported dragon is incomplete")
		quit(1)
		return
	quit(0)


func _dragon_shapes_are_local() -> bool:
	var packed := load("res://game/actors/dragon/dragon.tscn") as PackedScene
	var first := packed.instantiate()
	var second := packed.instantiate()
	var independent := true
	for path in ["Collision", "MountInteractionArea/CollisionShape3D"]:
		var first_shape := (first.get_node(path) as CollisionShape3D).shape
		var second_shape := (second.get_node(path) as CollisionShape3D).shape
		independent = independent and first_shape != second_shape
	first.free()
	second.free()
	return independent
