extends CanvasLayer

const SHAPE = preload("res://game/actors/dragon/dragon_shape.gd")
const PREVIEW = preload("res://game/ui/dragon_workshop_preview.gd")
const SAVE_PATH := "user://embercrown_shape.cfg"
const INK := Color("#f1eee8")
const MUTED := Color("#aab7c0")
const ACCENT := Color("#ffc18b")

var dragon: CharacterBody3D
var profile_path := SAVE_PATH
var applied: Dictionary
var _draft: Dictionary
var applied_features := {}
var _draft_features := {}
var _modifier: SkeletonModifier3D
var _screen: Control
var _preview: SubViewportContainer
var _entry: Button
var _header: HBoxContainer
var _sidebar: PanelContainer
var _photo_pose_menu: OptionButton
var _photo_mode := false
var _walk_hint: Label
var _sliders: Dictionary = {}
var _readouts: Dictionary = {}
var _message: Label
var _head_view: Button
var _previous_mouse: Input.MouseMode
var _previous_world_mode: Node.ProcessMode
var _previous_render_mode := false
var _observing := false
var _locked_this_visit := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 120
	var lava: Node3D = dragon.lava_breath
	if lava == null or lava._skeleton == null:
		return
	_modifier = SHAPE.new()
	_modifier.name = "DragonProportions"
	lava._skeleton.add_child(_modifier)
	lava._skeleton.move_child(_modifier, lava._aim_modifier.get_index())
	_modifier.track_head_for(dragon)
	lava.shape_modifier = _modifier
	profile_path = dragon.get_meta(&"workshop_profile", profile_path)
	applied = _load_profile()
	applied_features = _load_features()
	_modifier.set_proportions(applied)
	_modifier.set_features(applied_features)
	_entry = _button("龙穴工坊   F7")
	_entry.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_entry.offset_left = -150
	_entry.offset_top = -51
	_entry.offset_right = -16
	_entry.offset_bottom = -14
	_entry.pressed.connect(open)
	add_child(_entry)


func _input(event: InputEvent) -> void:
	if _modifier == null:
		return
	var inside := is_instance_valid(_screen)
	if event is InputEventKey and event.pressed and not event.echo:
		if inside and _photo_mode and event.physical_keycode in [KEY_ESCAPE, KEY_TAB, KEY_F7]:
			_set_photo_mode(false)
			get_viewport().set_input_as_handled()
			return
		if inside and not _observing and _head_view.button_pressed:
			if event.physical_keycode in [KEY_ESCAPE, KEY_TAB]:
				_head_view.button_pressed = false
				get_viewport().set_input_as_handled()
				return
			if event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]:
				_apply()
				get_viewport().set_input_as_handled()
				return
		if event.physical_keycode == KEY_F7:
			if _observing:
				_resume_editing()
			elif inside:
				_cancel_editing()
			else:
				open()
			get_viewport().set_input_as_handled()
			return
		if inside and event.is_action_pressed("ui_cancel"):
			if _observing:
				_close()
			else:
				_cancel_editing()
			get_viewport().set_input_as_handled()
			return
	if not inside:
		return
	if event is InputEventKey and (event.ctrl_pressed or event.physical_keycode in [KEY_P, KEY_TAB]):
		get_viewport().set_input_as_handled()
	elif _observing:
		_preview.send_walking_input(event)
		get_viewport().set_input_as_handled()


func open() -> void:
	if is_instance_valid(_screen) or _modifier == null:
		return
	_draft = applied.duplicate()
	_draft_features = applied_features.duplicate()
	_previous_mouse = Input.mouse_mode
	_previous_world_mode = get_parent().process_mode
	_previous_render_mode = get_viewport().disable_3d
	# Keep the cave physics running while the overworld is suspended.
	get_parent().process_mode = Node.PROCESS_MODE_DISABLED
	get_viewport().disable_3d = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_entry.hide()
	_build_editor()
	_sync_fields()


func _apply() -> void:
	var config := ConfigFile.new()
	for key in _draft:
		config.set_value("proportions", key, _draft[key])
	for key in _draft_features:
		var section := "head_dimensions" if SHAPE.FACE.has(key) else "sculpt"
		config.set_value(section, key, _draft_features[key])
	var pending_path := profile_path + ".tmp"
	if config.save(pending_path) != OK or DirAccess.rename_absolute(pending_path, profile_path) != OK:
		_head_view.button_pressed = false
		_message.text = "无法写入配置。请重试，或取消编辑。"
		_message.show()
		return
	applied = _draft.duplicate()
	applied_features = _draft_features.duplicate()
	_modifier.set_proportions(applied)
	_modifier.set_features(applied_features)
	_locked_this_visit = true
	_show_observation()


