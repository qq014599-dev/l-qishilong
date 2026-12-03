extends CanvasLayer

const MergedWorld := preload("res://game/world/merged_world.gd")

var _player: CharacterBody3D
var _dragon: CharacterBody3D
var _mount_component: Node
var _active_controller: CharacterBody3D
var _panel: PanelContainer
var _scroll: ScrollContainer
var _hint: Label
var _status_label: Label
var _mount_interaction_debug_check: CheckBox
var _mount_interaction_debug_label: Label
var _spin_boxes: Dictionary = {}
var _panel_enabled := true
var _controller_was_enabled_before_panel := true
var _lava_heading: Label
var _npc_squad: Node3D
var _npc_heading: Label
var _npc_enabled: CheckBox
var _npc_count_buttons: Dictionary = {}
var _npc_stats: Label
var _debug_section: StringName = &""
var _scene_heading: Label
var _scene_buttons: Dictionary = {}

@onready var _world: MergedWorld = $"../MergedWorld"

const FIELDS := [
	{"key": &"walk_speed", "label": "步行速度", "min": 1.0, "max": 30.0, "step": 0.5, "suffix": " 米/秒"},
	{"key": &"run_speed", "label": "奔跑速度", "min": 2.0, "max": 50.0, "step": 0.5, "suffix": " 米/秒"},
	{"key": &"animation_speed", "label": "步行/奔跑动作速度", "min": 0.25, "max": 2.5, "step": 0.05, "suffix": " 倍"},
	{"key": &"jump_height", "label": "跳跃高度", "min": 0.2, "max": 8.0, "step": 0.1, "suffix": " 米"},
	{"key": &"gesture_interval", "label": "随机动作间隔", "min": 2.0, "max": 30.0, "step": 0.5, "suffix": " 秒"},
	{"key": &"dragon_size", "label": "龙模型大小", "min": 0.25, "max": 5.0, "step": 0.05, "suffix": " 倍"},
	{"key": &"dragon_speed_multiplier", "label": "龙移动速度倍率（随体型）", "min": 0.1, "max": 5.0, "step": 0.05, "suffix": " 倍"},
]

const RIDER_FIELDS := [
	{"key": &"rider_offset_x", "label": "骑乘位置 X（左右）", "min": -5.0, "max": 5.0, "step": 0.05, "suffix": " 米"},
	{"key": &"rider_offset_y", "label": "骑乘位置 Y（高低）", "min": -5.0, "max": 5.0, "step": 0.05, "suffix": " 米"},
	{"key": &"rider_offset_z", "label": "骑乘位置 Z（前后）", "min": -5.0, "max": 5.0, "step": 0.05, "suffix": " 米"},
	{"key": &"rider_rotation_x_degrees", "label": "骑乘旋转 X（前后倾）", "min": -180.0, "max": 180.0, "step": 1.0, "suffix": "°"},
	{"key": &"rider_yaw_degrees", "label": "骑乘旋转 Y（水平）", "min": -180.0, "max": 180.0, "step": 1.0, "suffix": "°"},
	{"key": &"rider_rotation_z_degrees", "label": "骑乘旋转 Z（左右倾）", "min": -180.0, "max": 180.0, "step": 1.0, "suffix": "°"},
]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = get_parent().get_node("Player") as CharacterBody3D
	_dragon = get_parent().get_node("Dragon") as CharacterBody3D
	_mount_component = get_parent().get_node("Dragon/DragonMountComponent")
	_active_controller = _player
	_npc_squad = get_parent().get_node("NPCSquad")
	_build_ui()
	if _player.has_signal("locomotion_state_changed"):
		_player.locomotion_state_changed.connect(_on_locomotion_state_changed)
	if _player.has_signal("gesture_started"):
		_player.gesture_started.connect(_on_gesture_started)
	call_deferred("_refresh_values")


