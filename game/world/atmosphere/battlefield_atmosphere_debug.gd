extends Node
## Reversible, additive atmosphere preset for the Compatibility renderer.
const FIELDS := [
	[&"fog_density","远景雾最大浓度",0.0,1.0,0.01,"",0.65],
	[&"fog_begin","雾开始距离",0.0,150.0,1.0,"米",12.0],
	[&"fog_end","远景雾覆盖距离",40.0,1500.0,5.0,"米",220.0],
	[&"fog_curve","雾的距离渐变曲线",0.2,3.0,0.05,"",1.25],
	[&"fog_brightness","雾气受光亮度",0.0,2.0,0.05,"倍",1.0],
	[&"fog_sky_affect","天空受雾影响",0.0,1.0,0.05,"",0.65],
	[&"sun_scatter","雾中阳光散射",0.0,1.0,0.01,"",0.18],
	[&"sun_energy","太阳光照强度",0.2,4.0,0.05,"倍",1.5],
	[&"sun_elevation","太阳高度角",5.0,80.0,1.0,"度",18.0],
	[&"sun_azimuth","太阳水平方位",-180.0,180.0,1.0,"度",-145.0],
	[&"glow_intensity","高亮柔光强度",0.0,1.0,0.02,"",0.22],
	[&"glow_threshold","高亮柔光阈值",0.3,1.0,0.02,"",0.82],
	[&"glow_radius","高亮柔光半径",2.0,40.0,1.0,"像素",12.0],
	[&"mist_opacity","贴地雾带透明度",0.0,0.3,0.01,"",0.1],
	[&"mist_density","雾带浓度倍率",0.0,5.0,0.1,"倍",1.0],
	[&"mist_altitude","雾带整体抬升高度",-5.0,50.0,0.5,"米",0.0],
	[&"mist_height","雾带垂直厚度",0.8,30.0,0.2,"米",2.8],
	[&"mist_height_falloff","雾带向上稀薄程度",0.0,8.0,0.1,"",0.0],
	[&"mist_range","雾带覆盖范围",20.0,240.0,1.0,"米",66.0],
	[&"mist_noise_scale","雾团纹理尺度",0.1,4.0,0.1,"倍",1.0],
	[&"mist_softness","雾带边缘柔和度",0.1,1.0,0.02,"",0.84],
	[&"mist_speed","贴地薄雾漂移速度",0.0,2.0,0.05,"",0.5],
	[&"mist_wind_angle","雾气水平漂移方向",-180.0,180.0,1.0,"度",-22.0],
	[&"rays_strength","逆光光束与光晕强度",0.0,1.0,0.02,"",0.18],
]
const FEATURE_LABELS := {
	&"fog":"距离薄雾与远景雾化",
	&"sunlight":"暖色日照与环境色调",
	&"glow":"高亮柔光 / 辉光",
	&"mist":"流动贴地薄雾",
	&"rays":"逆光光束与太阳光晕",
}
const COLOR_LABELS := {
	&"fog_color":"雾气与天际颜色",
	&"sun_color":"太阳光颜色",
	&"rays_color":"逆光光束 / 光晕颜色",
	&"glow_color":"高亮辉光颜色",
}
const ENV_PROPERTIES := [
	&"sky",&"ambient_light_energy",
	&"fog_enabled",&"fog_mode",&"fog_density",&"fog_depth_begin",&"fog_depth_end",
	&"fog_depth_curve",&"fog_light_color",&"fog_light_energy",&"fog_sky_affect",
	&"fog_aerial_perspective",&"fog_sun_scatter",&"fog_height_density",
	&"ambient_light_color",&"tonemap_exposure",&"adjustment_enabled",
	&"adjustment_saturation",&"glow_enabled",&"glow_intensity",&"glow_hdr_threshold",&"glow_bloom",
]
const SESSION_KEY := &"battlefield_atmosphere_state"
var enabled := false
var settings: Dictionary = {}
var features: Dictionary = {}
var environment_instance: Environment
var mist: Node3D
var glare: CanvasLayer
var glow: CanvasLayer
var _world: Node
var _world_env: WorldEnvironment
var _sun: DirectionalLight3D
var _original_environment: Environment
var _sun_state: Dictionary
var _panel: CanvasLayer
var _heading: Label
var _master: CheckBox
var _checks: Dictionary = {}
var _spins: Dictionary = {}
var _colors: Dictionary = {}
var _ready_for_changes := false
var _external_profile: Dictionary = {}
var _weather_profile: Dictionary = {}
var _override_notice: Label