func _show_observation() -> void:
	_observing = true
	_header.hide()
	_sidebar.hide()
	_walk_hint.show()
	_preview.set_observing(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _resume_editing() -> void:
	_observing = false
	_draft = applied.duplicate()
	_draft_features = applied_features.duplicate()
	_head_view.set_pressed_no_signal(false)
	_photo_pose_menu.select(0)
	_message.hide()
	_preview.set_observing(false)
	_sync_fields()
	_header.show()
	_sidebar.show()
	_walk_hint.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _cancel_editing() -> void:
	if _locked_this_visit:
		_preview.set_proportions(applied)
		_preview.set_features(applied_features)
		_show_observation()
	else:
		_close()


func _load_profile() -> Dictionary:
	var config := ConfigFile.new()
	var saved := {}
	if config.load(profile_path) == OK and config.has_section("proportions"):
		for key in SHAPE.FIELDS:
			saved[key] = config.get_value("proportions", key, 1.0)
	return SHAPE.sanitize(saved)

func _load_features() -> Dictionary:
	var config := ConfigFile.new()
	var saved := {}
	if config.load(profile_path) == OK:
		for key in SHAPE.HORNS:
			saved[key] = config.get_value("sculpt", key, PackedVector3Array())
		for key in SHAPE.FACE:
			saved[key] = config.get_value("head_dimensions", key, Vector3.ZERO)
	return SHAPE.sanitize_features(saved)


func _close() -> void:
	remove_child(_screen)
	_screen.queue_free()
	_screen = null
	_observing = false
	_locked_this_visit = false
	_photo_mode = false
	_sliders.clear()
	_readouts.clear()
	_restore_overworld()
	_entry.show()


func _restore_overworld() -> void:
	get_parent().process_mode = _previous_world_mode
	get_viewport().disable_3d = _previous_render_mode
	Input.mouse_mode = _previous_mouse


func _exit_tree() -> void:
	if is_instance_valid(_screen):
		_restore_overworld()


func _build_editor() -> void:
	_screen = Control.new()
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_screen)
	_preview = PREVIEW.new()
	if dragon.has_meta(&"workshop_model"):
		_preview.model_scene = dragon.get_meta(&"workshop_model")
	_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preview.proportion_dragged.connect(func(key: StringName, value: float): _sliders[key].value = value)
	_preview.feature_dragged.connect(_set_feature)
	_screen.add_child(_preview)
	_header = HBoxContainer.new()
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_header.offset_left = 24
	_header.offset_right = -24
	_header.offset_top = 20
	_header.add_theme_constant_override("separation", 10)
	_screen.add_child(_header)
	var heading := _label("龙穴工坊", 30, INK)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.add_child(heading)
	var cancel := _button("取消  Esc")
	cancel.pressed.connect(_cancel_editing)
	_header.add_child(cancel)
	var apply := _button("锁定并观察", true)
	apply.pressed.connect(_apply)
	_header.add_child(apply)
	_build_sidebar()

	_walk_hint = _label("WASD 移动   ·   鼠标观察   ·   F7 重新编辑   ·   Esc 离开龙穴", 15, INK)
	_walk_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_walk_hint.offset_left = -270
	_walk_hint.offset_right = 270
	_walk_hint.offset_top = -51
	_walk_hint.offset_bottom = -16
	_walk_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_walk_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_walk_hint.add_theme_stylebox_override("normal", _surface(Color(0.055, 0.072, 0.085, 0.87), Color("#374955"), 6))
	_walk_hint.hide()
	_screen.add_child(_walk_hint)


func _build_sidebar() -> void:
	_sidebar = PanelContainer.new()
	_sidebar.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_sidebar.offset_left = 24
	_sidebar.offset_top = 81
	_sidebar.offset_right = 257
	_sidebar.offset_bottom = -23
	_sidebar.add_theme_stylebox_override("panel", _surface(Color(0.069, 0.091, 0.106, 0.92), Color("#42515b"), 9))
	_screen.add_child(_sidebar)
	var margin := _margin(15, 14)
	_sidebar.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)
	column.add_child(_label(dragon.get_meta(&"workshop_name", "烬冠龙"), 21, INK))
	_build_photo_pose_menu(column)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var fields := VBoxContainer.new()
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fields.add_theme_constant_override("separation", 15)
	scroll.add_child(fields)
	for key in SHAPE.FIELDS:
		_add_field(fields, key, SHAPE.FIELDS[key])
	_build_view_controls(column)
	var reset := _button("恢复原始体型")
	reset.pressed.connect(func():
		_draft = SHAPE.sanitize({})
		_draft_features.clear()
		_sync_fields())
	column.add_child(reset)
	_message = _label("", 14, ACCENT)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.hide()
	column.add_child(_message)


