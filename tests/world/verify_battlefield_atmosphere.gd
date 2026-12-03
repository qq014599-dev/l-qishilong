extends SceneTree
var failures := 0
func _init() -> void:
	call_deferred("_run")
func check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		push_error("ATMOSPHERE: "+message)
func _run() -> void:
	if has_meta(&"battlefield_atmosphere_state"):
		remove_meta(&"battlefield_atmosphere_state")
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	for frame in 40:
		await physics_frame
	if not world.has_node("BattlefieldAtmosphereDebug"):
		check(false,"scene needs switchable battlefield mist and lighting in Ctrl+F3")
		world.queue_free()
		await process_frame
		quit(1)
		return
	var atmosphere = world.get_node("BattlefieldAtmosphereDebug")
	var world_env: WorldEnvironment = world.get_node("Environment/WorldEnvironment")
	var sun: DirectionalLight3D = world.get_node("Environment/DirectionalLight3D")
	var authored: Environment = world_env.environment
	var color := sun.light_color
	var energy := sun.light_energy
	var rotation := sun.rotation
	var original_sky := authored.sky.sky_material as ShaderMaterial
	var original_clouds: Texture2D = original_sky.get_shader_parameter(&"cloud_map")
	check(not atmosphere.enabled,"new atmosphere should begin off for direct comparison")
	for cycle in 3:
		atmosphere.set_enabled(true)
		for frame in 2:
			await physics_frame
		check(world_env.environment!=authored and world_env.environment.fog_enabled,"enabled atmosphere must use independent distance fog")
		check(not authored.fog_enabled,"source environment must never be mutated")
		check(world_env.environment.sky==authored.sky,"authored sky must be reused without modifying its material")
		check(original_sky.get_shader_parameter(&"cloud_map")==original_clouds,"warm skyline must not alter authored sky material")
		check(sun.light_color!=color,"warm lighting must actually change scene illumination")
		check(atmosphere.mist.visible,"ground mist must become visible")
		atmosphere.apply_setting(&"fog_end",155.0)
		check(is_equal_approx(world_env.environment.fog_depth_end,155.0),"fog range must update live")
		atmosphere.set_feature(&"fog",false)
		check(not world_env.environment.fog_enabled,"fog toggle must work independently")
		atmosphere.set_feature(&"fog",true)
		atmosphere.set_feature(&"sunlight",false)
		check(sun.light_color==color and sun.rotation==rotation and world_env.environment.fog_enabled,"turning off warm light must restore sun while leaving fog on")
		atmosphere.set_feature(&"sunlight",true)
		atmosphere.set_feature(&"glow",false)
		check(not atmosphere.glow.visible and world_env.environment.glow_enabled==authored.glow_enabled,"glow switch must hide new bloom without toggling the original renderer pipeline")
		atmosphere.set_feature(&"glow",true)
		check(atmosphere.glow.visible and atmosphere.glow.layer==0,"new bloom must render below Debug UI")
		atmosphere.mist.advance(0.2,world.get_node("Dragon").global_position)
		check(atmosphere.mist.get_card_count()>0 and atmosphere.mist.get_card_count()<=32,"mist must use a bounded number of world cards")
		var cards: MultiMesh = atmosphere.mist.visuals.multimesh
		for i in cards.instance_count:
			var position: Vector3 = cards.get_instance_transform(i).origin
			var height: float = world.get_node("Terrain3D").data.get_height(position)
			check(position.is_finite() and (not is_finite(height) or absf(position.y-height)<15.0),"mist cards must follow the terrain")
		atmosphere.set_enabled(false)
		check(world_env.environment==authored,"disable must restore exact authored Environment resource")
		check(sun.light_color==color and sun.light_energy==energy and sun.rotation==rotation,"disable must restore exact sun state without accumulating changes")
		check(not atmosphere.mist.visible,"disabled mist must not render")
		check(not atmosphere.glow.visible,"disabled bloom must not render")
		var updates: int = atmosphere.mist.update_count
		var glare_updates: int = atmosphere.glare.get_update_count()
		atmosphere.mist.advance(0.2,Vector3(100,100,100))
		atmosphere.glare.advance(0.2)
		check(atmosphere.mist.update_count==updates and atmosphere.glare.get_update_count()==glare_updates,"disabled atmosphere must do no mist/glare updates")
	var travel = world.get_node("MergedWorld")
	travel.travel_to(travel.Location.CASTLE)
	await physics_frame
	# Aim high enough that the arena boundary cannot obscure this collider test.
	sun.look_at(sun.global_position - Vector3(0.08, 1.0, 0.04))
	var probe := Camera3D.new()
	world.get_node("Dragon").add_child(probe)
	probe.global_position = world.get_node("Dragon/Collision").global_position
	probe.look_at(probe.global_position+sun.global_basis.z)
	check(atmosphere.glare.is_sun_in_front(probe),"glare must recognize actual sun direction")
	probe.look_at(probe.global_position-sun.global_basis.z)
	check(not atmosphere.glare.is_sun_in_front(probe),"looking away from the sun must suppress glare")
	check(atmosphere.glare.layer==0,"light overlay must be below shared Debug/HUD")
	var previous_camera := root.get_camera_3d()
	probe.look_at(probe.global_position+sun.global_basis.z)
	probe.make_current()
	atmosphere.glare.configure(true,atmosphere.settings)
	for frame in 20:
		await physics_frame
		atmosphere.glare.advance(0.1)
	check(atmosphere.glare.visibility_weight>0.1,"mounted camera inside its own dragon collider must still see an unobstructed sun")
	atmosphere.glare.configure(false,atmosphere.settings)
	previous_camera.make_current()
	sun.rotation = rotation
	probe.queue_free()
	var panel = world.get_node("RuntimeTuning")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F3
	key.ctrl_pressed = true
	key.pressed = true
	atmosphere._input(key)
	for frame in 4:
		await process_frame
	check(panel._panel.visible and panel._debug_section==&"battlefield_environment","Ctrl+F3 must open shared Debug at atmosphere controls")
	check(world.get_node("DebugNavigation").active == &"battlefield_environment","Ctrl+F3 must select the atmosphere category")
	atmosphere._input(key)
	check(not panel._panel.visible,"Ctrl+F3 pressed again must close Debug")
	check(world.get_node("Player")._control_enabled,"closing atmosphere Debug must restore player controls")
	atmosphere._input(key)
	for frame in 4:
		await process_frame
	key.physical_keycode = KEY_F2
	panel._input(key)
	for frame in 4:
		await process_frame
	check(panel._panel.visible and panel._debug_section==&"npc","Ctrl+F2 must still switch to soldiers from environment Debug")
	panel._input(key)
	atmosphere.set_enabled(true)
	atmosphere.apply_setting(&"fog_end",240.0)
	for location in [travel.Location.MOUNTAIN, travel.Location.CASTLE]:
		travel.travel_to(location)
		for frame in 30:
			await physics_frame
		check(travel.current_location == location, "quick travel must arrive at the requested location")
		check(world.get_node("BattlefieldAtmosphereDebug") == atmosphere, "quick travel must preserve the atmosphere controller")
		check(atmosphere.enabled and is_equal_approx(atmosphere.settings[&"fog_end"],240.0),"quick travel must preserve active atmosphere settings")
	atmosphere.set_enabled(false)
	print("ATMOSPHERE failures=%d" % failures)
	world.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
