extends "res://game/labs/ford/ford.gd"

const Encounter = preload("res://game/labs/benchmark/encounter.gd")
const Art = preload("res://game/labs/benchmark/art/ford_art.gd")
const SoldierLOD = preload("res://game/labs/benchmark/art/paladin_army.glb")
const PaladinTexture = preload("res://assets/soldiers/paladin_albedo.jpeg")
const BreathShader = preload("res://game/labs/benchmark/art/breath.gdshader")
const Runner = preload("res://game/labs/benchmark/matrix.gd")
const SHOTS = ["俯视全军","贴地掠过","桥头受击"]
const LEVELS = ["只渲染","编队与接战","阴影与特效"]
var shot = 0
var level = 2
var busy = false
var dirty = {}
var redraw_pool = true
var force_all = false
var effect = Node3D.new()
var flame = MultiMeshInstance3D.new()
var art: Node3D
var army_scale := 1.0
var army_floor := 0.0
var team_materials: Array[StandardMaterial3D] = []
var markers = MultiMeshInstance3D.new()
var sun: DirectionalLight3D
var shot_menu = OptionButton.new()
var level_menu = OptionButton.new()
var matrix_button = Button.new()
var matrix_note = ""
var submit_us = 0
var effects_us = 0
var camera_us = 0
var submitted = 0

func _ready():
	super._ready()
	squad.set_physics_process(false)
	for toggle in switches:
		toggle.hide()
	sun = find_children("*","DirectionalLight3D",false,false)[0]
	for item in SHOTS:
		shot_menu.add_item(item)
	for item in LEVELS:
		level_menu.add_item(item)
	level_menu.select(level)
	bar.add_child(shot_menu)
	bar.add_child(level_menu)
	shot_menu.item_selected.connect(func(i): shot = i)
	level_menu.item_selected.connect(set_level)
	matrix_button.text = "跑完整矩阵"
	matrix_button.pressed.connect(func(): start_matrix())
	bar.add_child(matrix_button)
	build_effect()
	set_level(level)
	if "--matrix" in OS.get_cmdline_user_args():
		call_deferred("start_matrix")

func build_landmarks():
	art = Art.new()
	art.name = "FordArt"
	add_child(art)
	art.build()
	var environment := (find_children("*","WorldEnvironment",false,false)[0] as WorldEnvironment).environment
	var sky := Sky.new()
	var sky_paint := ProceduralSkyMaterial.new()
	sky_paint.sky_top_color = Color("#617a8b")
	sky_paint.sky_horizon_color = Color("#b8c2bf")
	sky_paint.ground_horizon_color = Color("#a3aaa0")
	sky_paint.ground_bottom_color = Color("#575745")
	sky_paint.sun_angle_max = 20.0
	sky.sky_material = sky_paint
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_color = Color("#c0d0df")
	environment.ambient_light_energy = .47
	environment.fog_enabled = true
	environment.fog_light_color = Color("#b2bcb9")
	environment.fog_density = .00185
	environment.fog_aerial_perspective = .06
	var light := find_children("*","DirectionalLight3D",false,false)[0] as DirectionalLight3D
	light.rotation_degrees = Vector3(-34,-55,0)
	light.light_color = Color("#fff0da")
	light.light_energy = 1.04
	light.directional_shadow_max_distance = 225.0

func build_actor_mesh():
	var model := SoldierLOD.instantiate()
	actor_mesh = (model.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D).mesh.duplicate()
	var bounds: AABB = actor_mesh.get_aabb()
	army_scale = 1.85/bounds.size.y
	army_floor = -bounds.position.y*army_scale+.025
	var plain := StandardMaterial3D.new()
	plain.albedo_texture = PaladinTexture
	plain.roughness = .82
	plain.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	actor_mesh.surface_set_material(0,plain)
	model.free()
	for tone in [Color("#bac9ea"), Color("#e1a88e")]:
		var uniform := plain.duplicate() as StandardMaterial3D
		uniform.albedo_color = tone
		team_materials.append(uniform)

func army_material(side: int) -> Material:
	return team_materials[side]

