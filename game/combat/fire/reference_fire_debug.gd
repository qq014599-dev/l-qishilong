extends Node
## Both effects use the same mouth, aim and breath timing.
const VIDEO := 1
const VOLUME := 4
const FIELDS := [
	[&"ref_rate","新增火流粒子流量",60.0,1400.0,20.0,"个/秒",720.0],
	[&"ref_speed","新增火流喷射速度",10.0,90.0,1.0,"米/秒",48.0],
	[&"ref_range","新增火流射程",5.0,65.0,1.0,"米",32.0],
	[&"ref_radius","新增火流嘴前半径",0.1,1.0,0.05,"米",0.3],
	[&"ref_angle","新增火流张开全角",0.0,45.0,1.0,"度",16.0],
	[&"ref_far_radius","新增火团最大半径",0.5,5.0,0.1,"米",2.8],
	[&"ref_turbulence","新增火流翻卷强度",0.0,4.0,0.1,"",1.3],
	[&"ref_lift","新增火流上浮加速度",0.0,6.0,0.2,"米/秒²",0.7],
	[&"ref_impact_life","新增落点火浪寿命",0.1,2.0,0.1,"秒",0.75],
	[&"ref_impact_interval","新增同落点火浪间隔",0.02,0.3,0.02,"秒",0.08],
	[&"ref_brightness","新增火焰亮度",0.2,4.0,0.1,"",1.6],
	[&"ref_opacity","新增火焰不透明度",0.1,1.0,0.05,"",0.72],
	[&"ref_smoke_rate","新增烟雾流量",0.0,100.0,5.0,"个/秒",35.0],
	[&"ref_smoke_opacity","新增烟雾浓度",0.0,0.6,0.02,"",0.18],
	[&"ref_spark_rate","新增火星流量",0.0,250.0,5.0,"个/秒",75.0],
	[&"ref_light","新增龙身暖光（可选）",0.0,3.0,0.1,"",0.0],
]
const COMBAT_FIELDS := [
	[&"ref_health","新增士兵生命",10.0,300.0,5.0,"",70.0],
	[&"ref_direct_damage","新增火流接触伤害",0.0,250.0,5.0,"/秒",85.0],
	[&"ref_ignite_delay","新增点燃所需接触",0.02,1.0,0.02,"秒",0.12],
	[&"ref_burn_damage","新增持续燃烧伤害",0.0,150.0,5.0,"/秒",35.0],
	[&"ref_burn_time","新增离开火流后燃烧",0.2,8.0,0.2,"秒",4.0],
	[&"ref_knockback","新增火流击退力度",0.0,22.0,0.5,"",8.0],
	[&"ref_launch","新增火流向上冲力",0.0,12.0,0.5,"",4.0],
]
const VOLUME_FIELDS := [
	[&"ref_range", "体积火流射程", 5.0, 65.0, 1.0, "米", 36.0],
	[&"ref_speed", "喷射速度", 10.0, 90.0, 1.0, "米/秒", 44.0],
	[&"ref_rate", "喷射采样密度", 60.0, 320.0, 10.0, "个/秒", 180.0],
	[&"ref_radius", "喷口半径", 0.1, 1.0, 0.05, "米", 0.46],
	[&"ref_angle", "火流张开全角", 0.0, 30.0, 1.0, "度", 6.0],
	[&"ref_brightness", "火芯亮度", 0.5, 6.0, 0.1, "", 3.4],
	[&"ref_turbulence", "火焰翻卷", 0.0, 2.5, 0.1, "", 1.0],
	[&"volume_wrap", "撞击后沿表面扩散", 0.0, 14.0, 0.5, "米/秒", 7.0],
	[&"volume_smoke", "冷却浓烟厚度", 0.0, 3.0, 0.1, "", 1.1],
	[&"ref_impact_life", "火浪与浓烟存留", 0.4, 4.0, 0.1, "秒", 2.6],
	[&"volume_budget", "体积绘制预算", 20.0, 100.0, 4.0, "团", 60.0],
]
var settings: Dictionary = {}
var volume_settings: Dictionary = {}
var mode := VIDEO
var combat_enabled := false
var jet: MultiMeshInstance3D
var video_jet: MultiMeshInstance3D
var volume_jet: MultiMeshInstance3D
var combat: Node
var _dragon: CharacterBody3D
var _squad: Node3D
var _panel: CanvasLayer
var _mode_control: OptionButton
var _combat_control: CheckBox
var _spins: Dictionary = {}
var _stats: Label
var _combat_stats: Label
var _video_controls: VBoxContainer
var _volume_controls: VBoxContainer
var _exclude: Array[RID] = []

