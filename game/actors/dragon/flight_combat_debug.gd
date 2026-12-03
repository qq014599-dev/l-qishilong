extends Node
const CRUISE_HEAD_RESPONSE := 9.0
const CRUISE_BODY_RESPONSE := 3.6
const CRUISE_KEY_TURN_RATE := 0.65
const CRUISE_HEAD_RATE := 1.9
const CRUISE_BODY_RATE := 1.0
const CRUISE_MAX_LEAD := 0.68
const CRUISE_MAX_BANK := 0.36

const FIELDS:=[
	[&"breath_slow","飞行喷火减速幅度",0.0,90.0,5.0,55.0,"%"],
	[&"transition","加减速过渡时间",0.2,2.0,0.1,0.8,"秒"],
	[&"camera_transition","飞行镜头平滑过渡时间",0.2,3.0,0.1,0.8,"秒"],
	[&"hover_speed","滞空平移速度",1.0,15.0,0.5,5.0,"米/秒"],
	[&"hover_sink","滞空自然下降速度",0.0,3.0,0.1,0.7,"米/秒"],
	[&"hover_rise","滞空上升速度",1.0,15.0,0.5,6.0,"米/秒"],
	[&"hover_down","滞空主动下降速度",1.0,15.0,0.5,5.0,"米/秒"],
	[&"camera_back","空中喷火镜头后拉",0.0,18.0,0.5,9.0,"体型基准米"],
	[&"camera_up","空中喷火镜头抬高",0.0,8.0,0.25,2.5,"体型基准米"],
	[&"camera_side","空中喷火镜头侧移",-8.0,8.0,0.25,4.0,"体型基准米"],
	[&"camera_fov","空中喷火视野",45.0,100.0,1.0,80.0,"度"],
	[&"wing_rate","滞空扇翼动画速度",0.5,1.8,0.1,1.0,"倍"],
	[&"bob","滞空身体轻微起伏",0.0,0.6,0.05,0.12,"米"],
	[&"bank","低速侧移倾斜",0.0,15.0,1.0,6.0,"度"],
]
@export_range(0.2, 3.0, 0.1) var default_camera_transition := 0.8
var settings:Dictionary={}
var enabled:=true
var hovering:=false
var hover_yaw:=0.0
var breath_weight:=0.0
var _dragon:CharacterBody3D
var _panel:CanvasLayer
var _group:VBoxContainer
var _stats:Label
var _clock:=0.0
var _camera_owned:=false
var _camera_offset:=Vector3.ZERO
var _camera_base_position:=Vector3.ZERO
var _camera_base_length:=0.0
var _camera_base_fov:=68.0
var _camera_rotation:=Quaternion.IDENTITY
var _visual_position:=Vector3.ZERO
var _visual_rotation:=Vector3.ZERO
var _visual_owned:=false
var _marker:MeshInstance3D
var _marker_material:StandardMaterial3D
var _exclude:Array[RID]=[]
var _target_distance:=0.0
var _in_range:=false
var _spins:Dictionary={}
var _range_known:=false
var _wing_animation:StringName=&""
var _wing_previous_rate:=1.0
var _cruise_turn_ready := false
var _cruise_look_yaw := 0.0
var _cruise_bank := 0.0
func _ready() -> void:
	process_physics_priority=170;process_priority=170
	for field in FIELDS:settings[field[0]]=field[5]
	settings[&"camera_transition"] = default_camera_transition
	call_deferred("_setup")
func _setup() -> void:
	_dragon=get_parent().get_node("Dragon");_panel=get_parent().get_node("RuntimeTuning")
	_visual_position=_dragon.visual_root.position;_visual_rotation=_dragon.visual_root.rotation
	_exclude=[_dragon.get_rid(),get_parent().get_node("Player").get_rid()]
	_marker=MeshInstance3D.new();_marker.mesh=TorusMesh.new();_marker.mesh.inner_radius=1.1;_marker.mesh.outer_radius=1.35
	_marker.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker_material=StandardMaterial3D.new();_marker_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	_marker.material_override=_marker_material;add_child(_marker);_marker.hide()
	_build_ui()
	_panel._hint.text+="\nCtrl+F5：飞行与滞空  ·  飞行中 V：切换滞空"
func set_hover(value:bool) -> void:
	if _dragon==null or not enabled:return
	if value and (not _dragon.flight_mode or not _dragon.control_enabled or _dragon.tuning_paused):return
	if value and not hovering:hover_yaw=_dragon._lava_flight_yaw if _dragon.lava_held else _dragon.global_rotation.y
	hovering=value

func uses_cruise_turn() -> bool:
	return enabled and _dragon != null and _dragon.flight_mode and _dragon.control_enabled \
		and not hovering and not _dragon.tuning_paused and not _dragon.action_locked \
		and not _dragon.lava_held and not _dragon.lava_breath.is_active()