func set_flag_color(color: Color) -> void:
	art.set_standard(color.darkened(.18))

func build_effect():
	add_child(effect)
	var mat := ShaderMaterial.new()
	mat.shader = BreathShader
	var ember := QuadMesh.new()
	ember.size = Vector2.ONE
	setup_fx_batch(flame, ember, mat, 72)
	setup_fx_batch(markers, ember, mat, 64)
	effect.hide()

func setup_fx_batch(node: MultiMeshInstance3D, mesh: Mesh, mat: Material, count: int) -> void:
	effect.add_child(node)
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_colors = true
	node.multimesh.mesh = mesh
	node.multimesh.instance_count = count
	node.multimesh.custom_aabb = AABB(Vector3(-30,-2,-500),Vector3(140,27,1000))
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func set_level(i: int):
	level = i
	level_menu.select(i)
	if sun:
		sun.shadow_enabled = (i == 2)
	if i < 2:
		effect.hide()

func restart():
	super.restart()
	sim = Encounter.new(total)
	reset_drawing()
	elapsed = 0.0
	if total == 100:
		strategy.sync_bodies(squad)
		for i in 100:
			var tint := .92 + .08 * sin(i * 17.217)
			var tone := Color("#93aadc") if i<50 else Color("#d0907a")
			squad.visuals.multimesh.set_instance_color(i, Color(tone.r*tint,tone.g*tint,tone.b*tint))
	draw_units()
	if effect.is_inside_tree():
		effect.hide()

func reset_drawing():
	dirty.clear()
	for batch in batches:
		dirty[int(batch.get_meta("first"))] = true
	redraw_pool = true

func switch_camera():
	shot = (shot + 1) % SHOTS.size()
	shot_menu.select(shot)

func pose_camera():
	if not sim is Encounter:
		return
	if shot == 0:
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = maxf(zoom*2, 2.15*(absf(sim.band(ceili(sim.half/50.0)-1))+8)*FIELD_SCALE)
		var focus = Vector3(pan.x,0,pan.y)
		camera.position = focus + Vector3(0,camera.size*0.95,camera.size*0.38)
		camera.far = 2000
		camera.look_at(focus)
	else:
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		var focus = Vector3(32,1,0)
		if shot == 1:
			var front: Vector2 = sim.pos[mini(sim.company*50,sim.half-1)]
			focus = Vector3(front.x*FIELD_SCALE,1,front.y*FIELD_SCALE)
		var sway = 3*sin(sim.tick*0.035)
		camera.position = focus + (Vector3(-5+sway,2.2,6) if shot==1 else Vector3(-8,6,13))
		camera.look_at(focus)

func mark_motion(old_company: int, old_settled: bool, old_phase: int):
	redraw_pool = true
	if sim.relay:
		for first in sim.relay_moved:
			dirty[first] = true
		return
	if old_phase < 4:
		dirty[old_company*50] = true
		if not old_settled:
			for first in range(sim.half,sim.half*2,50):
				dirty[first] = true

func draw_units():
	submitted = 0
	if total == 100:
		if redraw_pool or force_all:
			squad._update_visuals()
			submitted = 100
		redraw_pool = false
		return
	for batch in batches:
		var first = int(batch.get_meta("first"))
		var mm = batch.multimesh
		var count = clampi(sim.counts[int(first>=sim.half)] - first%sim.half,0,mm.instance_count)
		# Parent restart draws one frame with its base Battle before Encounter
		# replaces it. Only the latter owns a company-level living count.
		if sim is Encounter and sim.relay:
			count = mini(sim.batch_living(first),mm.instance_count)
		if mm.visible_instance_count != count:
			mm.visible_instance_count = count
		if not force_all and not dirty.has(first):
			continue
		var facing := -PI*.5 if first<sim.half else PI*.5
		var basis := Basis(Vector3.UP,facing).scaled(Vector3.ONE*army_scale)
		for j in count:
			var p: Vector2 = sim.pos[first+j]
			var deck := .09 if absf(p.x) <= 5.4 and absf(p.y)<1.6 else 0.0
			mm.set_instance_transform(j,Transform3D(basis,Vector3(p.x*FIELD_SCALE,army_floor+deck,p.y*FIELD_SCALE)))
		submitted += count
	dirty.clear()

