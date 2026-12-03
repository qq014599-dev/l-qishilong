extends Node
const SESSION_KEY := &"reference_forest_state"
const COLOR_LABELS := {
	&"fog_color":"林地雾气颜色",
	&"sun_color":"林地太阳光颜色",
	&"rays_color":"林地逆光光晕颜色",
	&"beam_color":"林间空间光束颜色",
	&"glow_color":"林地高亮辉光颜色",
}
const FIELDS := [
	[&"tree_count","树木数量",20.0,600.0,20.0,"棵",200.0],
	[&"forest_inner","中央空地半径",30.0,140.0,1.0,"米",55.0],
	[&"forest_outer","树林外圈半径",60.0,260.0,1.0,"米",145.0],
	[&"tree_scale","树木整体大小",0.4,3.0,0.1,"倍",1.2],
	[&"scale_variation","树木大小随机幅度",0.0,0.5,0.05,"",0.25],
	[&"tree_spacing","树木最小间距",3.0,14.0,0.5,"米",7.0],
	[&"tree_seed","树林布局随机种子",1.0,9999.0,1.0,"",4187.0],
	[&"wind_amount","树冠风摆幅度",0.0,0.8,0.02,"米",0.18],
	[&"wind_speed","树冠风摆速度",0.0,4.0,0.1,"",1.2],
	[&"fog_density","林地远景雾浓度",0.0,1.0,0.01,"",0.55],
	[&"fog_begin","林地雾开始距离",0.0,150.0,1.0,"米",10.0],
	[&"fog_end","林地雾覆盖距离",40.0,1500.0,5.0,"米",220.0],
	[&"fog_curve","林地雾距离渐变曲线",0.2,3.0,0.05,"",1.25],
	[&"fog_brightness","林地雾受光亮度",0.0,2.0,0.05,"倍",1.0],
	[&"fog_sky_affect","天空受林雾影响",0.0,1.0,0.05,"",0.65],
	[&"sun_scatter","林雾阳光散射",0.0,1.0,0.01,"",0.35],
	[&"sun_energy","林地太阳强度",0.1,4.0,0.05,"倍",0.8],
	[&"sun_elevation","林地太阳高度角",5.0,80.0,1.0,"度",15.0],
	[&"sun_azimuth","林地太阳方位",-180.0,180.0,1.0,"度",180.0],
	[&"mist_opacity","林地贴地雾透明度",0.0,0.3,0.01,"",0.1],
	[&"mist_density","林雾浓度倍率",0.0,5.0,0.1,"倍",1.0],
	[&"mist_altitude","林雾整体抬升高度",-5.0,50.0,0.5,"米",0.0],
	[&"mist_height","林雾垂直厚度",0.8,30.0,0.2,"米",3.0],
	[&"mist_height_falloff","林雾向上稀薄程度",0.0,8.0,0.1,"",0.0],
	[&"mist_range","林雾覆盖范围",20.0,240.0,1.0,"米",66.0],
	[&"mist_noise_scale","林雾雾团纹理尺度",0.1,4.0,0.1,"倍",1.0],
	[&"mist_softness","林雾边缘柔和度",0.1,1.0,0.02,"",0.84],
	[&"mist_speed","林地贴地雾漂移",0.0,2.0,0.05,"",0.35],
	[&"mist_wind_angle","林雾水平漂移方向",-180.0,180.0,1.0,"度",-22.0],
	[&"rays_strength","林地逆光光晕",0.0,1.0,0.02,"",0.32],
	[&"glow_intensity","林地高亮柔光",0.0,1.0,0.02,"",0.18],
	[&"beam_count","林间光束数量",0.0,48.0,1.0,"束",18.0],
	[&"beam_strength","林间光束透明度",0.0,0.3,0.01,"",0.06],
	[&"beam_width","林间光束宽度",0.5,8.0,0.5,"米",2.0],
	[&"beam_length","林间光束长度上限",5.0,90.0,1.0,"米",45.0],
]
var trees_enabled := false
var atmosphere_enabled := false
var settings: Dictionary = {}
var features := {&"fog":true,&"sunlight":true,&"glow":true,&"mist":true,&"rays":true}
var forest: Node3D
var shafts: MultiMeshInstance3D
var _panel: CanvasLayer
var _atmosphere: Node
var _world: Node
var _heading: Label
var _stats: Label
var _spins: Dictionary = {}
var _checks: Dictionary = {}
var _colors: Dictionary = {}
var _ready_for_changes := false