func update_cruise_turn(input_vector: Vector2, delta: float) -> bool:
	if not uses_cruise_turn():
		_cruise_turn_ready = false
		_cruise_bank = 0.0
		return false

	# Keyboard and mouse both update the same requested heading. The neck and
	# body below limit how quickly the dragon can follow their combined input.
	_dragon.camera_yaw = wrapf(_dragon.camera_yaw - input_vector.x * CRUISE_KEY_TURN_RATE * delta, -PI, PI)
	var moving := input_vector.length_squared() > 0.01
	var body_yaw: float = _dragon.rotation.y
	if not _cruise_turn_ready:
		_cruise_look_yaw = body_yaw
		_cruise_turn_ready = true
	var body_step := 0.0
	if moving:
		# Follow the neck's previous heading. The head starts the turn, then
		# the body and velocity trace the same arc behind it.
		var lag := angle_difference(body_yaw, _cruise_look_yaw)
		body_step = clampf(lag * (1.0 - exp(-CRUISE_BODY_RESPONSE * delta)),
			-CRUISE_BODY_RATE * delta, CRUISE_BODY_RATE * delta)
		body_yaw = wrapf(body_yaw + body_step, -PI, PI)
		_dragon.rotation.y = body_yaw

	var requested_yaw: float = _dragon.camera_yaw if moving else body_yaw
	var error := angle_difference(_cruise_look_yaw, requested_yaw)
	var head_step := clampf(error * (1.0 - exp(-CRUISE_HEAD_RESPONSE * delta)),
		-CRUISE_HEAD_RATE * delta, CRUISE_HEAD_RATE * delta)
	var lead := angle_difference(body_yaw, _cruise_look_yaw + head_step)
	_cruise_look_yaw = body_yaw + clampf(lead, -CRUISE_MAX_LEAD, CRUISE_MAX_LEAD)
	var bank_weight := clampf(body_step / maxf(CRUISE_BODY_RATE * delta, 0.0001), -1.0, 1.0)
	var speed_weight := clampf(float(_dragon.current_flight_speed) / 12.0, 0.0, 1.0)
	_cruise_bank = -CRUISE_MAX_BANK * bank_weight * speed_weight
	return true

func get_cruise_neck_yaw() -> float:
	if not _cruise_turn_ready or not uses_cruise_turn():
		return 0.0
	return angle_difference(float(_dragon.rotation.y), _cruise_look_yaw)

func move(direction:Vector3,sprinting:bool,space_held:bool,delta:float) -> void:
	_dragon.flight_elapsed_time+=delta
	var response:=1.0-exp(-5.0*delta/float(settings[&"transition"]))
	breath_weight=lerpf(breath_weight,1.0 if _dragon.lava_held else 0.0,response)
	var scale:float=_dragon.get_effective_movement_speed_scale()
	var target:=Vector3.ZERO
	if hovering:
		target=direction*float(settings[&"hover_speed"])
		target.y=-float(settings[&"hover_sink"])
		if space_held or Input.is_key_pressed(KEY_E):target.y=float(settings[&"hover_rise"])
		elif Input.is_key_pressed(KEY_Q):target.y=-float(settings[&"hover_down"])
	else:
		var t:=clampf(_dragon.flight_elapsed_time/_dragon.FLIGHT_CURVE_SECONDS,0,1)
		var speed:=lerpf(_dragon.FLIGHT_MIN_SPEED*scale,(_dragon.FLIGHT_BOOST_SPEED if sprinting else _dragon.FLIGHT_MAX_SPEED)*scale,t*t*(3-2*t))
		speed*=1.0-breath_weight*float(settings[&"breath_slow"])*0.01
		target=direction*speed
		target.y=-_dragon.GLIDE_SINK_SPEED*scale
		if space_held or Input.is_key_pressed(KEY_E):target.y=_dragon.VERTICAL_SPEED*scale
		elif Input.is_key_pressed(KEY_Q):target.y=-_dragon.LAND_DESCEND_SPEED*scale
	if hovering:
		_dragon.velocity=_dragon.velocity.lerp(target,response)
	else:
		# The controller supplies a smoothly steered heading for ordinary cruise
		# and the retained heading while breathing.
		var horizontal_speed:=lerpf(float(_dragon.current_flight_speed),Vector2(target.x,target.z).length(),response)
		var horizontal:=direction*horizontal_speed if direction.length_squared()>0.01 else Vector3(_dragon.velocity.x,0,_dragon.velocity.z)*(1-response)
		_dragon.velocity=Vector3(horizontal.x,lerpf(_dragon.velocity.y,target.y,response),horizontal.z)
	_dragon.current_flight_speed=Vector2(_dragon.velocity.x,_dragon.velocity.z).length()
