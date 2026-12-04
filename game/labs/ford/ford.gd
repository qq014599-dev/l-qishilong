extends Node3D

const Battle = preload("res://game/labs/ford/battle.gd")
const Squad = preload("res://game/combat/soldiers/npc_squad.gd")
const PoolStrategy = preload("res://game/labs/ford/pool_strategy.gd")
const FIELD_SCALE = 2.0
const TICK = 1.0 / 30.0

# NPCSquad reads this anchor when it resets its swept dragon contact history.
class Anchor extends CharacterBody3D:
	var collision_shape = CollisionShape3D.new()

var squad = Squad.new()
var strategy = PoolStrategy.new()
var elapsed = 0.0
const SIZES = [100,256,1024,3072]
var sim
var camera = Camera3D.new()
var low = false
var fly_time = 0.0
var batches = []
var actor_mesh = CapsuleMesh.new()
var flag: MeshInstance3D
var hud = Label.new()
var bar = HBoxContainer.new()
var switches = []
var total = 100
var sim_us = 0
var render_us = 0
var pan = Vector2.ZERO
var zoom = 54.0

func material(color: Color):
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	return mat

func block(at: Vector3, size: Vector3, color: Color):
	var node = MeshInstance3D.new()
	node.mesh = BoxMesh.new()
	node.mesh.size = size * Vector3(FIELD_SCALE,1,FIELD_SCALE)
	node.material_override = material(color)
	node.position = at * Vector3(FIELD_SCALE,1,FIELD_SCALE)
	add_child(node)
	return node

func _ready():
	var env = WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#a5c9d1")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.65
	add_child(env)
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55,-35,0)
	add_child(sun)
	build_landmarks()
	build_actor_mesh()
	add_child(camera)
	camera.current = true
	var layer = CanvasLayer.new()
	add_child(layer)
	var panel = PanelContainer.new()
	panel.position = Vector2(14,14)
	layer.add_child(panel)
	var box = VBoxContainer.new()
	panel.add_child(box)
	box.add_child(bar)
	add_button("重开 R", restart)
	add_button("切镜头 C", switch_camera)
	var picker = OptionButton.new()
	for n in SIZES:
		picker.add_item("%d 人" % n)
	picker.item_selected.connect(func(i): total = SIZES[i]; restart())
	bar.add_child(picker)
	for title in ["士兵渲染","编队","接战"]:
		var toggle = CheckButton.new()
		toggle.text = title
		toggle.button_pressed = true
		bar.add_child(toggle)
		switches.append(toggle)
	box.add_child(hud)
	var anchor = Anchor.new()
	anchor.name = "Dragon"
	anchor.add_child(anchor.collision_shape)
	add_child(anchor)
	var player = CharacterBody3D.new()
	player.name = "Player"
	add_child(player)
	strategy.field = self
	add_child(strategy)
	squad.name = "NPCSquad"
	squad.formation_behavior = strategy
	add_child(squad)
	squad.set_terrain_source(strategy)
	restart()

func build_landmarks():
	block(Vector3(-65,-1,0),Vector3(120,2,500),Color("#69875a"))
	block(Vector3(65,-1,0),Vector3(120,2,500),Color("#82915b"))
	block(Vector3(0,-0.75,0),Vector3(10,0.25,500),Color("#3a8394"))
	for i in 24:
		block(Vector3(-5.18+i*0.45,0,0),Vector3(0.44,0.18,3.2),Color("#ac8557"))
	for z in [-1.65,1.65]:
		block(Vector3(0,0.45,z),Vector3(11,0.13,0.13),Color("#664d38"))
		for x in [-5,0,5]:
			block(Vector3(x,0.37,z),Vector3(0.14,0.8,0.14),Color("#664d38"))
	block(Vector3(15.7,1.5,-5.8),Vector3(0.1,3,0.1),Color("#433d35"))
	flag = block(Vector3(16.36,2.6,-5.8),Vector3(1.25,0.66,0.08),Color("#efcd69"))

func build_actor_mesh():
	actor_mesh.radius = 0.27
	actor_mesh.height = 1.45
	actor_mesh.radial_segments = 8
	actor_mesh.rings = 3

func army_material(side: int) -> Material:
	return material(Color("#246baa") if side == 0 else Color("#b74132"))

