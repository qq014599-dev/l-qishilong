extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var scene = load("res://game/labs/benchmark/BattleBenchmark.tscn").instantiate()
	root.add_child(scene)
	var results = []
	for replay in 2:
		scene.bar.get_child(0).pressed.emit()
		scene.level_menu.item_selected.emit(0)
		for frame in 6:
			await physics_frame
		if scene.sim.tick != 0 or scene.sun.shadow_enabled:
			quit(1)
			return
		scene.level_menu.item_selected.emit(2)
		var saw_effect = false
		for frame in 2000:
			await physics_frame
			if replay and frame%37 == 0:
				scene.bar.get_child(1).pressed.emit()
			if scene.effect.visible:
				saw_effect = true
			if scene.sim.phase == 5:
				break
		var m = scene.sim
		if not saw_effect or not scene.sun.shadow_enabled or m.phase != 5 or m.impact_ids.size() != 16 or abs(m.control)!=1:
			quit(1)
			return
		results.append([m.tick,hash(m.pos),m.counts.duplicate(),m.control,m.impact_ids.duplicate()])
		print("PLAY replay=", replay," ticks=",m.tick," survivors=",m.counts," hits=",m.impact_ids.size()," pool=",scene.squad.bodies.size())
	scene.free()
	quit(0 if results[0]==results[1] else 1)
