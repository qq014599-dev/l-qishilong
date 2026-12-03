extends SceneTree

var failures := 0

func _init() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FLAK: " + message)

func move_target(dragon: CharacterBody3D, center: Vector3) -> void:
	dragon.global_position += center - dragon.collision_shape.global_position

func run() -> void:
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	for i in 45:
		await physics_frame
	var castle = world.get_node("DestructibleCastle")
	var turret = castle.get_node_or_null("FlakTower")
	check(turret != null, "merged world needs a castle AA emplacement")
	if turret == null:
		world.queue_free()
		await process_frame
		quit(1)
		return
	var dragon = world.get_node("Dragon")
	var fire = world.get_node("ReferenceFireDebug")
	fire.set_physics_process(false)
	castle.set_physics_process(false)
	world.get_node("CharacterDragonFlow")._complete_mount()
	dragon.set_physics_process(false)
	var forward: Vector3 = castle.global_basis.z.normalized()
	var side: Vector3 = castle.global_basis.x.normalized()
	var front: Vector3 = turret._pivot.global_position + forward * 85.0 + Vector3.UP * 10.0
	move_target(dragon, front)
	dragon.flight_mode = true
	world.get_node("FlightCombatDebug").set_hover(true)
	dragon.lava_breath.start_spray()
	for i in 30:
		await physics_frame
	check(turret.state == turret.State.LOCKED and turret._beam.visible and turret._ring.visible and turret._warning.visible,
		"stationary spraying must trigger a visible lock warning")
	check(turret.shots_fired == 0, "warning must precede the shot")
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		for path in ["UI", "InteractionHUD", "RuntimeTuning", "Dragon/HUD"]:
			world.get_node(path).hide()
		var camera := Camera3D.new()
		world.add_child(camera)
		var tower_position: Vector3 = turret._pivot.global_position
		camera.global_position = tower_position - forward * 20.0 + side * 23.0 + Vector3.UP * 17.0
		camera.look_at(tower_position + forward * 22.0 + Vector3.UP * 5.0)
		camera.make_current()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://artifacts/work/castle_perf_work/flak_lock_preview.png")
		camera.queue_free()
	var remaining: float = turret._time_left
	dragon.tuning_paused = true
	for i in 80:
		await physics_frame
	check(turret.shots_fired == 0 and is_equal_approx(turret._time_left, remaining),
		"the turret must not advance while debug has paused flight controls")
	dragon.tuning_paused = false
	for i in 150:
		await physics_frame
	check(dragon.flak_stagger_time > 0 and dragon.velocity.y < -5.0 and not dragon.lava_breath.is_active(),
		"a real bolt must interrupt hover fire and force a drop")
	check(not world.get_node("FlightCombatDebug").hovering, "flak hit must end hover")

	turret.reset_encounter()
	dragon.flak_stagger_time = 0.0
	dragon.velocity = side * 81.0
	var initial := front - side * 62.0
	for i in 40:
		move_target(dragon, initial + side * 81.0 * (i / 60.0))
		await physics_frame
	check(turret.state == turret.State.LOCKED, "fast flight must still bait a lock")
	var mark: Vector3 = turret.locked_point
	for i in range(40, 158):
		move_target(dragon, initial + side * 81.0 * (i / 60.0))
		await physics_frame
	check(turret.shots_fired == 1 and turret.locked_point.is_equal_approx(mark), "baited shot must commit to the frozen point")
	check(dragon.flak_stagger_time == 0.0 and turret.state == turret.State.RELOADING,
		"a high-speed pass must leave the shot behind and create a reload window")

	turret.reset_encounter()
	move_target(dragon, turret._pivot.global_position + side * 62.0 + forward * 8.0 + Vector3.UP * 10.0)
	for i in 70:
		await physics_frame
	check(turret.state == turret.State.IDLE and turret.shots_fired == 0, "the side must be a genuine blind approach")
	var foundation: Vector3 = turret.foundation.body.global_position
	var mouth := Transform3D(Basis.looking_at(-side), foundation + side * 16.0)
	var exclusions: Array[RID] = [dragon.get_rid()]
	for i in 65:
		fire.jet.advance(1.0 / 60.0, true, mouth, Vector3.ZERO, fire.get_active_settings(), exclusions)
		castle.apply_fire_segments(1.0 / 60.0, fire.jet.get_damage_segments())
		await physics_frame
		if turret.foundation.broken:
			break
	await physics_frame
	check(turret.foundation.broken and turret.state == turret.State.DESTROYED and not turret._gun.visible,
		"real flank fire must break the emplacement and silence the weapon")
	castle.rebuild()
	check(not turret.foundation.broken and turret.state == turret.State.IDLE and turret._gun.visible,
		"castle rebuild must restore the weapon")
	for index in turret.foundation.supports:
		castle.break_piece(index, Vector3.DOWN)
	castle.resolve_supports()
	await physics_frame
	await physics_frame
	check(turret.foundation.broken and turret.state == turret.State.DESTROYED,
		"taking out the masonry support must also disable the turret")
	print("FLAK failures=", failures)
	world.queue_free()
	await process_frame
	quit(1 if failures else 0)