func _build_photo_pose_menu(column: VBoxContainer) -> void:
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", 5)
	column.add_child(group)
	group.add_child(_label("拍照姿势", 14, MUTED))
	_photo_pose_menu = OptionButton.new()
	_photo_pose_menu.name = "CavePhotoPoses"
	_photo_pose_menu.custom_minimum_size.y = 36
	_photo_pose_menu.add_theme_font_size_override("font_size", 15)
	_photo_pose_menu.add_theme_color_override("font_color", INK)
	var style := _surface(Color("#24323e"), Color("#475a66"), 7)
	style.content_margin_left = 12
	style.content_margin_right = 10
	_photo_pose_menu.add_theme_stylebox_override("normal", style)
	for pose in PREVIEW.PHOTO_POSES:
		_photo_pose_menu.add_item(pose[0])
	_photo_pose_menu.item_selected.connect(_preview.set_photo_pose)
	group.add_child(_photo_pose_menu)


func _set_photo_mode(enabled: bool) -> void:
	_photo_mode = enabled
	_header.visible = not enabled
	_sidebar.visible = not enabled
	_preview.set_photo_mode(enabled)


func _add_field(fields: VBoxContainer, key: StringName, field: Array) -> void:
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", 4)
	fields.add_child(group)
	var row := HBoxContainer.new()
	group.add_child(row)
	var title := _label(field[0], 16, INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var readout := _label("", 15, ACCENT)
	row.add_child(readout)
	_readouts[key] = readout
	var slider := HSlider.new()
	slider.min_value = field[1]
	slider.max_value = field[2]
	slider.step = 0.01
	slider.custom_minimum_size.y = 25
	slider.add_theme_stylebox_override("slider", _surface(Color("#37444f"), Color("#37444f"), 4))
	slider.add_theme_stylebox_override("grabber_area", _surface(Color("#ac7956"), Color("#ac7956"), 4))
	slider.add_theme_stylebox_override("grabber_area_highlight", _surface(ACCENT, ACCENT, 4))
	var image := Image.create(12, 16, false, Image.FORMAT_RGBA8)
	image.fill(ACCENT)
	var thumb := ImageTexture.create_from_image(image)
	slider.add_theme_icon_override("grabber", thumb)
	slider.add_theme_icon_override("grabber_highlight", thumb)
	slider.value_changed.connect(_set_field.bind(key))
	group.add_child(slider)
	_sliders[key] = slider


func _build_view_controls(column: VBoxContainer) -> void:
	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 8)
	column.add_child(toolbar)
	_head_view = _button("头部近景")
	_head_view.toggle_mode = true
	_head_view.toggled.connect(func(enabled: bool):
		_preview.focus_head(enabled)
		_header.visible = not enabled
		_sidebar.visible = not enabled)
	toolbar.add_child(_head_view)
	var photo := _button("无界面取景")
	photo.name = "PhotoMode"
	photo.pressed.connect(_set_photo_mode.bind(true))
	toolbar.add_child(photo)
	var hint := _label("取景：拖动旋转 · 滚轮缩放\nEsc 返回 · 头部近景可拖动调整", 13, MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(hint)


func _set_feature(key: StringName, value: Variant) -> void:
	_draft_features[key] = value
	_draft_features = SHAPE.sanitize_features(_draft_features)
	_preview.set_features(_draft_features)


func _set_field(value: float, key: StringName) -> void:
	_draft[key] = value
	_readouts[key].text = "%d%%" % roundi(value * 100.0)
	_preview.set_proportions(_draft)


func _sync_fields() -> void:
	for key in _draft:
		var value: float = _draft[key]
		_sliders[key].set_value_no_signal(value)
		_readouts[key].text = "%d%%" % roundi(value * 100.0)
	_preview.set_proportions(_draft)
	_preview.set_features(_draft_features)


func _button(title: String, primary: bool = false) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 36
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", Color("#211711") if primary else INK)
	button.add_theme_color_override("font_hover_color", Color("#211711") if primary else ACCENT)
	for state in ["normal", "hover", "pressed"]:
		var fill := Color("#24323e") if state == "normal" else Color("#354856")
		var edge := Color("#475a66")
		if primary:
			fill = Color("#e8a974") if state == "normal" else ACCENT
			edge = fill
		var style := _surface(fill, edge, 7)
		style.content_margin_left = 13
		style.content_margin_right = 13
		button.add_theme_stylebox_override(state, style)
	return button


func _label(title: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _margin(horizontal: int, vertical: int) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", horizontal)
	margin.add_theme_constant_override("margin_right", horizontal)
	margin.add_theme_constant_override("margin_top", vertical)
	margin.add_theme_constant_override("margin_bottom", vertical)
	return margin


func _surface(fill: Color, border: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	return style