static func default_settings() -> Dictionary:
	var values := {
		&"fog_color":Color(0.70,0.66,0.56),
		&"sun_color":Color(1.0,0.86,0.68),
		&"rays_color":Color(1.0,0.86,0.68),
		&"glow_color":Color.WHITE,
	}
	for field in FIELDS:
		values[field[0]] = field[6]
	return values

func _ready() -> void:
	set_physics_process(false)
	call_deferred("_setup")

func _setup() -> void:
	_world = get_parent()
	_world_env = _world.get_node("Environment/WorldEnvironment")
	_sun = _world.get_node("Environment/DirectionalLight3D")
	_panel = _world.get_node("RuntimeTuning")
	_original_environment = _world_env.environment
	_sun_state = {&"transform":_sun.transform,&"light_color":_sun.light_color,&"light_energy":_sun.light_energy}
	# The authored Sky remains shared and is never edited. Fog tints its
	# horizon without allocating extra radiance maps in the GLES3 renderer.
	environment_instance = _original_environment.duplicate(false)
	settings = default_settings()
	for key in FEATURE_LABELS:
		features[key] = true
	if get_tree().has_meta(SESSION_KEY):
		var state: Dictionary = get_tree().get_meta(SESSION_KEY)
		enabled = state.get("enabled",false)
		settings.merge(state.get("settings",{}),true)
		features.merge(state.get("features",{}),true)
	mist = load("res://game/world/atmosphere/battlefield_ground_mist.gd").new()
	mist.name = "TerrainGroundMist"
	add_child(mist)
	mist.setup(_world)
	glare = load("res://game/world/atmosphere/battlefield_sun_glare.gd").new()
	glare.name = "SunGlare"
	add_child(glare)
	glare.setup(_sun)
	glow = load("res://game/world/atmosphere/battlefield_soft_glow.gd").new()
	glow.name = "SoftHighlightGlow"
	add_child(glow)
	_build_ui()
	_ready_for_changes = true
	set_enabled(enabled)

func set_enabled(value: bool) -> void:
	enabled = value
	if not _ready_for_changes:
		return
	_refresh_effective_state()
	_master.set_pressed_no_signal(enabled)
	_save_session()

## F4 can temporarily supply a complete profile without editing F3's controls.
func set_external_profile(profile: Dictionary) -> void:
	_external_profile = profile.duplicate(true)
	if _ready_for_changes:
		_refresh_effective_state()
		_override_notice.visible = not _external_profile.is_empty()

## Weather overrides distance fog and lighting while F3/F4 keep their own values.
func set_weather_profile(profile: Dictionary) -> void:
	_weather_profile = profile.duplicate(false)
	if _ready_for_changes:
		_refresh_effective_state()


func get_authored_sky() -> Sky:
	return _original_environment.sky


func _refresh_effective_state() -> void:
	var atmosphere_active := enabled or not _external_profile.is_empty()
	if atmosphere_active or not _weather_profile.is_empty():
		_world_env.environment = environment_instance
		_apply()
	else:
		_restore()
		mist.configure(false,settings)
		glare.configure(false,settings)
		glow.configure(false,settings)
	set_physics_process(atmosphere_active)

