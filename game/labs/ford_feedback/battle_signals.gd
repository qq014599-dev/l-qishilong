extends "res://game/labs/ford_mission/first_mission.gd"
const GuardFormation = preload("res://game/labs/ford_feedback/guard_formation.gd")
const GuardSkin = preload("res://game/labs/ford_feedback/guard_skin.gdshader")
const FieldAudio = preload("res://game/labs/ford_feedback/field_audio.gd")
var guard_draw: MultiMeshInstance3D
var battlefield_audio: Node3D
var text_off := false

func _ready() -> void:
	super._ready()
	var old_strategy: Node = strategy
	strategy = GuardFormation.new()
	strategy.field = self
	add_child(strategy)
	squad.formation_behavior = strategy
	squad.set_terrain_source(strategy)
	old_strategy.queue_free()
	strategy.sync_bodies(squad)
	build_red_guard()
	# The glTF's original front is +Z. Presentation uses -Z as the look axis.
	# Correct the visible bodies only in this scene.
	squad._model_transform.basis = squad._model_transform.basis.rotated(Vector3.UP,PI)
	battlefield_audio = FieldAudio.new()
	add_child(battlefield_audio)
	redraw_pool = true
	refresh(1.0/60.0)

func restart() -> void:
	super.restart()
	if is_instance_valid(battlefield_audio):
		battlefield_audio.reset()
	text_off = false

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode if event.physical_keycode!=0 else event.keycode
		if key==KEY_H and started and sim.stage<3:
			text_off = not text_off
			mission_ui.visible = not text_off
			get_viewport().set_input_as_handled()
			return
	super._input(event)

func try_breath() -> void:
	super.try_breath()
	if is_instance_valid(battlefield_audio):
		battlefield_audio.update_for(sim)

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if is_instance_valid(battlefield_audio):
		battlefield_audio.update_for(sim)

func build_red_guard() -> void:
	var source: MultiMesh = squad.visuals.multimesh
	var mesh := source.mesh.duplicate() as ArrayMesh
	var shader := ShaderMaterial.new()
	shader.shader = GuardSkin
	shader.set_shader_parameter("armor_texture",preload("res://assets/soldiers/paladin_albedo.jpeg"))
	for surface in mesh.get_surface_count():
		mesh.surface_set_material(surface,shader)
	var mm := MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.use_custom_data=true
	mm.mesh=mesh
	mm.instance_count=sim.half
	mm.visible_instance_count=0
	guard_draw=MultiMeshInstance3D.new()
	guard_draw.name="AnimatedGuardPlate"
	guard_draw.multimesh=mm
	add_child(guard_draw)

func refresh(delta: float) -> void:
	super.refresh(delta)
	if is_instance_valid(guard_draw):
		animate_red_guard()
		mission_ui.visible = not text_off or sim.stage>=3 or not started

func guard_payload(index: int) -> Color:
	return Color(strategy.shield_lift(index),strategy.shoulder_drop(index),strategy.shield_shock(index),1.0)

func animate_red_guard() -> void:
	var mm := guard_draw.multimesh
	var source: MultiMesh = squad.visuals.multimesh
	# Red slots are no longer rendered by the original pool. This replaces
	# draw instances rather than adding a second model or doubling triangles.
	source.visible_instance_count=mini(sim.half,squad.selected_count)
	var alive_count: int=mini(sim.counts[1],mm.instance_count)
	mm.visible_instance_count=alive_count
	var cluster:=AABB()
	for j in alive_count:
		var idx: int=sim.half+j
		var body: RigidBody3D=squad.bodies[idx]
		var xf: Transform3D=strategy.get_fighting_pose(idx,body.global_transform)*squad._model_transform
		mm.set_instance_transform(j,xf)
		var dye: float = .92 + .08 * sin(idx * 17.217)
		mm.set_instance_color(j,Color("#d0907a")*Color(dye,dye,dye))
		mm.set_instance_custom_data(j,guard_payload(idx))
		cluster=AABB(xf.origin,Vector3.ZERO) if j==0 else cluster.expand(xf.origin)
	mm.custom_aabb=cluster.grow(2.4)