func set_flag_color(color: Color) -> void:
	flag.material_override.albedo_color = color

func add_button(title: String, callback: Callable):
	var button = Button.new()
	button.text = title
	button.pressed.connect(callback)
	bar.add_child(button)

func restart():
	for batch in batches:
		batch.queue_free()
	batches.clear()
	sim = Battle.new(total)
	fly_time = 0
	pan = Vector2.ZERO
	set_flag_color(Color("#efcd69"))
	elapsed = 0.0
	squad.configure(total == 100, 100)
	squad.visuals.visible = total == 100 and switches[0].button_pressed
	if total == 100:
		draw_units()
		pose_camera()
		return
	for side in 2:
		for start in range(0, sim.half, Battle.MAX_COMPANY):
			var node = MultiMeshInstance3D.new()
			node.multimesh = MultiMesh.new()
			node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			node.multimesh.mesh = actor_mesh
			node.multimesh.instance_count = mini(Battle.MAX_COMPANY,sim.half-start)
			node.material_override = army_material(side)
			node.set_meta("first",side*sim.half+start)
			add_child(node)
			batches.append(node)
	draw_units()
	pose_camera()

func draw_units():
	squad.visuals.visible = total == 100 and switches[0].button_pressed
	if squad.visuals.visible:
		squad._update_visuals()
	for batch in batches:
		batch.visible = switches[0].button_pressed
		if not batch.visible:
			continue
		var first = int(batch.get_meta("first"))
		var side = int(first >= sim.half)
		var mm = batch.multimesh
		mm.visible_instance_count = clampi(sim.counts[side] - first % sim.half,0,mm.instance_count)
		for j in mm.visible_instance_count:
			var p: Vector2 = sim.pos[first+j]
			mm.set_instance_transform(j,Transform3D(Basis.IDENTITY,Vector3(p.x*FIELD_SCALE,0.8,p.y*FIELD_SCALE)))

func advance():
	if total == 100:
		squad._physics_process(TICK)
	else:
		advance_rules()

func advance_rules():
	if switches[1].button_pressed:
		sim.formation_step()
	if switches[2].button_pressed:
		sim.combat_step()

func _physics_process(delta):
	if total == 100:
		return # NPCSquad drives this tier through its native formation hook.
	var start = Time.get_ticks_usec()
	elapsed += delta
	while elapsed + 0.0000001 >= TICK:
		elapsed -= TICK
		advance()
	sim_us = Time.get_ticks_usec()-start

func switch_camera():
	low = not low
	pose_camera()

func pose_camera():
	if low:
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		var x = 2.0+18.0*sin(fly_time*0.25)
		camera.position = Vector3(x,3.3,9.0+2.0*cos(fly_time*0.25))*FIELD_SCALE
		camera.look_at(Vector3(x+4,0,0)*FIELD_SCALE)
	else:
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = zoom*FIELD_SCALE
		var focus = Vector3(pan.x,0,pan.y)
		camera.position = focus+Vector3(0,43,26)*FIELD_SCALE
		camera.look_at(focus)

func _process(delta):
	fly_time += delta
	pan += Input.get_vector("ui_left","ui_right","ui_up","ui_down")*delta*16
	pose_camera()
	var start = Time.get_ticks_usec()
	draw_units()
	render_us = Time.get_ticks_usec()-start
	var label = ["桥前收列","纵队过桥","东岸展开","", "桥头接战","占领完成"][sim.phase]
	if sim.victor >= 0:
		label = ("蓝方" if sim.victor == 0 else "红方") + ("占领渡口" if sim.phase == 5 else "正在占点")
		set_flag_color(Color("#246baa") if sim.victor == 0 else Color("#b74132"))
	hud.text = "%s  ·  第 %d 队  |  蓝 %d / 红 %d  |  士气 %.0f%% / %.0f%%  |  占点 %.0f%%\n%s  |  模拟 %d μs/步  ·  实例提交 %d μs/帧  |  方向键平移，滚轮缩放" % [label,sim.company+1,sim.counts[0],sim.counts[1],100*sim.morale[0],100*sim.morale[1],100*abs(sim.control),"低空掠过" if low else "俯视指挥",sim_us,render_us]

func _input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			restart()
		elif event.keycode == KEY_C:
			switch_camera()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = maxf(15,zoom-4)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = minf(220,zoom+4)
