extends Node
## Owns the centered ground-breath wheel. Positive lowers the neck; negative zooms out.
const FIELDS := [
	[&"low_step","滚轮每格调节幅度",0.05,0.5,0.05,"",0.15],
	[&"low_response","颈部姿态跟随速度",0.5,10.0,0.5,"",3.0],
	[&"low_clearance","平喷时嘴部离地高度",0.5,4.0,0.1,"米",1.1],
	[&"low_max_drop","最大下压（随体型缩放）",0.0,5.0,0.1,"米",4.0],
	[&"low_extension","颈部前伸（随体型缩放）",0.0,2.0,0.1,"米",1.1],
	[&"low_stretch","低头颈部伸展倍率",1.0,1.8,0.05,"倍",1.45],
	[&"low_pitch","低头平喷仰角",-20.0,30.0,1.0,"度",0.0],
]
var enabled := true
var amount := 0.0
var ground_height := 0.0
var settings: Dictionary = {}
var modifier: SkeletonModifier3D
var _dragon: CharacterBody3D
var _panel: CanvasLayer
var _status: Label
var _exclude: Array[RID] = []
var _wheel_position := 0.0

func _ready() -> void:
	process_physics_priority = 160
	for field in FIELDS:
		settings[field[0]] = field[6]
	call_deferred("_setup")

func _setup() -> void:
	_dragon = get_parent().get_node("Dragon")
	settings[&"low_max_drop"] = float(_dragon.get_meta(&"default_low_breath_drop", settings[&"low_max_drop"]))
	_panel = get_parent().get_node("RuntimeTuning")
	ground_height = _dragon.global_position.y
	_exclude.append(_dragon.get_rid())
	_exclude.append(get_parent().get_node("Player").get_rid())
	modifier = load("res://game/actors/dragon/dragon_low_breath_pose.gd").new()
	modifier.name = "AdditiveLowBreathPose"
	modifier.controller = self
	modifier.dragon = _dragon
	modifier.lava = _dragon.lava_breath
	# Modifier order is intentional: original aim/mouth first, posture second.
	_dragon.lava_breath._skeleton.add_child(modifier)
	_build_ui()

func handle_wheel(event: InputEvent) -> bool:
	if _dragon==null or _dragon.flight_mode or not _dragon.lava_held or not _dragon.control_enabled or _dragon.tuning_paused or Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:
		return false
	if event is not InputEventMouseButton or not event.pressed:
		return false
	if event.button_index not in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		return false
	var direction := 1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
	var next := clampf(_wheel_position + direction * float(settings[&"low_step"]) * maxf(0.1, event.factor),
		-1.0, 1.0 if enabled else 0.0)
	# Reversing always lands on neutral before entering the other half.
	_wheel_position = 0.0 if _wheel_position * next < 0.0 or is_zero_approx(next) else next
	amount = maxf(0.0, _wheel_position)
	return true

func get_zoom_fraction() -> float:
	return maxf(0.0, -_wheel_position)

func reset_wheel() -> void:
	_wheel_position = 0.0
	amount = 0.0

func _input(event: InputEvent) -> void:
	if handle_wheel(event):
		get_viewport().set_input_as_handled()

func _physics_process(_delta: float) -> void:
	if _dragon==null:
		return
	if not _dragon.lava_held or _dragon.flight_mode or (not enabled and _wheel_position > 0.0):
		reset_wheel()
	if modifier.pose_weight>0.0005 or amount>0.0:
		var mouth: Transform3D = _dragon.lava_breath.get_mouth_transform()
		var from := Vector3(mouth.origin.x,_dragon.global_position.y+120.0,mouth.origin.z)
		var to := from-Vector3.UP*300.0
		var hit := _dragon.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,to,1,_exclude))
		if not hit.is_empty():
			ground_height = hit.position.y
	if _status!=null and _panel._panel.visible:
		_status.text = "下压 %d%%   后拉 %d%%" % [roundi(amount * 100), roundi(get_zoom_fraction() * 100)]

func _build_ui() -> void:
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation",10)
	var column: VBoxContainer = _panel._lava_heading.get_parent()
	column.add_child(group)
	column.move_child(group,_panel._lava_heading.get_index()+2)
	var check := CheckBox.new()
	check.text = "滚轮控制低头平喷"
	check.button_pressed = enabled
	check.toggled.connect(func(value: bool) -> void:
		enabled = value
		if not value and _wheel_position > 0.0:
			reset_wheel())
	group.add_child(check)
	var help := Label.new()
	help.text = "地面按住右键：向前滚低头，向后滚回中位，再继续后拉镜头。\n松开右键回中位。最大后拉距离在「过肩相机」调整。"
	help.add_theme_font_size_override("font_size",15)
	group.add_child(help)
	for field in FIELDS:
		var row := HBoxContainer.new()
		var label := Label.new()
		label.text = field[1]
		label.custom_minimum_size = Vector2(225,34)
		row.add_child(label)
		var spin := SpinBox.new()
		spin.custom_minimum_size = Vector2(190,34)
		spin.min_value = field[2]
		spin.max_value = field[3]
		spin.step = field[4]
		spin.suffix = field[5]
		spin.value = field[6]
		spin.value_changed.connect(func(value: float) -> void: settings[field[0]] = value)
		row.add_child(spin)
		group.add_child(row)
	_status = Label.new()
	group.add_child(_status)
	group.add_child(HSeparator.new())
