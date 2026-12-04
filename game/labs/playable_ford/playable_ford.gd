extends "res://game/labs/benchmark/benchmark.gd"
const Assault = preload("res://game/labs/playable_ford/assault.gd")
const Flight = preload("res://game/labs/playable_ford/flight.gd")
const Aim = preload("res://game/labs/playable_ford/aim.gd")
const Formation = preload("res://game/labs/playable_ford/formation_presentation.gd")
const AudioCues = preload("res://game/labs/playable_ford/audio/cues.gd")
const HUD = preload("res://game/labs/playable_ford/mission_hud.gd")
const GOLD := Color("#d8ae66")
const BLUE := Color("#85b7e4")
const RUST := Color("#cf806a")
var wyvern := Flight.new()
var mission_ui := HUD.new()
var sound := AudioCues.new()
var target_ring: MeshInstance3D
var flag_ring: MeshInstance3D
var flying_view := true
var started := false
var locks_cursor := false
var firing := false
var order_queued := false
var aimed_at := Vector3.INF
var preview_hits := 0
var stream_from := Vector3.ZERO
var stream_to := Vector3.ZERO
var status_notice := ""
var notice_until := -1
var snap_camera := true

func _ready() -> void:
	strategy.free() # Replace the unattached default strategy, not a live node.
	strategy = Formation.new()
	super._ready()
	bar.get_parent().get_parent().hide()
	add_child(wyvern)
	add_child(sound)
	var layer := CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	layer.add_child(mission_ui)
	mission_ui.game = self
	mission_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mission_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flag_ring = make_ring("CaptureRing",4.15,.105,GOLD)
	flag_ring.position = Vector3(Assault.FLAG.x*FIELD_SCALE,.034,Assault.FLAG.y*FIELD_SCALE)
	target_ring = make_ring("BreathFootprint",Assault.RADIUS,.065,GOLD)
	set_level(2)
	refresh(1.0/60.0)

