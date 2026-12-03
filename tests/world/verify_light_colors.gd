extends SceneTree
var failures := 0
func _init() -> void:
	call_deferred("_run")
func check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		push_error("LIGHT_COLORS: "+message)
func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("LIGHT_COLORS requires a graphical run to render the lighting shaders")
		quit(1)
		return
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	for frame in 40:
		await physics_frame
	var f3 = world.get_node("BattlefieldAtmosphereDebug")
	var f4 = world.get_node("ReferenceForestDebug")
	var missing := []
	for key in [&"sun_color",&"rays_color",&"glow_color"]:
		if not f3._colors.has(key) or not f4._colors.has(key):
			missing.append(key)
	if not f4._colors.has(&"beam_color"):
		missing.append(&"beam_color")
	check(missing.is_empty(),"Debug needs separate sunlight, glare, glow and forest shaft colors: %s" % str(missing))
	if not missing.is_empty():
		world.queue_free()
		await process_frame
		quit(1)
		return
	var sun: DirectionalLight3D = world.get_node("Environment/DirectionalLight3D")
	var original := sun.light_color
	var red := Color(0.95,0.2,0.12)
	var cyan := Color(0.15,0.8,1.0)
	var violet := Color(0.7,0.2,1.0)
	f3.set_enabled(true)
	f3._colors[&"sun_color"].color_changed.emit(red)
	f3._colors[&"rays_color"].color_changed.emit(cyan)
	f3._colors[&"glow_color"].color_changed.emit(violet)
	check(sun.light_color==red,"sunlight picker must change actual scene light")
	check(f3.glare._material.get_shader_parameter(&"sun_color")==cyan,"glare must use its own color")
	check(f3.glow._material.get_shader_parameter(&"glow_tint")==violet,"glow must use independent highlight tint")
	await RenderingServer.frame_post_draw
	var green := Color(0.2,1.0,0.3)
	var yellow := Color(1.0,0.85,0.1)
	var blue := Color(0.2,0.4,1.0)
	f4.apply_setting(&"tree_count",20.0)
	f4.set_trees_enabled(true)
	f4._colors[&"sun_color"].color_changed.emit(green)
	f4._colors[&"rays_color"].color_changed.emit(yellow)
	f4._colors[&"beam_color"].color_changed.emit(red)
	f4._colors[&"glow_color"].color_changed.emit(blue)
	f4.set_atmosphere_enabled(true)
	check(sun.light_color==green,"F4 must independently control sunlight color")
	check(f3.glare._material.get_shader_parameter(&"sun_color")==yellow,"F4 must forward its glare color")
	check(f4.shafts._material.get_shader_parameter(&"light_color")==red,"forest shafts must use their own color")
	check(f3.glow._material.get_shader_parameter(&"glow_tint")==blue,"F4 must forward its glow color")
	await RenderingServer.frame_post_draw
	f4.set_atmosphere_enabled(false)
	check(sun.light_color==red and f3.glare._material.get_shader_parameter(&"sun_color")==cyan,"disabling F4 must restore F3 sunlight and glare colors")
	check(f3.glow._material.get_shader_parameter(&"glow_tint")==violet,"disabling F4 must restore F3 glow color")
	f3.set_enabled(false)
	check(sun.light_color==original,"all lighting off must restore authored light color")
	world.queue_free()
	await process_frame
	print("LIGHT_COLORS failures=%d" % failures)
	quit(0 if failures==0 else 1)