static func default_settings() -> Dictionary:
	var values := {&"tree_shadows":true,&"tree_collision":false,&"shafts":true,
		&"fog_color":Color(0.82,0.60,0.49),&"sun_color":Color(1.0,0.88,0.68),
		&"rays_color":Color(1.0,0.88,0.68),&"beam_color":Color(1.0,0.88,0.68),&"glow_color":Color.WHITE}
	for field in FIELDS:
		values[field[0]] = field[6]
	return values

func _ready() -> void:
	call_deferred("_setup")

func _setup() -> void:
	_world = get_parent()
	_panel = _world.get_node("RuntimeTuning")
	_atmosphere = _world.get_node("BattlefieldAtmosphereDebug")
	settings = default_settings()
	if get_tree().has_meta(SESSION_KEY):
		var state: Dictionary = get_tree().get_meta(SESSION_KEY)
		trees_enabled = state.get("trees",false)
		atmosphere_enabled = state.get("atmosphere",false)
		settings.merge(state.get("settings",{}),true)
		features.merge(state.get("features",{}),true)
	forest = load("res://game/world/forest/reference_forest.gd").new()
	forest.name = "ReferenceBeechTrees"
	add_child(forest)
	forest.setup(_world)
	shafts = load("res://game/world/forest/forest_light_shafts.gd").new()
	shafts.name = "ForestShafts"
	add_child(shafts)
	_build_ui()
	_ready_for_changes = true
	_apply()

func set_trees_enabled(value: bool) -> void:
	trees_enabled = value
	_apply()

func set_atmosphere_enabled(value: bool) -> void:
	atmosphere_enabled = value
	_apply()

func apply_setting(key: StringName,value: float) -> void:
	for field in FIELDS:
		if field[0]==key:
			settings[key] = clampf(value,field[2],field[3])
			settings[&"forest_outer"] = maxf(settings[&"forest_outer"],settings[&"forest_inner"]+20.0)
			settings[&"fog_end"] = maxf(settings[&"fog_end"],settings[&"fog_begin"]+5.0)
			_apply()
			return

func _apply() -> void:
	if not _ready_for_changes:
		return
	forest.configure(trees_enabled,settings)
	if atmosphere_enabled:
		var values: Dictionary = _atmosphere.default_settings()
		for key in values:
			if settings.has(key):
				values[key] = settings[key]
		_atmosphere.set_external_profile({"settings":values,"features":features})
	else:
		_atmosphere.set_external_profile({})
	shafts.configure(atmosphere_enabled and settings[&"shafts"],settings,forest,_world.get_node("Environment/DirectionalLight3D"))
	_checks[&"trees"].set_pressed_no_signal(trees_enabled)
	_checks[&"atmosphere"].set_pressed_no_signal(atmosphere_enabled)
	for key in [&"tree_shadows",&"tree_collision",&"shafts"]:
		_checks[key].set_pressed_no_signal(settings[key])
	for key in features:
		_checks[key].set_pressed_no_signal(features[key])
	for key in _spins:
		_spins[key].set_value_no_signal(settings[key])
	for key in _colors:
		_colors[key].color = settings[key]
	get_tree().set_meta(SESSION_KEY,{"trees":trees_enabled,"atmosphere":atmosphere_enabled,"settings":settings.duplicate(),"features":features.duplicate()})

func _process(_delta: float) -> void:
	if _stats!=null and _panel._panel.visible:
		_stats.text = "可见树木：%d / 设定%d    林间光束：%d\n树林固定在生成位置；场景切换保留参数。" % [forest.actual_count if trees_enabled else 0,int(settings[&"tree_count"]),shafts.multimesh.instance_count if shafts.visible else 0]

func _input(event: InputEvent) -> void:
	if not _ready_for_changes or not _panel._panel_enabled:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.ctrl_pressed \
		and (event.physical_keycode==KEY_F4 or event.keycode==KEY_F4):
		_open_section()
		get_viewport().set_input_as_handled()

func _open_section() -> void:
	if _panel._panel.visible and _panel._debug_section==&"reference_forest":
		_panel._toggle_panel()
		return
	if not _panel._panel.visible:
		_panel._toggle_panel()
	_panel._debug_section = &"reference_forest"
	await get_tree().process_frame
	await get_tree().process_frame
	if _panel._panel.visible and _panel._debug_section==&"reference_forest":
		_panel._scroll.scroll_vertical = int(_heading.position.y)