func visual_step():
	var start = Time.get_ticks_usec()
	pose_camera()
	camera_us = Time.get_ticks_usec()-start
	start = Time.get_ticks_usec()
	draw_units()
	submit_us = Time.get_ticks_usec()-start
	start = Time.get_ticks_usec()
	var age: int = sim.tick-sim.impact_at
	effect.visible = level == 2 and sim.impact_at >= 0 and age < 24
	if effect.visible:
		var plume: MultiMesh = flame.multimesh
		for i in plume.instance_count:
			var t := fposmod(float(i)*.618034+age*.064,1.0)
			var swirl := float(i)*2.39996+age*.20
			var spread := .25+2.4*t*t
			var size := (.55+2.7*t)*(1.0+sin(float(i)*73.7)*.20)
			var p := Vector3(20.5+t*18.0,4.3-3.65*t+sin(swirl)*spread*.53,
				sim.aim_z*FIELD_SCALE+cos(swirl)*spread)
			var fade := smoothstep(0.0,.16,t)*(1.0-smoothstep(.64,1.0,t))*sin(PI*float(age+1)/25.0)
			plume.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3(size*1.56,size,size)),p))
			plume.set_instance_color(i,Color(1.0,.49+t*.39,.12,fade))
		markers.multimesh.visible_instance_count = mini(64,sim.impact_ids.size())
		for j in markers.multimesh.visible_instance_count:
			var p: Vector2 = sim.pos[sim.impact_ids[j]]
			var rise := Vector3(sin(j*6.7)*age*.025, .55+age*.083, cos(j*3.2)*age*.018)
			markers.multimesh.set_instance_transform(j,Transform3D(Basis.from_scale(Vector3(.57,1.07,.57)),Vector3(p.x*FIELD_SCALE,0,p.y*FIELD_SCALE)+rise))
			markers.multimesh.set_instance_color(j,Color(1.0,.55,.11,float(24-age)/24.0))

	effects_us = Time.get_ticks_usec()-start

func step_live():
	var old_company = sim.company
	var old_phase = sim.phase
	var old_settled = sim.settled
	sim.step()
	mark_motion(old_company,old_settled,old_phase)

func _physics_process(delta):
	if busy or level == 0 or sim.phase == 5:
		return
	elapsed += delta
	while elapsed+0.0000001 >= TICK:
		elapsed -= TICK
		step_live()
		if total == 100:
			strategy.sync_bodies(squad)

func _process(delta):
	if busy:
		return
	pan += Input.get_vector("ui_left","ui_right","ui_up","ui_down")*delta*16
	visual_step()
	var phase_name = ["桥前收列","纵队过桥","东岸展开","","桥头接战","占领完成"][sim.phase]
	if sim.relay and sim.contact_at >= 0 and sim.phase < 4:
		phase_name = "前队交战 · 后队过桥"
	hud.text = "%s　蓝 %d · 红 %d　展开 %d 队　龙息命中 %d　占点 %.0f%%\n%s　%s　模拟步 %d　实例提交 %d μs　%s" % [phase_name,sim.counts[0],sim.counts[1],sim.deployed_companies,sim.impact_ids.size(),100*abs(sim.control),SHOTS[shot],LEVELS[level],sim.tick,submit_us,matrix_note]
	if sim.victor >= 0:
		set_flag_color(Color("#246baa") if sim.victor == 0 else Color("#b74132"))

func _input(event):
	if not busy:
		super._input(event)

func start_matrix():
	if busy:
		return
	busy = true
	for child in bar.get_children():
		if child is BaseButton:
			child.disabled = true
	var runner = Runner.new()
	var passed = await runner.run(self)
	if "--matrix" in OS.get_cmdline_user_args():
		get_tree().quit(0 if passed else 1)
		return
	for child in bar.get_children():
		if child is BaseButton:
			child.disabled = false
	total = 100
	bar.get_child(2).select(0)
	shot = 0
	shot_menu.select(0)
	set_level(2)
	restart()
	busy = false