func make_ring(label: String, radius: float, line: float, tint: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = label
	var mesh := TorusMesh.new()
	mesh.rings = 72
	mesh.ring_segments = 6
	mesh.inner_radius = radius-line
	mesh.outer_radius = radius+line
	instance.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color.a = .69
	instance.material_override = m
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance

func restart() -> void:
	super.restart()
	sim = Assault.new()
	squad.set_physics_process(false)
	strategy.sync_bodies(squad)
	redraw_pool = true
	draw_units()
	elapsed = 0.0
	started = false
	flying_view = true
	snap_camera = true
	firing = false
	order_queued = false
	notice_until = -1
	status_notice = ""
	if wyvern.is_inside_tree():
		wyvern.reset()
		sound.stop_all()
		input_capture(false)
		refresh(1.0/60.0)

func input_capture(value: bool) -> void:
	locks_cursor = value
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if value else Input.MOUSE_MODE_VISIBLE

func _exit_tree() -> void:
	if locks_cursor:
		input_capture(false)

func begin() -> void:
	started = true
	notice("飞向盾阵，别追着我军的渡桥队伍打。",100)

func notice(message: String, ticks: int = 78) -> void:
	status_notice = message
	notice_until = sim.tick+ticks

func toggle_view() -> void:
	flying_view = not flying_view
	snap_camera = true
	if not flying_view:
		input_capture(false)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if flying_view and started and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
			wyvern.turn(event.relative*.0033)
		return
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		if not started:
			begin()
			input_capture(true)
		elif flying_view and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:
			input_capture(true)
		elif flying_view:
			firing = true
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	match key:
		KEY_ENTER:
			if sim.phase == 5:
				restart()
			elif not started:
				begin()
		KEY_ESCAPE: input_capture(false)
		KEY_R: restart()
		KEY_TAB:
			toggle_view()
			get_viewport().set_input_as_handled()
		KEY_F:
			if started:
				order_queued = true
		KEY_X:
			if started and flying_view:
				firing = true

func turn_with_keys(delta: float) -> void:
	var side := float(Input.is_physical_key_pressed(KEY_RIGHT))-float(Input.is_physical_key_pressed(KEY_LEFT))
	var lift := float(Input.is_physical_key_pressed(KEY_DOWN))-float(Input.is_physical_key_pressed(KEY_UP))
	wyvern.turn(Vector2(side*1.25,lift*.91)*delta)

func _physics_process(delta: float) -> void:
	if not started or sim.phase==5:
		return
	if flying_view:
		turn_with_keys(delta)
		var move := Vector2(
			float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),
			float(Input.is_physical_key_pressed(KEY_W))-float(Input.is_physical_key_pressed(KEY_S)))
		var climb := float(Input.is_physical_key_pressed(KEY_E) or Input.is_physical_key_pressed(KEY_SPACE)) - float(Input.is_physical_key_pressed(KEY_Q))
		wyvern.move(delta,move,climb,Input.is_physical_key_pressed(KEY_SHIFT),art)
	refresh_aim()
	if firing:
		firing = false
		try_breath()
	if order_queued:
		order_queued = false
		if sim.order_push():
			sound.rally()
			notice("推进号令已送达，前队正在推进！",105)
		elif sim.stage<1:
			notice("前队还在渡桥，先等部队展开。")
		elif sim.push_ordered:
			notice("前队已经收到推进号令。")
		elif sim.stage==1:
			notice("盾阵未松动，先用龙息压制。")
	elapsed += delta
	while elapsed+0.0000001>=TICK:
		elapsed -= TICK
		var previous_stage: int = sim.stage
		sim.step()
		if previous_stage==0 and sim.stage==1:
			sound.signal_contact()
			notice("前队已展开。瞄准红方盾阵，压制后按 F 推进。",120)
		elif previous_stage==1 and sim.stage==2:
			notice("守军后撤，等步兵进旗圈。" if sim.victor==0 else "蓝方失去攻势，守军正在夺回桥头。",130)
		if previous_stage<3 and sim.stage==3:
			sound.ceremony(sim.victor==0)
			input_capture(false)
		strategy.sync_bodies(squad)
		# Keep the hardware benchmark independent. Its soldiers always use the
		# authored replay poses; the mission reads actual tactical facing.
		redraw_pool = true

func refresh_aim() -> void:
	if not flying_view or not wyvern.is_inside_tree():
		aimed_at = Vector3.INF
		preview_hits = 0
		return
	var ray := camera.project_ray_normal(get_viewport().get_visible_rect().size*.5)
	aimed_at = Aim.ground_hit(camera.global_position,ray,Callable(art,"ground"),-.96)
	preview_hits = 0
	if Aim.in_range(wyvern.mouth(),aimed_at):
		preview_hits = sim.targets_at(Vector2(aimed_at.x,aimed_at.z)).size()

func can_aim() -> bool:
	return aimed_at.is_finite() and Aim.in_range(wyvern.mouth(),aimed_at)

func try_breath() -> void:
	if sim.stage>=2:
		return
	if sim.ready_in()>0:
		notice("龙息还在恢复。",46)
		return
	if not can_aim():
		notice("压低视线或靠近。准星变红时能压制盾阵。")
		return
	stream_from = wyvern.mouth()
	stream_to = aimed_at+Vector3.UP*.77
	var hits: int = sim.cast_breath(Vector2(aimed_at.x,aimed_at.z))
	if hits>=0:
		sound.ignite(stream_from)
	if hits>=6 and sim.stage==1 and not sim.push_ordered:
		notice("压制 %d 名守军！现在按 F 推进。" % hits,Assault.OPEN_TICKS)
	elif hits>=6 and sim.stage==0:
		notice("盾阵短暂松动，但我军还没展开。",100)
	elif hits>0:
		notice("龙息擦中 %d 人，瞄准盾阵中央。" % hits)
	else:
		notice("龙息未命中盾阵。",80)