func camera_offset(base:Vector3) -> Vector3:
	if not enabled or _dragon==null or not _dragon.flight_mode:return base
	return base+Vector3(settings[&"camera_side"],settings[&"camera_up"],settings[&"camera_back"])*breath_weight
func camera_fov(base:float) -> float:
	return lerpf(base,float(settings[&"camera_fov"]),breath_weight) if enabled and _dragon.flight_mode else base
func uses_flight_camera() -> bool:
	return enabled and _dragon!=null and _dragon.flight_mode and _dragon.control_enabled and not _dragon.aim_camera.preview
func begin_camera_aim() -> void:
	if not uses_flight_camera() or _camera_owned:return
	_camera_owned=true
	_camera_offset=Vector3.ZERO
	var size:float=_dragon.dragon_size_multiplier
	_camera_base_position=_dragon.camera_pivot.position/size
	_camera_base_length=_dragon.spring_arm.spring_length/size
	_camera_base_fov=_dragon.camera.fov
	_camera_rotation=_dragon.camera_pivot.global_basis.orthonormalized().get_rotation_quaternion()
func is_camera_blending() -> bool:
	return _camera_owned and uses_flight_camera()
func finish_camera_blend() -> void:
	if _camera_owned:_restore_camera_rig()
func _restore_camera_rig() -> void:
	var size:float=_dragon.dragon_size_multiplier
	_dragon.camera_pivot.position=_camera_base_position*size
	_dragon.spring_arm.spring_length=_camera_base_length*size
	_dragon.camera.fov=_camera_base_fov
	_dragon._update_camera_pivot_rotation()
	_camera_owned=false;_camera_offset=Vector3.ZERO
func _update_flight_camera(delta:float) -> void:
	if not _camera_owned:
		if _dragon.lava_held and uses_flight_camera():begin_camera_aim()
		else:return
	if not uses_flight_camera():
		_restore_camera_rig();return
	# Keep the original Camera3D and its SpringArm collision sweep throughout.
	# Only move its rig; never switch current cameras or restart a transition.
	var response:=1.0-exp(-5.0*delta/float(settings[&"camera_transition"]))
	var target_offset:=Vector3(float(settings[&"camera_side"]),float(settings[&"camera_up"]),float(settings[&"camera_back"])) if _dragon.lava_held else Vector3.ZERO
	_camera_offset=_camera_offset.lerp(target_offset,response)
	var desired:Basis=Basis(Vector3.UP,_dragon.camera_yaw)*Basis(Vector3.RIGHT,_dragon.camera_pitch)
	_camera_rotation=_camera_rotation.slerp(desired.get_rotation_quaternion(),response)
	var size:float=_dragon.dragon_size_multiplier
	var shift:Vector3=Basis(_camera_rotation).x*_camera_offset.x+Vector3.UP*_camera_offset.y
	_dragon.camera_pivot.position=(_camera_base_position+_dragon.global_basis.inverse()*shift)*size
	_dragon.camera_pivot.global_basis=Basis(_camera_rotation)
	_dragon.spring_arm.spring_length=(_camera_base_length+_camera_offset.z)*size
	_dragon.camera.fov=lerpf(_dragon.camera.fov,float(settings[&"camera_fov"]) if _dragon.lava_held else _camera_base_fov,response)
	if not _dragon.lava_held and _camera_offset.length()<0.001 and _camera_rotation.angle_to(desired.get_rotation_quaternion())<0.001:
		_restore_camera_rig()
func _input(event:InputEvent) -> void:
	if _dragon==null:return
	if is_camera_blending() and not _dragon.lava_held and not _dragon.first_person and not _dragon.tuning_paused and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED and event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		# Normal zoom changes the return destination, rather than being overwritten.
		_camera_base_length=clampf(_camera_base_length+(1.0 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1.0),7,28)
		get_viewport().set_input_as_handled();return
	if enabled and _dragon.flight_mode and _dragon.lava_held and not _dragon.tuning_paused and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED and event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		settings[&"camera_back"]=clampf(float(settings[&"camera_back"])+(0.5 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -0.5),0,18)
		_spins[&"camera_back"].set_value_no_signal(settings[&"camera_back"])
		get_viewport().set_input_as_handled();return
	if not event is InputEventKey or not event.pressed or event.echo:return
	if event.ctrl_pressed and event.physical_keycode==KEY_F5:
		_panel._open_debug_section(&"flight");get_viewport().set_input_as_handled()
	elif enabled and _dragon.flight_mode and event.physical_keycode==KEY_V and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED and _dragon.control_enabled and not _dragon.tuning_paused:
		set_hover(not hovering);get_viewport().set_input_as_handled()
