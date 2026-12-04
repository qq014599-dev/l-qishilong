extends SceneTree

func _initialize():
	call_deferred("verify")

func verify():
	var scene = load("res://game/labs/ford/ford.tscn")
	if scene == null:
		quit(1)
		return
	var baseline = []
	for replay in 2:
		var game = scene.instantiate()
		root.add_child(game)
		game.set_physics_process(false)
		var sim = game.sim
		if game.squad.bodies.size() != 100 or game.squad.visuals.multimesh.mesh == null:
			quit(1)
			return
		var crossed = {}
		var column_seen = false
		var deployed = false
		var fought = false
		for tick in 4500:
			if replay == 1 and tick % 23 == 0:
				game.switch_camera()
			game.advance()
			var width = Rect2(sim.pos[0], Vector2.ZERO)
			for i in 50:
				var body_position = game.squad.bodies[i].global_position
				var p = Vector2(body_position.x, body_position.z) / game.FIELD_SCALE
				if not p.is_equal_approx(sim.pos[i]):
					printerr("NPC pool diverged from slots")
					quit(1)
					return
				width = width.expand(p)
				if abs(p.x) <= 5:
					if abs(p.y) > 1.35:
						printerr("Off deck ", i, " ", p)
						quit(1)
						return
					crossed[i] = true
			if crossed.size() == 0 and width.size.y < 2:
				column_seen = true
			if crossed.size() == 50 and width.position.x > 5 and width.size.y > 7:
				deployed = true
			if sim.counts[0] + sim.counts[1] < 100:
				fought = true
				if not deployed:
					printerr("Premature contact")
					quit(1)
					return
			var snapshot = [sim.phase, sim.counts.duplicate(), sim.morale.duplicate(), sim.control, hash(sim.pos)]
			if replay == 0:
				baseline.append(snapshot)
			elif baseline[tick] != snapshot:
				printerr("Camera divergence ", tick)
				quit(1)
				return
			if sim.phase == 5:
				break
		if not (column_seen and deployed and fought and sim.phase == 5 and abs(sim.control) >= 1):
			printerr("Incomplete ", column_seen, deployed, fought, sim.phase)
			quit(1)
			return
		print("PASS replay=", replay, " ticks=", baseline.size(), " crossed=", crossed.size(), " survivors=", sim.counts, " control=", sim.control)
		game.free()
	var live = scene.instantiate()
	root.add_child(live)
	for frame in 1600:
		await physics_frame
		if live.sim.phase == 5:
			break
	if live.sim.phase != 5 or live.sim.counts != [20, 29] or live.sim.control != -1:
		printerr("Native NPCSquad physics hook did not finish")
		quit(1)
		return
	print("PASS live physics hook, pool=", live.squad.bodies.size(), " survivors=", live.sim.counts)
	live.free()
	quit(0)
