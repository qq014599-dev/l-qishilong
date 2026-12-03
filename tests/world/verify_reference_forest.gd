extends SceneTree
var failures := 0
func _init() -> void:
	call_deferred("_run")
func check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		push_error("REFERENCE_FOREST: "+message)
func _run() -> void:
	for key in [&"reference_forest_state",&"battlefield_atmosphere_state"]:
		if has_meta(key):
			remove_meta(key)
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	for frame in 40:
		await physics_frame
	if not world.has_node("ReferenceForestDebug"):
		check(false,"reference trees and forest atmosphere need Ctrl+F4 controls")
		world.queue_free()
		await process_frame
		quit(1)
		return
	var debug = world.get_node("ReferenceForestDebug")
	var forest = debug.forest
	var atmosphere = world.get_node("BattlefieldAtmosphereDebug")
	var env: WorldEnvironment = world.get_node("Environment/WorldEnvironment")
	var authored: Environment = env.environment
	var sun: DirectionalLight3D = world.get_node("Environment/DirectionalLight3D")
	var original_energy := sun.light_energy
	check(not debug.trees_enabled and not debug.atmosphere_enabled,"F4 must begin off")
	check(ResourceLoader.get_dependencies("res://assets/reference_forest/beech_tree.res").is_empty(),"imported mesh and textures must be self-contained")
	var mesh := load("res://assets/reference_forest/beech_tree.res") as ArrayMesh
	check(mesh!=null and mesh.get_surface_count()==3 and mesh.get_aabb().size.y>10.0,"forest must use actual source beech geometry")
	for count in [20,200,600]:
		debug.apply_setting(&"tree_count",float(count))
		debug.set_trees_enabled(true)
		check(forest.actual_count==count and forest.visuals.multimesh.instance_count==count,"tree count must match requested preset")
		for i in forest.actual_count:
			var transform: Transform3D = forest.transforms[i]
			var offset: Vector3 = transform.origin-forest.anchor
			var radius := Vector2(offset.x,offset.z).length()
			check(radius>=debug.settings[&"forest_inner"] and radius<=debug.settings[&"forest_outer"]+0.01,"forest must leave the central battlefield empty")
			var feet := transform.origin.y+mesh.get_aabb().position.y*transform.basis.get_scale().y
			check(absf(feet-forest.ground_height(transform.origin)+0.06)<0.02,"tree roots must follow sampled terrain")
		print("FOREST_LAYOUT requested=%d actual=%d" % [count,forest.actual_count])
	var old_transforms: Array = forest.transforms.duplicate()
	debug.set_trees_enabled(false)
	check(not forest.visible,"trees must disappear immediately")
	debug.set_trees_enabled(true)
	check(forest.transforms==old_transforms,"toggle must preserve stable tree placement")
	for surface in forest.visuals.multimesh.mesh.get_surface_count():
		var material := forest.visuals.multimesh.mesh.surface_get_material(surface) as ShaderMaterial
		check(material.get_shader_parameter(&"albedo_map") is Texture2D,"all tree surfaces must retain original textures")
		check(mesh.surface_get_material(surface) is StandardMaterial3D,"runtime wind material must not mutate the bundled source")
	debug.apply_setting(&"tree_count",20.0)
	debug._checks[&"tree_collision"].toggled.emit(true)
	check(forest._bodies.size()==20,"optional trunk collisions must be created")
	for body in forest._bodies:
		check(body.collision_layer==1,"enabled trunks must collide with the world")
	debug.set_trees_enabled(false)
	for body in forest._bodies:
		check(body.collision_layer==0,"hiding forest must disable all pooled collisions")
	debug._checks[&"tree_collision"].toggled.emit(false)
	debug.set_trees_enabled(true)
	debug.set_atmosphere_enabled(true)
	check(not atmosphere.enabled and env.environment!=authored,"F4 profile must work while F3 remains off")
	check(debug.shafts.visible and debug.shafts.multimesh.instance_count==18,"forest atmosphere must include bounded world light shafts")
	check(is_equal_approx(sun.light_energy,debug.settings[&"sun_energy"]),"F4 sun value must be applied")
	atmosphere.apply_setting(&"sun_energy",1.75)
	atmosphere.set_enabled(true)
	check(is_equal_approx(sun.light_energy,debug.settings[&"sun_energy"]),"F4 must retain priority while F3 values are edited")
	debug.set_atmosphere_enabled(false)
	check(atmosphere.enabled and is_equal_approx(sun.light_energy,1.75),"disabling F4 must restore current F3 settings")
	check(not debug.shafts.visible,"F4 shafts must hide independently")
	debug.set_atmosphere_enabled(true)
	atmosphere.set_enabled(false)
	check(is_equal_approx(sun.light_energy,debug.settings[&"sun_energy"]),"turning off F3 must not cancel active F4")
	debug.set_atmosphere_enabled(false)
	check(env.environment==authored and sun.light_energy==original_energy,"both profiles off must restore exact original environment and sun")
	var panel = world.get_node("RuntimeTuning")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F4
	key.ctrl_pressed = true
	key.pressed = true
	debug._input(key)
	for frame in 4:
		await process_frame
	check(panel._panel.visible and panel._debug_section==&"reference_forest","Ctrl+F4 must open shared debug")
	check(world.get_node("DebugNavigation").active == &"reference_forest","Ctrl+F4 must select the forest category")
	debug._input(key)
	check(not panel._panel.visible and world.get_node("Player")._control_enabled,"closing F4 must restore human controls")
	debug.set_atmosphere_enabled(true)
	debug.apply_setting(&"tree_count",200.0)
	var travel = world.get_node("MergedWorld")
	var saved_transforms: Array = forest.transforms.duplicate()
	for location in [travel.Location.CASTLE, travel.Location.MOUNTAIN]:
		travel.travel_to(location)
		for frame in 35:
			await physics_frame
		check(travel.current_location == location, "quick travel must arrive at the requested location")
		check(debug.trees_enabled and debug.atmosphere_enabled, "quick travel must preserve forest and lighting settings")
		check(debug.forest == forest and forest.transforms == saved_transforms, "quick travel must preserve the existing forest layout")
		for i in debug.shafts.multimesh.instance_count:
			check(debug.shafts.multimesh.get_instance_transform(i).is_finite(), "light shafts must have finite terrain coordinates")
	debug.set_trees_enabled(false)
	debug.set_atmosphere_enabled(false)
	print("REFERENCE_FOREST failures=%d" % failures)
	world.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