static func default_settings() -> Dictionary:
	var values := {}
	for field in FIELDS+COMBAT_FIELDS:
		values[field[0]] = field[6]
	return values

func _ready() -> void:
	process_physics_priority = 210
	set_physics_process(false)
	settings = default_settings()
	volume_settings = default_settings()
	for field in VOLUME_FIELDS:
		volume_settings[field[0]] = field[6]
	# The volume itself supplies smoke after collision. The base emitter supplies sparks.
	volume_settings[&"ref_smoke_rate"] = 0.0
	volume_settings[&"ref_spark_rate"] = 24.0
	call_deferred("_setup")

func _setup() -> void:
	_dragon = get_parent().get_node("Dragon")
	_squad = get_parent().get_node("NPCSquad")
	_panel = get_parent().get_node("RuntimeTuning")
	_exclude.append(_dragon.get_rid())
	jet = load("res://game/combat/fire/reference_fire_jet.gd").new()
	jet.name = "IndependentReferenceJet"
	add_child(jet)
	video_jet = jet
	combat = load("res://game/combat/fire/reference_fire_combat.gd").new()
	combat.name = "OptionalSoldierFireCombat"
	add_child(combat)
	_build_controls()
	var lava = _dragon.lava_breath
	lava.set_physics_process(false)
	lava._surface_instance.hide()
	lava.flames.hide()
	set_physics_process(true)
	_squad.deployment_reset.connect(_reset_new_battle)

func set_mode(value: int) -> void:
	if value not in [VIDEO, VOLUME] or jet == null:
		return
	if value != mode:
		combat.reset(_squad)
		mode = value
		if mode == VOLUME and volume_jet == null:
			volume_jet = preload("res://game/combat/fire/force_field_fire_jet.gd").new()
			volume_jet.name = "ForceFieldVolumeJet"
			add_child(volume_jet)
		_replace_jet(video_jet if mode == VIDEO else volume_jet)
	_mode_control.select(_mode_control.get_item_index(mode))
	_video_controls.visible = mode == VIDEO
	_volume_controls.visible = mode == VOLUME

func set_video_renderer(renderer: MultiMeshInstance3D) -> void:
	video_jet = renderer
	if mode == VIDEO:
		_replace_jet(renderer)
	else:
		renderer.hide()

func _replace_jet(next: MultiMeshInstance3D) -> void:
	if next == jet:
		return
	jet.clear()
	jet.hide()
	jet = next
	jet.show()

func get_active_settings() -> Dictionary:
	return settings if mode == VIDEO else volume_settings

func clear_effect() -> void:
	_dragon.lava_breath.clear_lava()
	jet.clear()

func set_combat_enabled(value: bool) -> void:
	combat_enabled = value
	if not value and combat != null:
		_reset_new_battle()
	if _combat_control != null:
		_combat_control.set_pressed_no_signal(value)

func _reset_new_battle() -> void:
	combat.reset(_squad)
	jet.clear()

func apply_setting(key: StringName, value: float) -> void:
	for field in FIELDS+COMBAT_FIELDS:
		if field[0] == key:
			settings[key] = clampf(value,field[2],field[3])
			return

func _physics_process(delta: float) -> void:
	var lava = _dragon.lava_breath
	# Advance the shared burst timer while the retired lava renderer stays idle.
	var delay: float = lava._delay
	lava._delay = maxf(0.0, delay - delta)
	var active_delta := maxf(0.0, delta - delay)
	if not lava._continuous:
		active_delta = minf(active_delta, float(lava._remaining))
	var emitting: bool = lava.is_active() and active_delta > 0.0
	var active := get_active_settings()
	jet.advance(delta, emitting, lava.get_mouth_transform(), _dragon.velocity, active, _exclude, active_delta, delay)
	if emitting and not lava._continuous:
		lava._remaining = maxf(0.0, float(lava._remaining) - active_delta)
	if combat_enabled:
		if mode == VOLUME:
			for field in COMBAT_FIELDS:
				volume_settings[field[0]] = settings[field[0]]
		combat.advance(delta, jet, _squad, active)