func _unhandled_input(event: InputEvent) -> void:
	if not _panel_enabled:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_P:
		_toggle_panel()
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	# Handle the debug shortcut before a focused SpinBox consumes function keys.
	if _panel_enabled and event is InputEventKey and event.pressed and not event.echo \
		and event.ctrl_pressed:
		if event.physical_keycode == KEY_F1 or event.keycode == KEY_F1:
			_open_debug_section(&"lava")
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_F2 or event.keycode == KEY_F2:
			_open_debug_section(&"npc")
			get_viewport().set_input_as_handled()
		elif event.physical_keycode in [KEY_0, KEY_KP_0, KEY_F10] or event.keycode in [KEY_0, KEY_KP_0, KEY_F10]:
			_open_debug_section(&"scene")
			get_viewport().set_input_as_handled()

func _open_debug_section(section: StringName) -> void:
	if _panel.visible and _debug_section == section:
		_toggle_panel()
		return
	if not _panel.visible:
		_toggle_panel()
	_debug_section = section
	var navigation := get_parent().get_node_or_null("DebugNavigation")
	if navigation != null and navigation._ready_ui:
		navigation.select_page(section)
		return
	if section == &"lava":
		_focus_lava_fields()
	else:
		await get_tree().process_frame
		await get_tree().process_frame
		if _panel.visible:
			_scroll.scroll_vertical = int(_scene_heading.position.y if section == &"scene" else _npc_heading.position.y)


func _focus_lava_fields() -> void:
	# Containers need two layout passes after becoming visible before scrolling.
	await get_tree().process_frame
	await get_tree().process_frame
	if _panel.visible:
		_scroll.scroll_vertical = int(_lava_heading.position.y)


func _build_ui() -> void:
	_hint = Label.new()
	_hint.position = Vector2(20, 112)
	_hint.text = "P：参数    Ctrl+0：场景    Ctrl+F1：喷火    Ctrl+F2：士兵"
	_hint.add_theme_font_size_override("font_size", 20)
	_hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_hint.add_theme_constant_override("shadow_offset_x", 2)
	_hint.add_theme_constant_override("shadow_offset_y", 2)
	add_child(_hint)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_panel.offset_left = -520.0
	_panel.offset_top = -330.0
	_panel.offset_right = -20.0
	_panel.offset_bottom = 330.0
	_panel.visible = false
	add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	_panel.add_child(margin)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	margin.add_child(_scroll)

	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(440, 0)
	column.add_theme_constant_override("separation", 12)
	_scroll.add_child(column)

	var title := Label.new()
	title.text = "角色动作与移动调节"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	column.add_child(title)

	var help := Label.new()
	help.text = "P / Ctrl+F1：关闭面板    修改后立即生效"
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.add_theme_color_override("font_color", Color(0.75, 0.82, 0.9))
	column.add_child(help)

	column.add_child(HSeparator.new())
	for field in FIELDS + RIDER_FIELDS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var label := Label.new()
		label.text = field["label"]
		label.custom_minimum_size = Vector2(190, 38)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 20)
		row.add_child(label)
		var spin := SpinBox.new()
		spin.custom_minimum_size = Vector2(190, 38)
		spin.min_value = field["min"]
		spin.max_value = field["max"]
		spin.step = field["step"]
		spin.suffix = field["suffix"]
		spin.allow_greater = false
		spin.allow_lesser = false
		spin.value_changed.connect(_on_value_changed.bind(field["key"]))
		row.add_child(spin)
		_spin_boxes[field["key"]] = spin
		column.add_child(row)

	_mount_interaction_debug_check = CheckBox.new()
	_mount_interaction_debug_check.text = "显示骑乘交互范围"
	_mount_interaction_debug_check.add_theme_font_size_override("font_size", 20)
	_mount_interaction_debug_check.toggled.connect(_on_mount_interaction_debug_toggled)
	column.add_child(_mount_interaction_debug_check)
	_mount_interaction_debug_label = Label.new()
	_mount_interaction_debug_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mount_interaction_debug_label.add_theme_font_size_override("font_size", 16)
	_mount_interaction_debug_label.visible = false
	column.add_child(_mount_interaction_debug_label)
	_build_scene_ui(column)
	_build_npc_ui(column)
	_build_lava_ui(column)

	column.add_child(HSeparator.new())
	_status_label = Label.new()
	_status_label.text = "当前待机：重心调整"
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 18)
	column.add_child(_status_label)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	var reset_button := Button.new()
	reset_button.text = "恢复推荐值"
	reset_button.custom_minimum_size = Vector2(170, 42)
	reset_button.pressed.connect(_on_reset_pressed)
	buttons.add_child(reset_button)
	var close_button := Button.new()
	close_button.text = "关闭"
	close_button.custom_minimum_size = Vector2(150, 42)
	close_button.pressed.connect(_toggle_panel)
	buttons.add_child(close_button)
	column.add_child(buttons)