func set_feature(key: StringName,value: bool) -> void:
	if not features.has(key):
		return
	features[key] = value
	if _checks.has(key):
		_checks[key].set_pressed_no_signal(value)
	if enabled or not _external_profile.is_empty():
		_apply()
	_save_session()

func apply_setting(key: StringName,value: float) -> void:
	for field in FIELDS:
		if field[0]==key:
			settings[key] = clampf(value,field[2],field[3])
			# The start and end must remain ordered, including direct API changes.
			settings[&"fog_end"] = maxf(settings[&"fog_end"],settings[&"fog_begin"]+5.0)
			_sync_values()
			if enabled or not _external_profile.is_empty():
				_apply()
			_save_session()
			return

func reset_settings() -> void:
	settings = default_settings()
	for key in FEATURE_LABELS:
		features[key] = true
		_checks[key].set_pressed_no_signal(true)
	_sync_values()
	if enabled or not _external_profile.is_empty():
		_apply()
	_save_session()

func _apply() -> void:
	var atmosphere_active := enabled or not _external_profile.is_empty()
	var values: Dictionary = _external_profile.get("settings",settings)
	var flags: Dictionary = _external_profile.get("features",features)
	# Always compute from the authored baseline, never from an already tinted value.
	for key in ENV_PROPERTIES:
		environment_instance.set(key,_original_environment.get(key))
	for key in _sun_state:
		_sun.set(key,_sun_state[key])
	if atmosphere_active and flags[&"fog"]:
		environment_instance.fog_enabled = true
		environment_instance.fog_mode = Environment.FOG_MODE_DEPTH
		environment_instance.fog_density = values[&"fog_density"]
		environment_instance.fog_depth_begin = values[&"fog_begin"]
		environment_instance.fog_depth_end = values[&"fog_end"]
		environment_instance.fog_depth_curve = values[&"fog_curve"]
		environment_instance.fog_light_color = values[&"fog_color"]
		environment_instance.fog_light_energy = values[&"fog_brightness"]
		environment_instance.fog_aerial_perspective = 0.0
		environment_instance.fog_sky_affect = values[&"fog_sky_affect"]
		environment_instance.fog_sun_scatter = values[&"sun_scatter"]
		environment_instance.fog_height_density = 0.0
	if atmosphere_active and flags[&"sunlight"]:
		_sun.light_color = values[&"sun_color"]
		_sun.light_energy = values[&"sun_energy"]
		_sun.rotation_degrees = Vector3(-values[&"sun_elevation"],values[&"sun_azimuth"],0)
	if not _weather_profile.is_empty():
		_apply_weather()
	glow.configure(atmosphere_active and flags[&"glow"],values)
	mist.configure(atmosphere_active and flags[&"mist"],values)
	glare.configure(atmosphere_active and flags[&"rays"] and _weather_profile.is_empty(),values)


func _apply_weather() -> void:
	environment_instance.sky = _weather_profile["sky"]
	environment_instance.ambient_light_energy = _weather_profile["ambient_energy"]
	environment_instance.fog_enabled = true
	environment_instance.fog_mode = Environment.FOG_MODE_DEPTH
	environment_instance.fog_depth_begin = 0.0
	environment_instance.fog_depth_end = _weather_profile["fog_end"]
	environment_instance.fog_depth_curve = 1.0
	environment_instance.fog_density = _weather_profile["fog_density"]
	environment_instance.fog_light_color = _weather_profile["fog_color"]
	environment_instance.fog_light_energy = 1.0
	environment_instance.fog_sky_affect = 0.18
	environment_instance.fog_sun_scatter = 0.0
	environment_instance.fog_aerial_perspective = 0.0
	environment_instance.fog_height_density = 0.0
	_sun.light_energy = _weather_profile["sun_energy"]
	_sun.light_color = _weather_profile["sun_color"]

