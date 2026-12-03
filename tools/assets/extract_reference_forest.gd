extends SceneTree
## One-off import utility: run with the reference project as --path.
func _init() -> void:
	var source := load("res://resources/models/beech_a.res") as ArrayMesh
	if source==null:
		push_error("Reference beech mesh not found")
		quit(1)
		return
	var mesh := source.duplicate(false) as ArrayMesh
	var textures := {}
	for surface in mesh.get_surface_count():
		var original := source.surface_get_material(surface)
		print("REFERENCE_ASSET surface=%d class=%s path=%s" % [surface,original.get_class(),original.resource_path])
		var material := StandardMaterial3D.new()
		if original is StandardMaterial3D:
			material = original.duplicate(false)
		elif original is ShaderMaterial:
			for parameter in original.shader.get_shader_uniform_list():
				var item: Variant = original.get_shader_parameter(parameter.name)
				if item is Texture2D:
					print("REFERENCE_SHADER_TEXTURE name=%s path=%s" % [parameter.name,item.resource_path])
					if "albedo" in parameter.name or "diffuse" in parameter.name:
						material.albedo_texture = item
					elif "normal" in parameter.name:
						material.normal_enabled = true
						material.normal_texture = item
		for key in [&"albedo_texture",&"normal_texture",&"roughness_texture",&"metallic_texture",&"ao_texture",&"emission_texture"]:
			var texture := material.get(key) as Texture2D
			if texture==null:
				continue
			var id := texture.get_instance_id()
			if not textures.has(id):
				var pixels := texture.get_image()
				if pixels.is_compressed():
					pixels.decompress()
				textures[id] = ImageTexture.create_from_image(pixels)
			material.set(key,textures[id])
		material.resource_name = "ReferenceBeechSurface%d" % surface
		if material.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or "leaf" in original.resource_path:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			material.alpha_scissor_threshold = 0.4
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.roughness = 0.9
		mesh.surface_set_material(surface,material)
	var output := "I:/l骑士龙/assets/reference_forest/beech_tree.res"
	var error := ResourceSaver.save(mesh,output,ResourceSaver.FLAG_BUNDLE_RESOURCES)
	print("REFERENCE_ASSET bounds=%s textures=%d save=%d" % [mesh.get_aabb(),textures.size(),error])
	quit(0 if error==OK else 1)
