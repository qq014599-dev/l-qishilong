extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	var field = load("res://game/labs/ford/ford.tscn").instantiate()
	root.add_child(field)
	field.total=3072
	field.restart()
	for warm in 8: field.draw_units()
	var start=Time.get_ticks_usec()
	for sample in 240: field.draw_units()
	print("3072 stationary submissions mean us: ",(Time.get_ticks_usec()-start)/240.0)
	field.free()
	quit()