func _exit_tree() -> void:
	if _ready_for_changes and is_instance_valid(_atmosphere) and _atmosphere.is_inside_tree():
		_atmosphere.set_external_profile({})

func _add_check(column: VBoxContainer,key: StringName,text: String,value: bool,callback: Callable) -> void:
	var check := CheckBox.new()
	check.text = text
	check.set_pressed_no_signal(value)
	check.toggled.connect(callback)
	_checks[key] = check
	column.add_child(check)

func _build_ui() -> void:
	var column: VBoxContainer = _panel._npc_heading.get_parent()
	column.add_child(HSeparator.new())
	_heading = Label.new()
	_heading.text = "参考树林与光效 · Ctrl+F4"
	_heading.add_theme_font_size_override("font_size",24)
	column.add_child(_heading)
	var help := Label.new()
	help.text = "导入参考项目的山毛榉树与原贴图。\n林地光效优先于F3；关闭后恢复F3设置。"
	help.add_theme_font_size_override("font_size",15)
	column.add_child(help)
	_add_check(column,&"trees","显示参考树林（默认关闭）",trees_enabled,set_trees_enabled)
	_add_check(column,&"atmosphere","启用参考林地光效（默认关闭）",atmosphere_enabled,set_atmosphere_enabled)
	var enable := Button.new()
	enable.text = "一键开启树林与林地光效"
	enable.pressed.connect(func() -> void:
		trees_enabled = true
		atmosphere_enabled = true
		_apply())
	column.add_child(enable)
	for key in [&"tree_shadows",&"tree_collision"]:
		var text: String = {&"tree_shadows":"树木投射阴影",&"tree_collision":"树干碰撞（可选，默认关闭）",&"shafts":"林间空间光束"}[key]
		_add_check(column,key,text,settings[key],func(value: bool) -> void:
			settings[key] = value
			_apply())
	var lighting_controls := VBoxContainer.new()
	_add_check(lighting_controls,&"shafts","林间空间光束",settings[&"shafts"],func(value: bool) -> void:
		settings[&"shafts"] = value
		_apply())
	for key in features:
		_add_check(lighting_controls,key,_atmosphere.FEATURE_LABELS[key],features[key],func(value: bool) -> void:
			features[key] = value
			_apply())
	_stats = Label.new()
	_stats.add_theme_font_size_override("font_size",15)
	column.add_child(_stats)
	var relocate := Button.new()
	relocate.text = "在巨龙当前位置重新生成树林"
	relocate.pressed.connect(func() -> void:
		forest.relocate(_world.get_node("Dragon").global_position)
		_apply())
	column.add_child(relocate)
	for key in COLOR_LABELS:
		var row := HBoxContainer.new()
		var text := Label.new()
		text.text = COLOR_LABELS[key]
		text.custom_minimum_size = Vector2(225,34)
		row.add_child(text)
		var picker := ColorPickerButton.new()
		picker.edit_alpha = false
		picker.custom_minimum_size = Vector2(190,34)
		picker.color = settings[key]
		picker.color_changed.connect(func(value: Color) -> void:
			settings[key] = value
			_apply())
		_colors[key] = picker
		row.add_child(picker)
		lighting_controls.add_child(row)
	for field in FIELDS:
		if field[0]==&"fog_density":
			column.add_child(HSeparator.new())
			var lighting_title := Label.new()
			lighting_title.text = "林地光效参数"
			lighting_title.add_theme_font_size_override("font_size",22)
			column.add_child(lighting_title)
			column.add_child(lighting_controls)
		var row := HBoxContainer.new()
		var text := Label.new()
		text.text = field[1]
		text.custom_minimum_size = Vector2(225,34)
		row.add_child(text)
		var spin := SpinBox.new()
		spin.custom_minimum_size = Vector2(190,34)
		spin.min_value = field[2]
		spin.max_value = field[3]
		spin.step = field[4]
		spin.suffix = field[5]
		spin.value = settings[field[0]]
		spin.value_changed.connect(func(value: float) -> void: apply_setting(field[0],value))
		_spins[field[0]] = spin
		row.add_child(spin)
		column.add_child(row)
	var reset := Button.new()
	reset.text = "重置F4参数（保留树林和光效开关）"
	reset.pressed.connect(func() -> void:
		settings = default_settings()
		for key in features:
			features[key] = true
		_apply())
	column.add_child(reset)
	_panel._hint.text += "    Ctrl+F4：参考树林"