func _process(_delta: float) -> void:
	if _stats != null and _panel._panel.visible:
		var smoke_count: int = jet.get_cooling_count() if mode == VOLUME else jet.smoke.particles.size()
		_stats.text = "火流采样：%d  落点：%d  烟：%d\n特效 CPU：%.2f ms" % [jet.get_jet_count(), jet.get_impact_count(), smoke_count, jet.update_ms]
		_combat_stats.text = "新增燃烧：%d  倒地：%d  累计点燃：%d\n新增战斗耗时：%.2f ms" % [combat.get_burning_count(),combat.get_down_count(),combat.total_ignitions,combat.update_ms]

func _build_controls() -> void:
	var fire := VBoxContainer.new()
	fire.add_theme_constant_override("separation",10)
	_insert_group(fire,_panel._lava_heading)
	var title := Label.new()
	title.text = "火焰方案"
	title.add_theme_font_size_override("font_size",20)
	fire.add_child(title)
	_mode_control = OptionButton.new()
	_mode_control.add_item("视频参考火流", VIDEO)
	_mode_control.add_item("Force Field · 体积喷火", VOLUME)
	_mode_control.select(0)
	_mode_control.item_selected.connect(func(index: int) -> void: set_mode(_mode_control.get_item_id(index)))
	fire.add_child(_mode_control)
	_video_controls = VBoxContainer.new()
	fire.add_child(_video_controls)
	_add_fields(_video_controls, FIELDS)
	var reset := Button.new()
	reset.text = "重置视频火流参数"
	reset.pressed.connect(func() -> void: _reset_fields(FIELDS))
	_video_controls.add_child(reset)
	_volume_controls = VBoxContainer.new()
	fire.add_child(_volume_controls)
	for field in VOLUME_FIELDS:
		var row := HBoxContainer.new()
		var label := Label.new()
		label.text = field[1]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var spin := SpinBox.new()
		spin.min_value = field[2]
		spin.max_value = field[3]
		spin.step = field[4]
		spin.suffix = field[5]
		spin.value = field[6]
		spin.value_changed.connect(func(value: float) -> void: volume_settings[field[0]] = value)
		row.add_child(spin)
		_volume_controls.add_child(row)
	_volume_controls.hide()
	_stats = Label.new()
	fire.add_child(_stats)
	fire.add_child(HSeparator.new())
	var battle := VBoxContainer.new()
	battle.add_theme_constant_override("separation",10)
	_insert_group(battle,_panel._npc_heading)
	_combat_control = CheckBox.new()
	_combat_control.text = "新增：火流点燃、击退与烧倒士兵"
	_combat_control.toggled.connect(set_combat_enabled)
	battle.add_child(_combat_control)
	var battle_help := Label.new()
	battle_help.text = "默认关闭，两种火流都可点燃士兵。\n重置战斗或切换火流时恢复士兵。"
	battle_help.add_theme_font_size_override("font_size",15)
	battle.add_child(battle_help)
	_add_fields(battle,COMBAT_FIELDS)
	_combat_stats = Label.new()
	battle.add_child(_combat_stats)
	var reset_battle := Button.new()
	reset_battle.text = "重置新增战斗与受影响士兵"
	reset_battle.pressed.connect(_reset_new_battle)
	battle.add_child(reset_battle)
	var reset_settings := Button.new()
	reset_settings.text = "只重置新增战斗参数"
	reset_settings.pressed.connect(func() -> void: _reset_fields(COMBAT_FIELDS))
	battle.add_child(reset_settings)
	battle.add_child(HSeparator.new())

func _insert_group(group: Control, heading: Label) -> void:
	var column := heading.get_parent()
	column.add_child(group)
	# Existing heading and description keep their shortcut scroll target.
	column.move_child(group,heading.get_index()+2)

func _add_fields(column: VBoxContainer, fields: Array) -> void:
	for field in fields:
		var row := HBoxContainer.new()
		var label := Label.new()
		label.text = field[1]
		label.custom_minimum_size = Vector2(225,34)
		row.add_child(label)
		var spin := SpinBox.new()
		spin.min_value = field[2]
		spin.max_value = field[3]
		spin.step = field[4]
		spin.suffix = field[5]
		spin.value = settings[field[0]]
		spin.custom_minimum_size = Vector2(190,34)
		spin.value_changed.connect(func(value: float) -> void: apply_setting(field[0],value))
		row.add_child(spin)
		_spins[field[0]] = spin
		column.add_child(row)

func _reset_fields(fields: Array) -> void:
	for field in fields:
		settings[field[0]] = field[6]
		(_spins[field[0]] as SpinBox).set_value_no_signal(field[6])
