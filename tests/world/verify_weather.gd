extends SceneTree

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	for frame in 40:
		await physics_frame
	var weather = world.get_node_or_null("Weather")
	if weather == null:
		_check(false, "main world needs a weather controller")
	else:
		await _verify_weather(world, weather)
	world.queue_free()
	for frame in 8:
		await process_frame
	print("WEATHER failures=", failures)
	quit(1 if failures else 0)


func _verify_weather(world: Node, weather: Node) -> void:
	var world_env: WorldEnvironment = world.get_node("Environment/WorldEnvironment")
	var sun: DirectionalLight3D = world.get_node("Environment/DirectionalLight3D")
	var atmosphere = world.get_node("BattlefieldAtmosphereDebug")
	var forest = world.get_node("ReferenceForestDebug")
	var clear_sky := world_env.environment.sky
	var original_energy := sun.light_energy
	_check(clear_sky.sky_material is ShaderMaterial, "clear sky uses the Petalwake gradient and baked clouds")
	var sky_material := clear_sky.sky_material as ShaderMaterial
	if sky_material != null:
		_check(sky_material.get_shader_parameter(&"cloud_map") is Texture2D, "reference clouds must be bound")
	var panel = world.get_node("RuntimeTuning")
	var navigation = world.get_node("DebugNavigation")
	var event := InputEventKey.new()
	event.ctrl_pressed = true
	event.pressed = true
	event.keycode = KEY_F6
	weather._input(event)
	await process_frame
	_check(panel._panel.visible and navigation.active == &"weather", "Ctrl+F6 opens the weather page")
	_check(weather.selector.is_visible_in_tree(), "weather dropdown is visible")
	_check(weather.selector.item_count == 4, "four weather presets are available")

	atmosphere.set_enabled(true)
	atmosphere.apply_setting(&"fog_end", 310.0)
	forest.set_atmosphere_enabled(true)
	var forest_fog := world_env.environment.fog_depth_end
	var forest_light := sun.light_energy
	weather.selector.item_selected.emit(1)
	await process_frame
	_check(weather.mode == 1 and world_env.environment.fog_enabled, "fog preset activates the scene fog")
	_check(world_env.environment.fog_depth_end < 100.0 and not weather.rain.emitting, "dense fog reduces visibility without rain")
	weather.selector.item_selected.emit(2)
	await process_frame
	_check(weather.rain.emitting and sun.light_energy < original_energy, "rain adds falling drops under muted daylight")
	var rain_amount: float = weather.rain.amount_ratio
	weather.selector.item_selected.emit(3)
	await process_frame
	_check(weather.rain.amount_ratio > rain_amount, "storm rain is heavier")
	weather._lightning_wait = 0.0
	weather._process(1.0 / 60.0)
	_check(weather.flash.visible and weather.flash.light_energy > 0.0, "storm flashes illuminate the world")
	weather._process(2.0)
	_check(weather._thunder.playing, "thunder plays after the flash")
	weather.selector.item_selected.emit(0)
	_check(not weather.rain.emitting and not weather.rain.visible and not weather.flash.visible and not weather._thunder.playing, "clear weather cancels precipitation and lightning")
	_check(world_env.environment.sky == clear_sky and is_equal_approx(sun.light_energy, forest_light), "clear restores the authored sky and active forest light")
	_check(is_equal_approx(world_env.environment.fog_depth_end, forest_fog), "weather preserves the forest profile")
	forest.set_atmosphere_enabled(false)
	_check(is_equal_approx(world_env.environment.fog_depth_end, 310.0), "the previous F3 tuning survives weather changes")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("WEATHER: " + message)
