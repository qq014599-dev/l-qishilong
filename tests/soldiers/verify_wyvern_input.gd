extends SceneTree
const Scene = preload("res://game/labs/playable_ford/WyvernFord.tscn")
const Aim = preload("res://game/labs/playable_ford/aim.gd")
var fail := 0
var game
func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		fail += 1
		printerr("FAIL ",message)

func key_press(code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	e = InputEventKey.new()
	e.physical_keycode = code
	e.pressed = false
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func frame(frames: int) -> void:
	for i in frames:
		game._physics_process(1.0/60.0)
		game._process(1.0/60.0)

func run() -> void:
	game = Scene.instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	frame(5)
	check(not game.started and game.sim.tick==0,"clear intro does not start clock by itself")
	check(game.wyvern.anim!=null and game.camera.current,"animated dragon and live camera")
	key_press(KEY_ENTER)
	frame(16)
	check(game.started and game.sim.tick==8,"Enter really starts the level")
	key_press(KEY_TAB)
	frame(1)
	check(not game.flying_view and game.camera.projection==Camera3D.PROJECTION_ORTHOGONAL,"Tab tactical camera")
	key_press(KEY_TAB)
	frame(1)
	check(game.flying_view and game.camera.projection==Camera3D.PROJECTION_PERSPECTIVE,"Tab back to flight")
	var p: Vector3 = game.wyvern.position
	var down := InputEventKey.new()
	down.physical_keycode = KEY_W
	down.pressed = true
	Input.parse_input_event(down)
	Input.flush_buffered_events()
	frame(10)
	var up := InputEventKey.new()
	up.physical_keycode = KEY_W
	up.pressed = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	check(game.wyvern.position.distance_to(p)>0.1,"W moves the mount")
	key_press(KEY_R)
	frame(1)
	check(not game.started and game.sim.tick==0 and game.wyvern.position.is_equal_approx(p),"R resets mission and mount")
	key_press(KEY_ENTER)
	var cap := 0
	while game.sim.stage<1 and cap<1100:
		frame(1)
		cap += 1
	check(game.sim.stage==1,"front crosses and reaches contact in scene")
	print("APP aim=",game.aimed_at," hits=",game.preview_hits," ready=",game.can_aim()," mouth=",game.wyvern.mouth())
	check(game.preview_hits>=6,"initial aim is a discoverable assist, not off-screen")
	key_press(KEY_X)
	frame(2)
	check(game.sim.skill_casts==1 and game.sim.last_hit_count>=6 and game.effect.visible,"X fires visible skill into the shield line")
	key_press(KEY_F)
	frame(2)
	check(game.sim.push_ordered,"F uses actual suppression window")
	frame(650)
	check(game.sim.stage==3 and game.sim.victor==0 and game.sim.control==1.0,"real input path reaches capture/debrief")
	key_press(KEY_ENTER)
	frame(1)
	check(game.sim.stage==0 and not game.started,"debrief can return to intro cleanly")
	print("WYVERN_INPUT failures=",fail)
	game.sound.stop_all()
	game.queue_free()
	await process_frame
	await process_frame
	quit(int(fail>0))
