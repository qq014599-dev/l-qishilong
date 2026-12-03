extends SceneTree
## Run with graphics: the headless dummy renderer does not store/read MultiMesh transforms.
class SlopedGround extends Node3D:
	func get_ground_height(point: Vector3) -> float:
		return point.x*0.15+point.z*0.08
var failures := 0
const NEW_KEYS := [&"mist_density",&"mist_altitude",&"mist_height_falloff",&"mist_range",&"mist_noise_scale",&"mist_wind_angle",&"mist_softness",&"fog_brightness",&"fog_sky_affect"]
func _init() -> void:
	call_deferred("_run")
func check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		push_error("FOG_PARAMETERS: "+message)
func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("FOG_PARAMETERS requires a graphical run to read mist card transforms")
		quit(1)
		return
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	for frame in 40:
		await physics_frame
	var f3 = world.get_node("BattlefieldAtmosphereDebug")
	var terrain: Terrain3D = world.get_node("Terrain3D")
	var mist_center: Vector3 = world.get_node("Dragon").global_position
	var f4 = world.get_node("ReferenceForestDebug")
	var missing := []
	for key in NEW_KEYS:
		if not f3._spins.has(key) or not f4._spins.has(key):
			missing.append(key)
	check(missing.is_empty(),"F3 and F4 need fog concentration/height/range controls: %s" % str(missing))
	if not missing.is_empty():
		world.queue_free()
		await process_frame
		quit(1)
		return
	f3.set_enabled(true)
	f3.apply_setting(&"mist_altitude",5.0)
	f3.apply_setting(&"mist_height",12.0)
	f3.apply_setting(&"mist_density",2.5)
	f3.apply_setting(&"mist_height_falloff",3.0)
	f3.apply_setting(&"mist_range",140.0)
	f3.apply_setting(&"mist_noise_scale",2.0)
	f3.apply_setting(&"mist_wind_angle",90.0)
	f3.apply_setting(&"fog_brightness",0.7)
	f3.apply_setting(&"fog_sky_affect",0.3)
	f3.mist.advance(0.1,mist_center)
	# Exercise the actual mist shader, not just CPU-side parameter binding.
	await RenderingServer.frame_post_draw
	var cards: MultiMesh = f3.mist.visuals.multimesh
	for i in cards.instance_count:
		var pose := cards.get_instance_transform(i)
		check(absf(_altitude(pose, terrain) - 5.0) < 0.01,"mist bottom must follow requested altitude above terrain")
	check(is_equal_approx(f3.environment_instance.fog_light_energy,0.7),"fog brightness must update the actual environment")
	check(is_equal_approx(f3.environment_instance.fog_sky_affect,0.3),"sky fog influence must be live")
	check(is_equal_approx(f3.mist._material.get_shader_parameter(&"mist_density"),2.5),"concentration must reach the rendered mist shader")
	check(is_equal_approx(f3.mist._material.get_shader_parameter(&"height_falloff"),3.0),"vertical falloff must reach shader")
	var wind: Vector2 = f3.mist._material.get_shader_parameter(&"wind_direction")
	check(absf(wind.x)<0.0001 and wind.y>0.0,"wind angle must change actual horizontal drift direction")
	f3.apply_setting(&"mist_density",0.0)
	var updates: int = f3.mist.update_count
	f3.mist.advance(0.1,mist_center)
	check(not f3.mist.visible and updates==f3.mist.update_count,"zero concentration must hide and stop updating mist")
	f3.apply_setting(&"mist_density",2.5)
	f4.apply_setting(&"mist_altitude",12.0)
	f4.apply_setting(&"mist_density",3.0)
	f4.set_atmosphere_enabled(true)
	f3.mist.advance(0.1,mist_center)
	var pose := cards.get_instance_transform(0)
	check(absf(_altitude(pose, terrain) - 12.0) < 0.01,"F4 must independently control mist altitude")
	f4.set_atmosphere_enabled(false)
	f3.mist.advance(0.1,mist_center)
	pose = cards.get_instance_transform(0)
	check(absf(_altitude(pose, terrain) - 5.0) < 0.01,"turning off F4 must restore F3 fog height")
	# Re-spacing cards changes sample positions: old terrain heights cannot be reused.
	var terrain_world := Node3D.new()
	var slope := SlopedGround.new()
	slope.name = "FlatGrass"
	terrain_world.add_child(slope)
	root.add_child(terrain_world)
	var mist = load("res://game/world/atmosphere/battlefield_ground_mist.gd").new()
	terrain_world.add_child(mist)
	mist.setup(terrain_world)
	var values: Dictionary = f3.default_settings()
	for radius in [35.0,140.0,66.0]:
		values[&"mist_range"] = radius
		mist.configure(true,values)
		mist.advance(0.1,Vector3.ZERO)
		for i in mist.get_card_count():
			var point: Transform3D = mist.visuals.multimesh.get_instance_transform(i)
			var bottom: float = point.origin.y-point.basis.get_scale().y*0.5-0.04
			check(absf(bottom-slope.get_ground_height(point.origin))<0.01,"coverage changes must resample terrain heights")
	terrain_world.queue_free()
	world.queue_free()
	await process_frame
	print("FOG_PARAMETERS failures=%d" % failures)
	quit(0 if failures==0 else 1)


func _altitude(pose: Transform3D, terrain: Terrain3D) -> float:
	var height: float = terrain.data.get_height(pose.origin)
	return pose.origin.y - pose.basis.get_scale().y * 0.5 - 0.04 - (height if is_finite(height) else 0.0)