func _toggle_panel() -> void:
	if not _panel_enabled:
		return
	_panel.visible = not _panel.visible
	if not _panel.visible:
		_debug_section = &""
		_dragon.aim_camera.set_preview(false)
	if _active_controller != null:
		if _panel.visible:
			_controller_was_enabled_before_panel = _is_controller_enabled(_active_controller)
			# Debug stays live: opening controls does not suspend gameplay.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _panel.visible else Input.MOUSE_MODE_CAPTURED
	if _panel.visible:
		_refresh_values()
		_scroll.scroll_vertical = 0


func _process(_delta: float) -> void:
	if _panel != null and _panel.visible and _npc_stats != null:
		_npc_stats.text = "当前士兵：%d    击飞中：%d\n编队耗时：%.2f ms    累计击飞：%d" % [_npc_squad.get_active_count(), _npc_squad.get_knocked_count(), _npc_squad.last_tick_ms, _npc_squad.total_knockbacks]
	if _panel != null and _panel.visible and _mount_interaction_debug_check != null \
		and _mount_interaction_debug_check.button_pressed:
		_refresh_mount_interaction_debug_text()


func set_panel_enabled(enabled: bool) -> void:
	_panel_enabled = enabled
	_hint.visible = enabled
	if not enabled:
		_dragon.aim_camera.set_preview(false)
		var navigation := get_parent().get_node_or_null("DebugNavigation")
		if navigation != null:navigation.release_edit_lock()
		_panel.visible = false
	set_process_unhandled_input(enabled)


func set_active_controller(controller: CharacterBody3D) -> void:
	_dragon.aim_camera.set_preview(false)
	var navigation := get_parent().get_node_or_null("DebugNavigation")
	if navigation != null:navigation.release_edit_lock(false)
	_panel.visible = false
	_active_controller = controller
	_panel_enabled = true
	_hint.visible = true
	set_process_unhandled_input(true)
	_update_rider_field_editability()
	if _npc_enabled != null:
		_npc_enabled.set_pressed_no_signal(_npc_squad.enabled)


func _set_controller_paused(paused: bool) -> void:
	if _active_controller == _dragon:
		_dragon.set_tuning_paused(paused)
	else:
		_active_controller.set_control_enabled(false if paused else _controller_was_enabled_before_panel)


func _refresh_values() -> void:
	for index in _scene_buttons:
		(_scene_buttons[index] as Button).set_pressed_no_signal(index == _world.current_location)
	_npc_enabled.set_pressed_no_signal(_npc_squad.enabled)
	for count in _npc_count_buttons:
		(_npc_count_buttons[count] as Button).set_pressed_no_signal(count == _npc_squad.selected_count)
	var values: Dictionary = _player.get_tuning_values()
	values["dragon_size"] = _dragon.get_dragon_size_multiplier()
	values["dragon_speed_multiplier"] = _dragon.get_dragon_speed_multiplier()
	values.merge(_mount_component.get_runtime_tuning_values(), true)
	values.merge(_dragon.lava_breath.settings, true)
	for key in _spin_boxes:
		(_spin_boxes[key] as SpinBox).set_value_no_signal(values[key])
	_mount_interaction_debug_check.set_pressed_no_signal(bool(_mount_component.mount_interaction_debug))
	_mount_interaction_debug_label.visible = _mount_interaction_debug_check.button_pressed
	_refresh_mount_interaction_debug_text()
	_update_rider_field_editability()