func pose_camera() -> void:
	# Parent calls this from restart before the mission's dragon is in the tree.
	if wyvern.is_inside_tree() and sim is Assault:
		update_camera(1.0/60.0)

func update_camera(delta: float) -> void:
	if not flying_view:
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 66.0
		camera.position = Vector3(17,74,31)
		camera.look_at(Vector3(17,0,0))
		return
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.far = 720.0
	camera.fov = lerpf(camera.fov,68.0+minf(10.0,wyvern.flight_velocity.length()*.40),1.0-exp(-4.2*delta))
	var forward := wyvern.direction()
	var right := forward.cross(Vector3.UP)
	var view := wyvern.view_direction()
	var desired := wyvern.position-forward*13.8+Vector3.UP*5.5+right*5.50
	if snap_camera:
		camera.position = desired
		snap_camera = false
	else:
		camera.position = camera.position.lerp(desired,1.0-exp(-10.0*delta))
	var age: int = sim.tick-sim.impact_at
	var kick := .011*(1.0-float(age)/14.0) if sim.impact_at>=0 and age<14 else 0.0
	camera.look_at(camera.position+view+right*kick*sin(sim.tick*2.77)+Vector3.UP*kick*.44)

func show_vfx() -> void:
	var age: int = sim.tick-sim.impact_at
	effect.visible = sim.impact_at>=0 and age<24 and sim.phase<5
	if not effect.visible:
		return
	var v := stream_to-stream_from
	var side := v.normalized().cross(Vector3.UP)
	var mm: MultiMesh = flame.multimesh
	for i in mm.instance_count:
		var t := fposmod(float(i)*.618034+age*.073,1.0)
		var angle := i*2.39996+age*.21
		var spread := t*t*1.9
		var q := stream_from+v*t+side*(cos(angle)*spread)+Vector3.UP*sin(angle)*spread*.76
		var radius := .44+2.5*t
		var fade := (1.0-smoothstep(.78,1.0,t))*sin(PI*float(age+1)/25.0)
		fade *= smoothstep(0.0,.13,t)*(1.0-smoothstep(float(age)*.22,float(age)*.22+.15,t))
		var basis := Basis.from_scale(Vector3(radius*1.4,radius,radius))
		mm.set_instance_transform(i,Transform3D(basis,q))
		mm.set_instance_color(i,Color(1.0,.56+t*.24,.12,fade*.78))
	var marks: MultiMesh = markers.multimesh
	marks.visible_instance_count = mini(sim.impact_ids.size(),marks.instance_count)
	for j in marks.visible_instance_count:
		var p: Vector2 = sim.pos[sim.impact_ids[j]]*FIELD_SCALE
		marks.set_instance_transform(j,Transform3D(Basis.from_scale(Vector3(.38,.72,.38)),
			Vector3(p.x+sin(j*3.0)*.27,.62+age*.085,p.y)))
		marks.set_instance_color(j,Color(1,.58,.18,clampf((23.0-age)/25.0,0,1)))

func refresh(delta: float) -> void:
	update_camera(delta)
	refresh_aim()
	draw_units()
	show_vfx()
	if target_ring:
		target_ring.visible = started and flying_view and can_aim() and sim.stage<2 and preview_hits>0
		if target_ring.visible:
			target_ring.position = aimed_at+Vector3.UP*.041
			target_ring.material_override.albedo_color = Color(RUST,.69) if preview_hits>=6 else Color(GOLD,.53)
	if flag_ring:
		flag_ring.material_override.albedo_color = Color(GOLD,.38) if sim.victor<0 else Color(BLUE if sim.victor==0 else RUST,.72)
	if sim.victor>=0:
		set_flag_color(BLUE if sim.victor==0 else RUST)
	mission_ui.queue_redraw()

func _process(delta: float) -> void:
	if wyvern.is_inside_tree():
		refresh(delta)