func _physics_process(delta:float) -> void:
	if _dragon==null:return
	_clock+=delta
	var active:bool=enabled and _dragon.flight_mode and _dragon.control_enabled
	if not active:
		hovering=false;breath_weight=0.0;_marker.hide()
		_cruise_turn_ready = false
		_cruise_bank = 0.0
	if hovering and active:
		_visual_owned=true
		var side:float=clampf(_dragon.velocity.dot(_dragon.global_basis.x)/maxf(1,float(settings[&"hover_speed"])), -1,1)
		_dragon.visual_root.position.y=_visual_position.y+sin(_clock*3)*float(settings[&"bob"])
		_dragon.visual_root.rotation.z=lerpf(_dragon.visual_root.rotation.z,_visual_rotation.z-deg_to_rad(settings[&"bank"])*side,1-exp(-delta*5))
		if "Fly" in String(_dragon.current_action):
			if _wing_animation!=_dragon.current_action:
				_wing_animation=_dragon.current_action;_wing_previous_rate=_dragon.animation_player.speed_scale
			_dragon.animation_player.speed_scale=settings[&"wing_rate"]
		else:_release_wing_rate()
	elif active:
		_visual_owned = true
		_dragon.visual_root.position.y = _visual_position.y
		var bank := _cruise_bank if uses_cruise_turn() else 0.0
		_dragon.visual_root.rotation.z = lerpf(_dragon.visual_root.rotation.z,
			_visual_rotation.z + bank, 1.0 - exp(-delta * 7.0))
		_release_wing_rate()
	elif _visual_owned:
		_dragon.visual_root.position.y=_visual_position.y;_dragon.visual_root.rotation.z=_visual_rotation.z
		_release_wing_rate();_visual_owned=false
	if active and _dragon.lava_held and not _dragon.tuning_paused:
		var mouth:Transform3D=_dragon.lava_breath.get_mouth_transform()
		var target:Vector3=_dragon.aim_camera.get_target_point()
		var hit:=_dragon.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(mouth.origin,mouth.origin+mouth.origin.direction_to(target)*500,1,_exclude))
		_marker.visible=not hit.is_empty()
		if not hit.is_empty():
			_marker.global_transform=Transform3D(Basis(Quaternion(Vector3.UP,hit.normal)),hit.position+Vector3(hit.normal)*0.08)
			_target_distance=mouth.origin.distance_to(hit.position)
			var reference=get_parent().get_node("ReferenceFireDebug")
			var reach:float=reference.get_active_settings()[&"ref_range"]
			_range_known=true
			_in_range=_target_distance<=reach
			_marker_material.albedo_color=Color(1,0.75,0.12) if _in_range else Color(1,0.15,0.05)
	else:_marker.hide()
func _release_wing_rate() -> void:
	if _wing_animation!=&"" and _dragon.current_action==_wing_animation:_dragon.animation_player.speed_scale=_wing_previous_rate
	_wing_animation=&""
func _process(delta:float) -> void:
	if _dragon==null:return
	_update_flight_camera(delta)
	if is_instance_valid(_stats) and _panel._panel.visible:
		_stats.text="当前：%s · 水平速度 %.1f 米/秒\n喷火减速 %.0f%% · 落点距离 %.1f 米 %s"%["滞空" if hovering else "巡航",Vector2(_dragon.velocity.x,_dragon.velocity.z).length(),float(settings[&"breath_slow"])*breath_weight,_target_distance,"（超出当前火流射程）" if _range_known and not _in_range else ""]
func _build_ui() -> void:
	_group=VBoxContainer.new();_group.add_theme_constant_override("separation",10)
	_panel._scene_heading.get_parent().add_child(_group)
	var title:=Label.new();title.text="飞行与滞空 · Ctrl+F5";title.add_theme_font_size_override("font_size",22);_group.add_child(title)
	var check:=CheckBox.new();check.text="启用飞行转向、滞空和喷火辅助";check.button_pressed=true;check.toggled.connect(func(value:bool):enabled=value;hovering=false);_group.add_child(check)
	var help:=Label.new();help.text="巡航时 A/D 与鼠标左右都能转向。头颈先转，身体侧倾跟随。\n飞行中 V 切换滞空；松开WASD停住并缓慢下降。\nSpace/E上升，Q下降；长按右键瞄准时保持航向。\n空中喷火时滚轮调镜头距离；高速喷火减速，松开后恢复。";help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;_group.add_child(help)
	for field in FIELDS:
		var row:=HBoxContainer.new();_group.add_child(row)
		var label:=Label.new();label.text=field[1];label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(label)
		var spin:=SpinBox.new();spin.min_value=field[2];spin.max_value=field[3];spin.step=field[4];spin.value=field[5];spin.suffix=field[6];spin.custom_minimum_size.x=150
		spin.value_changed.connect(func(value:float):settings[field[0]]=value);row.add_child(spin);_spins[field[0]]=spin
	_stats=Label.new();_stats.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;_group.add_child(_stats)
