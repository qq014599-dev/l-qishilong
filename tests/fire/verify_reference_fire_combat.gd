extends SceneTree
var failures := 0

func _init() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("REFERENCE_COMBAT: "+message)

func _run() -> void:
	if not ResourceLoader.exists("res://game/combat/fire/reference_fire_combat.gd"):
		check(false,"new fire must have an independent opt-in soldier combat extension")
		quit(1)
		return
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"))
	root.add_child(world)
	for frame in 30:
		await physics_frame
	var dragon = world.get_node("Dragon")
	var squad = world.get_node("NPCSquad")
	var extension = world.get_node("ReferenceFireDebug")
	var original: Dictionary = dragon.lava_breath.settings.duplicate(true)
	check(extension.mode == extension.VIDEO and not extension.combat_enabled,"default must select video with soldier damage disabled")
	check(not dragon.lava_breath.flames.visible and not dragon.lava_breath._surface_instance.visible,"retired visuals must stay hidden by default")
	dragon.set_physics_process(false)
	dragon.global_position = Vector3(80,0.1,80)
	squad.reset_dragon_motion()
	world.get_node("Player").walk_speed = 0.0
	squad.configure(true,10)
	for i in 10:
		squad.bodies[i].global_position = Vector3(35+i*2,0.675,-8)
	squad.bodies[0].global_position = Vector3(0,0.675,-6)
	squad.bodies[1].global_position = Vector3(8,0.675,-6)
	squad.bodies[2].global_position = Vector3(0,0.675,-16)
	var wall := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(6,8,1)
	collision.shape = shape
	wall.add_child(collision)
	world.add_child(wall)
	wall.position = Vector3(0,3,-10)
	await physics_frame
	await physics_frame
	extension.set_mode(1)
	extension.set_physics_process(false)
	extension.set_combat_enabled(true)
	check(not dragon.lava_breath.flames.visible and not dragon.lava_breath._surface_instance.visible,"new-only display must temporarily hide original visuals")
	extension.settings[&"ref_angle"] = 0.0
	extension.settings[&"ref_direct_damage"] = 180.0
	extension.settings[&"ref_burn_damage"] = 120.0
	var mouth := Transform3D(Basis.IDENTITY,Vector3(0,1,0))
	var exclude: Array[RID] = [dragon.get_rid()]
	var high_mouth := mouth
	high_mouth.origin.y = 15.0
	for frame in 35:
		await physics_frame
		extension.jet.advance(1.0/60.0,true,high_mouth,Vector3.ZERO,extension.settings,exclude)
		extension.combat.advance(1.0/60.0,extension.jet,squad,extension.settings)
	check(extension.combat.states.is_empty(),"fire passing high overhead must not damage soldiers on the ground")
	extension.jet.clear()
	for frame in 105:
		await physics_frame
		extension.jet.advance(1.0/60.0,frame<45,mouth,Vector3.ZERO,extension.settings,exclude)
		extension.combat.advance(1.0/60.0,extension.jet,squad,extension.settings)
	check(extension.combat.get_down_count() > 0,"a directly hit soldier must burn and fall")
	check(extension.combat.states.has(0) and extension.combat.states[0].health <= 0,"sustained exposure must defeat the front soldier")
	check(not extension.combat.states.has(1),"lateral soldier outside fire must be unaffected")
	check(not extension.combat.states.has(2),"wall must protect the soldier behind it")
	check(squad._knocked.has(0),"burning/defeated soldier must stop marching")
	check(squad.fire_down.has(0),"fire defeat must be distinguished from temporary knockback")
	check(squad.visuals.multimesh.get_instance_color(0).r < 0.8,"burn damage must visibly char the knight texture")
	check(extension.jet.particles.size() <= extension.jet.CAPACITY,"combat flames share a bounded renderer")
	extension._mode_control.item_selected.emit(extension._mode_control.get_item_index(extension.VOLUME))
	check(extension.mode == extension.VOLUME and not dragon.lava_breath.flames.visible,"selecting volume must not reactivate retired effects")
	check(dragon.lava_breath.settings == original,"added effect must never mutate original parameters")
	check(extension.combat.states.is_empty() and squad.bodies[0].freeze,"switching fire effects must clear battle state")
	check(squad.fire_down.is_empty(),"resetting fire combat must clear fire defeat flags")
	check(squad.visuals.material_override == null,"original soldier material must be restored")
	extension._mode_control.item_selected.emit(extension._mode_control.get_item_index(extension.VIDEO))
	extension.set_physics_process(false)
	squad.bodies[0].global_position = Vector3(0,0.675,-6)
	for frame in 40:
		await physics_frame
		extension.jet.advance(1.0/60.0,true,mouth,Vector3.ZERO,extension.settings,exclude)
		extension.combat.advance(1.0/60.0,extension.jet,squad,extension.settings)
	check(not extension.combat.states.is_empty(),"second spray after mode roundtrip must still ignite")
	squad.configure(false,10)
	extension.combat.advance(1.0/60.0,extension.jet,squad,extension.settings)
	check(extension.combat.states.is_empty() and squad.visuals.material_override==null,"hiding a burning formation must clear new states and material")
	squad.configure(true,500)
	extension.jet.clear()
	extension.combat.advance(1.0/60.0,extension.jet,squad,extension.settings)
	check(extension.combat.states.is_empty(),"rebuilding 500 soldiers must not inherit old burn states")
	# Pre-ignition damage has not entered the old _knocked map yet. The actual
	# formation button must nevertheless clear it when regenerating the army.
	extension.settings[&"ref_ignite_delay"] = 1.0
	extension.settings[&"ref_direct_damage"] = 20.0
	squad.bodies[0].global_position = Vector3(0,0.675,-6)
	for frame in 18:
		await physics_frame
		extension.jet.advance(1.0/60.0,true,mouth,Vector3.ZERO,extension.settings,exclude)
		extension.combat.advance(1.0/60.0,extension.jet,squad,extension.settings)
	check(extension.combat.states.has(0) and not extension.combat.states[0].locked,"regression fixture must have damage before ignition")
	extension.jet.clear()
	world.get_node("RuntimeTuning")._npc_count_buttons[500].pressed.emit()
	extension.combat.advance(1.0/60.0,extension.jet,squad,extension.settings)
	check(extension.combat.states.is_empty(),"same-count formation button must clear damage before ignition")
	extension.clear_effect()
	var open_debug := InputEventKey.new()
	open_debug.physical_keycode = KEY_F1
	open_debug.ctrl_pressed = true
	open_debug.pressed = true
	world.get_node("RuntimeTuning")._input(open_debug)
	for frame in 4:
		await process_frame
	check(world.get_node("RuntimeTuning")._panel.visible,"original Ctrl+F1 shortcut must still open the shared debug")
	if not DisplayServer.get_name()=="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://artifacts/screenshots/reference_fire_debug.png")
	print("REFERENCE_COMBAT failures=%d" % failures)
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
