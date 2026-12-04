extends SceneTree

func _initialize():
	call_deferred("verify")

func verify():
	var game = load("res://game/labs/ford/ford.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	var picker = game.bar.get_child(2)
	for idx in game.SIZES.size():
		picker.select(idx)
		picker.item_selected.emit(idx)
		var expected = game.SIZES[idx]
		if game.sim.pos.size() != expected:
			quit(1)
			return
		game.switches[1].button_pressed = false
		game.switches[2].button_pressed = false
		var frozen = game.sim.pos.duplicate()
		game.advance()
		game.draw_units()
		var drawn = game.squad.visuals.multimesh.visible_instance_count
		for b in game.batches:
			drawn += b.multimesh.visible_instance_count
		if drawn != expected or frozen != game.sim.pos:
			quit(1)
			return
		game.switches[0].button_pressed = false
		game.switches[1].button_pressed = true
		game.advance()
		game.draw_units()
		if game.squad.visuals.visible or (not game.batches.is_empty() and game.batches[0].visible) or frozen == game.sim.pos:
			quit(1)
			return
		game.switches[0].button_pressed = true
		print("PASS controls total=",expected)
	game.total = 100
	game.restart()
	for n in 1800:
		game.advance()
	if game.sim.phase != 4 or game.sim.counts != [50,50]:
		quit(1)
		return
	game.switches[1].button_pressed = false
	game.switches[2].button_pressed = true
	for n in 600:
		game.advance()
	if game.sim.phase != 5:
		quit(1)
		return
	print("PASS combat isolation")
	game.free()
	quit(0)