func _on_value_changed(value: float, key: StringName) -> void:
	if String(key).begins_with("lava_"):
		_dragon.lava_breath.apply_setting(key, value)
		if String(key).begins_with("lava_cam_") and _active_controller == _dragon and _panel.visible:
			_dragon.aim_camera.set_preview(true)
	elif key == &"dragon_size":
		_dragon.set_dragon_size_multiplier(value)
	elif key == &"dragon_speed_multiplier":
		_dragon.set_dragon_speed_multiplier(value)
	elif key in [
		&"rider_offset_x",
		&"rider_offset_y",
		&"rider_offset_z",
		&"rider_rotation_x_degrees",
		&"rider_yaw_degrees",
		&"rider_rotation_z_degrees",
	]:
		# Rider pose tuning is intentionally unavailable while the knight is the
		# active on-foot controller. It becomes live only after MOUNTED switches
		# the active controller to Dragon.
		if _active_controller == _dragon:
			_mount_component.apply_runtime_tuning_value(key, value)
	else:
		_player.apply_tuning_value(key, value)


func _on_reset_pressed() -> void:
	_player.reset_tuning_defaults()
	_dragon.reset_dragon_size()
	_dragon.set_dragon_speed_multiplier(1.0)
	_mount_component.reset_runtime_tuning()
	_dragon.lava_breath.reset_settings()
	_refresh_values()


func _build_scene_ui(column: VBoxContainer) -> void:
	column.add_child(HSeparator.new())
	_scene_heading = Label.new()
	_scene_heading.text = "场景 Debug · Ctrl+0 / Ctrl+F10"
	_scene_heading.add_theme_font_size_override("font_size", 22)
	column.add_child(_scene_heading)
	var description := Label.new()
	description.text = "合并地图：中央山地，外围草原与三倍城堡。下方按钮快速移动，不重载世界。"
	description.add_theme_font_size_override("font_size", 16)
	column.add_child(description)
	var row := HBoxContainer.new()
	var group := ButtonGroup.new()
	for index in [MergedWorld.Location.MOUNTAIN, MergedWorld.Location.CASTLE]:
		var button := Button.new()
		button.text = "前往中央山地" if index == MergedWorld.Location.MOUNTAIN else "前往草原城堡"
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size = Vector2(200,42)
		button.pressed.connect(func() -> void: _world.travel_to(index))
		row.add_child(button)
		_scene_buttons[index] = button
	column.add_child(row)

func _build_npc_ui(column: VBoxContainer) -> void:
	column.add_child(HSeparator.new())
	_npc_heading = Label.new()
	_npc_heading.text = "NPC 士兵方阵 · Ctrl+F2"
	_npc_heading.add_theme_font_size_override("font_size", 24)
	column.add_child(_npc_heading)
	var description := Label.new()
	description.text = "骑士士兵沿地面围绕巨龙移动。\n驾驶巨龙冲撞，可将士兵撞飞、翻滚。"
	description.add_theme_font_size_override("font_size", 16)
	column.add_child(description)
	_npc_enabled = CheckBox.new()
	_npc_enabled.text = "显示士兵（关闭会移除碰撞）"
	_npc_enabled.toggled.connect(func(value: bool) -> void:
		_npc_squad.configure(value, _npc_squad.selected_count))
	column.add_child(_npc_enabled)
	var row := HBoxContainer.new()
	var group := ButtonGroup.new()
	for count in [10, 100, 500]:
		var button := Button.new()
		button.text = "%d 名士兵" % count
		button.custom_minimum_size = Vector2(135, 42)
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = count == _npc_squad.selected_count
		button.pressed.connect(func() -> void:
			_npc_squad.configure(true, count)
			_npc_enabled.set_pressed_no_signal(true))
		_npc_count_buttons[count] = button
		row.add_child(button)
	column.add_child(row)
	_npc_stats = Label.new()
	_npc_stats.add_theme_font_size_override("font_size", 16)
	column.add_child(_npc_stats)


