extends SceneTree
const Scene = preload("res://game/labs/benchmark/BattleBenchmark.tscn")

func _initialize():
	call_deferred("run")

func run():
	var field = Scene.instantiate()
	root.add_child(field)
	field.total = 3072
	field.restart()
	for i in 155:
		field.step_live()
	var checkpoint = field.sim.snapshot()
	for moving in [false,true]:
		var reference
		for force_all in [true,false,false,true]:
			field.sim.restore(checkpoint)
			field.force_all = force_all
			field.reset_drawing()
			field.draw_units()
			var writes = 0
			var elapsed_us = 0
			for i in 240:
				if moving:
					field.step_live()
				var start = Time.get_ticks_usec()
				field.draw_units()
				elapsed_us += Time.get_ticks_usec()-start
				writes += field.submitted
			var state = [field.sim.pos.duplicate(),field.sim.counts.duplicate()]
			if reference == null:
				reference = state
			elif reference != state:
				quit(1)
				return
			print("SUBMIT moving=%s full=%s frames=240 writes=%d mean_us=%.3f" % [moving,force_all,writes,elapsed_us/240.0])
	field.free()
	quit(0)
