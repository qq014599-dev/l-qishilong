extends "res://game/labs/playable_ford/playable_ford.gd"
const RouteRules = preload("res://game/labs/ford_counterplay/route_assault.gd")
const RouteHUD = preload("res://game/labs/ford_counterplay/route_hud.gd")
const WardShader = preload("res://game/labs/ford_counterplay/ward.gdshader")
const TEAL := Color("#8ad9cf")
var ward: MeshInstance3D
var ward_mat: ShaderMaterial
var ward_tell: MeshInstance3D
var tell_mat: ShaderMaterial
var route_circles: Array[MeshInstance3D] = []
var current_route := RouteRules.FRONT
var block_preview := false

func _ready() -> void:
	mission_ui.free()
	mission_ui = RouteHUD.new()
	super._ready()
	build_ward()
	for sign_z in [-1,1]:
		var marker := make_ring("SideApproach",1.62,.093,TEAL)
		var p := Vector3(33.8,.05,float(sign_z)*15.0)
		p.y = art.ground(p.x,p.z)+.05
		marker.position = p
		route_circles.append(marker)
	refresh(1.0/60.0)

func restart() -> void:
	super.restart()
	sim = RouteRules.new()
	strategy.sync_bodies(squad)
	redraw_pool = true
	draw_units()
	current_route = RouteRules.FRONT
	block_preview = false
	if wyvern.is_inside_tree():
		refresh(1.0/60.0)

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if started and sim is RouteRules:
		sim.observe_dragon(Vector2(wyvern.position.x,wyvern.position.z))

func build_ward() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 40:
		var left := float(i)/40.0
		var right := float(i+1)/40.0
		vertex(surface,left,0.0)
		vertex(surface,right,0.0)
		vertex(surface,right,1.0)
		vertex(surface,left,0.0)
		vertex(surface,right,1.0)
		vertex(surface,left,1.0)
	surface.generate_normals()
	ward = MeshInstance3D.new()
	ward.name = "FrontalWard"
	ward.mesh = surface.commit()
	ward.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ward_mat = ShaderMaterial.new()
	ward_mat.shader = WardShader
	ward.material_override = ward_mat
	add_child(ward)
	ward_tell = MeshInstance3D.new()
	ward_tell.name = "WardTurnTelegraph"
	ward_tell.mesh = ward.mesh
	ward_tell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tell_mat = ward_mat.duplicate()
	tell_mat.set_shader_parameter("telegraph",true)
	ward_tell.material_override = tell_mat
	add_child(ward_tell)

func place_ward(node: MeshInstance3D, normal: Vector2) -> void:
	var p: Vector2 = sim.ward_center()+normal*3.0
	node.position = Vector3(p.x,art.ground(p.x,p.y),p.y)
	node.rotation.y = atan2(normal.y,-normal.x)

func vertex(surface: SurfaceTool,u: float,v: float) -> void:
	surface.set_uv(Vector2(u,v))
	var z := lerpf(-10.0,10.0,u)
	var x := sin(u*PI)*-1.0+.70*v
	var y := .10+v*(2.8+.5*sin(u*PI))
	surface.add_vertex(Vector3(x,y,z))

func refresh_aim() -> void:
	super.refresh_aim()
	block_preview = false
	if not sim is RouteRules or not wyvern.is_inside_tree():
		return
	var from := Vector2(wyvern.position.x,wyvern.position.z)
	var at := Vector2(aimed_at.x,aimed_at.z) if aimed_at.is_finite() else Vector2(34.0,0.0)
	current_route = sim.route_for(from,at)
	block_preview = preview_hits>0 and sim.ward_covers(from)
	if block_preview or preview_hits<sim.minimum_targets(current_route):
		preview_hits = 0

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
	var origin := Vector2(wyvern.position.x,wyvern.position.z)
	var target := Vector2(aimed_at.x,aimed_at.z)
	var hits: int = sim.cast_from(origin,target)
	if hits<0:
		return
	sound.ignite(stream_from)
	if sim.impact_kind==RouteRules.BLOCKED:
		var face: Vector2 = sim.ward_face
		var plane: Vector2 = sim.ward_center()+face*3.0
		var line := stream_to-stream_from
		var direction := Vector2(line.x,line.z)
		var denom := direction.dot(face)
		if absf(denom)>.01:
			var start := Vector2(stream_from.x,stream_from.z)
			var alpha := clampf((plane-start).dot(face)/denom,.15,1.0)
			stream_to = stream_from+line*alpha
		notice("龙息被护盾挡住。改走未设防的一侧。",95)
	elif hits>=sim.minimum_targets(sim.impact_kind) and sim.stage==1 and not sim.push_ordered:
		notice("从侧面压制了 %d 人。按 F 推进。" % hits if sim.impact_kind==RouteRules.FLANK
			else "正面压制 %d 人。按 F 推进。" % hits,sim.window_for(sim.impact_kind))
	elif hits>=6 and sim.stage==0:
		notice("守军短暂松动，等我军展开再接应。",95)
	elif hits>0:
		notice("龙息擦中 %d 人，瞄准盾阵中央。" % hits)
	else:
		notice("龙息未命中盾阵。",80)

func refresh(delta: float) -> void:
	super.refresh(delta)
	if not sim is RouteRules:
		return
	for marker in route_circles:
		marker.visible = started and sim.stage<2 and not sim.push_ordered
		var covered: bool = sim.ward_covers(Vector2(marker.position.x,marker.position.z))
		marker.material_override.albedo_color = Color(RUST if covered else TEAL,.69 if not flying_view else .38)
	if not is_instance_valid(ward):
		return
	ward.visible = started and sim.ward_left()>0 and sim.stage<2
	ward_tell.visible = ward.visible and sim.turning()
	if not ward.visible:
		return
	place_ward(ward,sim.ward_face)
	if ward_tell.visible:
		place_ward(ward_tell,sim.ward_next)
		var progress := 1.0-float(sim.ward_turn_at-sim.tick)/RouteRules.TURN_TELL
		tell_mat.set_shader_parameter("strength",lerpf(.60,1.0,progress))
	var rise := 1.0 if sim.guard_live() else 1.0-float(sim.ward_raised_at-sim.tick)/float(RouteRules.WARD_CHARGE)
	ward.scale.y = lerpf(.14,1.0,clampf(rise,0.0,1.0))
	ward_mat.set_shader_parameter("strength",lerpf(.34,.92,clampf(rise,0.0,1.0)))
	var flare := 0.0
	if sim.impact_kind==RouteRules.BLOCKED:
		flare = clampf(1.0-float(sim.tick-sim.impact_at)/22.0,0.0,1.0)
	ward_mat.set_shader_parameter("flare",flare)