func _build_lava_ui(column: VBoxContainer) -> void:
	column.add_child(HSeparator.new())
	_lava_heading = Label.new()
	_lava_heading.text = "喷火 Debug · Ctrl+F1"
	_lava_heading.add_theme_font_size_override("font_size", 24)
	column.add_child(_lava_heading)
	var description := Label.new()
	description.text = "按住右键：过肩瞄准，可边走边喷。松开停止。\n相机与喷口XYZ按原始体型米，随龙体型缩放。"
	description.add_theme_font_size_override("font_size", 16)
	column.add_child(description)
	for field in _dragon.lava_breath.FIELDS:
		var key: String = field[0]
		if key not in ["lava_delay", "lava_duration", "lava_pitch"] and not (
			key.begins_with("lava_cam_") or key.begins_with("lava_aim_") or key.begins_with("lava_mouth_")):
			continue
		var row := HBoxContainer.new()
		var label := Label.new()
		label.text = field[1]
		label.custom_minimum_size = Vector2(225, 34)
		row.add_child(label)
		var spin := SpinBox.new()
		spin.min_value = field[2]
		spin.max_value = field[3]
		spin.step = field[4]
		spin.suffix = field[5]
		spin.custom_minimum_size = Vector2(190, 34)
		spin.value_changed.connect(_on_value_changed.bind(field[0]))
		row.add_child(spin)
		_spin_boxes[field[0]] = spin
		column.add_child(row)
	var buttons := HBoxContainer.new()
	var clear_button := Button.new()
	clear_button.text = "清除当前火流"
	clear_button.pressed.connect(func() -> void: get_parent().get_node("ReferenceFireDebug").clear_effect())
	buttons.add_child(clear_button)
	var reset_button := Button.new()
	reset_button.text = "重置瞄准与喷吐参数"
	reset_button.pressed.connect(func() -> void:
		_dragon.lava_breath.reset_settings()
		_refresh_values())
	buttons.add_child(reset_button)
	column.add_child(buttons)


func _on_mount_interaction_debug_toggled(enabled: bool) -> void:
	_mount_component.set_mount_interaction_debug(enabled)
	_mount_interaction_debug_label.visible = enabled
	_refresh_mount_interaction_debug_text()


func _refresh_mount_interaction_debug_text() -> void:
	if _mount_interaction_debug_label != null:
		_mount_interaction_debug_label.text = _mount_component.get_mount_interaction_debug_text()


func _is_controller_enabled(controller: CharacterBody3D) -> bool:
	if controller == _player:
		return controller.get("_control_enabled") == true
	return controller.get("control_enabled") == true


func _update_rider_field_editability() -> void:
	var rider_fields_enabled := _active_controller == _dragon
	for field in RIDER_FIELDS:
		var spin := _spin_boxes.get(field["key"]) as SpinBox
		if spin != null:
			spin.editable = rider_fields_enabled


func _on_gesture_started(display_name: String) -> void:
	_status_label.text = "当前随机动作：" + _gesture_display_name(display_name)


func _on_locomotion_state_changed(state: StringName) -> void:
	_status_label.text = "当前移动动作：%s\n来源：%s" % [_locomotion_display_name(state), _locomotion_source_display_name(state)]


func _locomotion_display_name(state: StringName) -> String:
	const NAMES := {
		&"Idle": "待机", &"Walk": "步行", &"Run": "奔跑",
		&"Jump1": "原地跳跃", &"Jump2": "跳跃",
		&"RunningJump": "奔跑跳跃", &"RunningJumpWall": "越障跳跃",
		&"HighFall": "高处落下", &"Mount": "骑乘",
	}
	return NAMES.get(state, "其他动作")


func _locomotion_source_display_name(state: StringName) -> String:
	var source: String = _player.get_locomotion_source(state)
	return "外部动作文件" if source.begins_with("res://") else source


func _gesture_display_name(display_name: String) -> String:
	const NAMES := {
		"Acknowledging": "回应", "Angry Gesture": "生气",
		"Annoyed Head Shake": "不耐烦地摇头", "Being Cocky": "得意",
		"Dismissing Gesture": "摆手拒绝", "Happy Hand Gesture": "开心地挥手",
		"Hard Head Nod": "用力点头", "Head Nod Yes": "点头同意",
		"Lengthy Head Nod": "缓慢点头", "Look Away Gesture": "移开视线",
		"Relieved Sigh": "松一口气", "Sarcastic Head Nod": "讽刺地点头",
		"Shaking Head No": "摇头否定", "Thoughtful Head Shake": "若有所思地摇头",
		"Weight Shift": "重心调整",
	}
	return NAMES.get(display_name, "其他动作")