func _restore() -> void:
	if is_instance_valid(_world_env):
		_world_env.environment = _original_environment
	if is_instance_valid(_sun):
		for key in _sun_state:
			_sun.set(key,_sun_state[key])

func _save_session() -> void:
	if _ready_for_changes:
		get_tree().set_meta(SESSION_KEY,{"enabled":enabled,"settings":settings.duplicate(),"features":features.duplicate()})

func _exit_tree() -> void:
	if _ready_for_changes:
		_restore()

func _physics_process(delta: float) -> void:
	mist.advance(delta,_world.get_node("Dragon").global_position)
	glare.advance(delta)

func _input(event: InputEvent) -> void:
	if not _ready_for_changes or not _panel._panel_enabled:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.ctrl_pressed \
		and (event.physical_keycode==KEY_F3 or event.keycode==KEY_F3):
		_open_section()
		get_viewport().set_input_as_handled()

func _open_section() -> void:
	if _panel._panel.visible and _panel._debug_section==&"battlefield_environment":
		_panel._toggle_panel()
		return
	if not _panel._panel.visible:
		_panel._toggle_panel()
	_panel._debug_section = &"battlefield_environment"
	await get_tree().process_frame
	await get_tree().process_frame
	if _panel._panel.visible and _panel._debug_section==&"battlefield_environment":
		_panel._scroll.scroll_vertical = int(_heading.position.y)

func _sync_values() -> void:
	for key in _spins:
		_spins[key].set_value_no_signal(settings[key])
	for key in _colors:
		_colors[key].color = settings[key]

func _build_ui() -> void:
	var column: VBoxContainer = _panel._npc_heading.get_parent()
	column.add_child(HSeparator.new())
	_heading = Label.new()
	_heading.text = "战场环境氛围 · Ctrl+F3"
	_heading.add_theme_font_size_override("font_size",24)
	column.add_child(_heading)
	var help := Label.new()
	help.text = "参考图：金色薄雾、柔和日照与朦胧远景。\n总开关关闭可对比原场景；修改立即生效。"
	help.add_theme_font_size_override("font_size",15)
	column.add_child(help)
	_override_notice = Label.new()
	_override_notice.text = "Ctrl+F4 林地氛围正在生效。\n关闭F4光效后，恢复本页开关与数值。"
	_override_notice.add_theme_font_size_override("font_size",15)
	_override_notice.visible = false
	column.add_child(_override_notice)
	_master = CheckBox.new()
	_master.text = "启用参考图环境氛围（默认关闭）"
	_master.toggled.connect(set_enabled)
	column.add_child(_master)
	for key in FEATURE_LABELS:
		var check := CheckBox.new()
		check.text = FEATURE_LABELS[key]
		check.set_pressed_no_signal(features[key])
		check.toggled.connect(func(value: bool) -> void: set_feature(key,value))
		_checks[key] = check
		column.add_child(check)
	for key in COLOR_LABELS:
		var row := HBoxContainer.new()
		var label := Label.new()
		label.text = COLOR_LABELS[key]
		label.custom_minimum_size = Vector2(225,34)
		row.add_child(label)
		var picker := ColorPickerButton.new()
		picker.custom_minimum_size = Vector2(190,34)
		picker.edit_alpha = false
		picker.color = settings[key]
		picker.color_changed.connect(func(value: Color) -> void:
			settings[key] = value
			if enabled or not _external_profile.is_empty():
				_apply()
			_save_session())
		_colors[key] = picker
		row.add_child(picker)
		column.add_child(row)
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
		spin.value = settings[field[0]]
		spin.value_changed.connect(func(value: float) -> void: apply_setting(field[0],value))
		_spins[field[0]] = spin
		row.add_child(spin)
		column.add_child(row)
	var reset := Button.new()
	reset.text = "恢复参考图参数（保留总开关）"
	reset.pressed.connect(reset_settings)
	column.add_child(reset)
	_panel._hint.text += "\nCtrl+F3：环境氛围"
