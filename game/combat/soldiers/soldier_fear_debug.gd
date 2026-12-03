extends Node
const FIELDS := [
	[&"fear_distance","与龙身体的畏惧距离",5.0,40.0,0.5,"米",12.0],
	[&"fear_band","包围圈基础厚度",2.0,25.0,0.5,"米",10.0],
	[&"fear_spacing","士兵疏密间距",1.6,3.5,0.1,"米",2.1],
	[&"fear_irregularity","圈形不规则幅度",0.0,6.0,0.2,"米",3.0],
	[&"fear_gaps","人群疏密与缺口程度",0.0,1.0,0.1,"",0.8],
	[&"fear_hesitation","补位前犹豫停顿",0.0,3.0,0.1,"秒",1.1],
	[&"fear_follow","谨慎补位步速比例",0.1,1.0,0.05,"倍",0.55],
	[&"fear_reaction","退避响应速度",1.0,15.0,0.5,"",7.0],
	[&"fear_head_distance","龙头周围退避半径",0.0,12.0,0.5,"米",5.0],
	[&"fear_fire_range","喷火预警距离",5.0,60.0,1.0,"米",38.0],
	[&"fear_fire_spread","喷火避让全角",10.0,90.0,2.0,"度",36.0],
	[&"fear_memory","受惊后继续退避",0.0,5.0,0.2,"秒",1.8],
	[&"fear_turn","面向巨龙转身速度",30.0,240.0,5.0,"度/秒",140.0],
]
var mode := 3
var behavior: Node
var front_behavior:Node
var melee: Node
var _squad: Node3D
var _panel: CanvasLayer
var _selector: OptionButton
var _stats: Label
var _shuffle: Button
var _spins: Dictionary = {}

func _ready() -> void:
	call_deferred("_setup")

func _setup() -> void:
	_squad = get_parent().get_node("NPCSquad")
	_panel = get_parent().get_node("RuntimeTuning")
	behavior = load("res://game/combat/soldiers/soldier_fear.gd").new()
	behavior.name = "IrregularFearBehavior"
	for field in FIELDS:
		behavior.settings[field[0]] = field[6]
	add_child(behavior)
	front_behavior=load("res://game/combat/soldiers/front_soldier_formation.gd").new()
	front_behavior.settings=behavior.settings
	add_child(front_behavior)
	melee = preload("res://game/combat/soldiers/soldier_melee.gd").new()
	melee.settings = behavior.settings
	add_child(melee)
	_build_ui()
	set_mode(mode)
	for button in _panel._npc_count_buttons.values():
		button.pressed.connect(behavior.reset_motion)
	_panel._npc_enabled.toggled.connect(func(_value: bool) -> void: behavior.reset_motion())

func set_mode(value: int) -> void:
	if value not in [0, 1, 2, 3] or _squad==null:
		return
	var was_melee := mode == 3
	mode = value
	_squad.formation_behavior = [null, behavior, front_behavior, melee][mode]
	if mode == 3 or was_melee:
		if _squad.enabled:
			_squad.configure(true, _squad.selected_count)
	else:
		if mode==2:front_behavior.begin_deployment(_squad)
		(front_behavior if mode==2 else behavior).reposition_standing(_squad)
	_shuffle.text = "重新部署两军" if mode == 3 else "重新布置站立士兵（保留倒地）"
	if _selector!=null:
		_selector.select(mode)

func _process(_delta: float) -> void:
	if _stats!=null and _panel._panel.visible:
		if mode == 3:
			_stats.text = "两军各占总人数的一半\n近战倒地   蓝军 %d   红军 %d" % [melee.casualties[0], melee.casualties[1]]
			return
		var active=front_behavior if mode==2 else behavior
		_stats.text = "当前受惊：%d   新队形耗时：%.2f ms\n正常移动始终不超过主角步行速度。" % [active.afraid_count,active.last_tick_ms]

func _build_ui() -> void:
	var column: VBoxContainer = _panel._npc_heading.get_parent()
	var top := VBoxContainer.new()
	var label := Label.new()
	label.text = "士兵队形与行为"
	label.add_theme_font_size_override("font_size",20)
	top.add_child(label)
	_selector = OptionButton.new()
	_selector.add_item("原有方阵",0)
	_selector.add_item("不规则包围 · 畏惧退避（默认）",1)
	_selector.set_item_text(1,"不规则包围 · 畏惧退避")
	_selector.add_item("前方多个方阵 · 驻守与退避",2)
	_selector.add_item("蓝红两军 · 近战对阵（默认）",3)
	_selector.item_selected.connect(set_mode)
	top.add_child(_selector)
	column.add_child(top)
	var index: int = _panel._npc_heading.get_index()+2
	column.move_child(top,index)
	# Keep visibility and count controls immediately accessible before tuning.
	column.move_child(_panel._npc_enabled,index+1)
	column.move_child(_panel._npc_count_buttons[10].get_parent(),index+2)
	column.move_child(_panel._npc_stats,index+3)
	var advanced := VBoxContainer.new()
	advanced.add_theme_constant_override("separation",10)
	column.add_child(advanced)
	column.move_child(advanced,index+4)
	var help := Label.new()
	help.text = "两军在前方列阵，接近后就近交战。\n龙靠近或喷火时，士兵会优先避让。"
	help.add_theme_font_size_override("font_size",15)
	advanced.add_child(help)
	for field in FIELDS:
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
		spin.value = field[6]
		spin.value_changed.connect(func(value: float) -> void:
			behavior.settings[field[0]] = value
			behavior.invalidate())
		spin.value_changed.connect(func(_value:float):front_behavior.invalidate())
		_spins[field[0]] = spin
		row.add_child(spin)
		advanced.add_child(row)
	_stats = Label.new()
	advanced.add_child(_stats)
	_shuffle = Button.new()
	_shuffle.pressed.connect(func() -> void:
		if mode == 3:
			_squad.configure(_squad.enabled, _squad.selected_count)
			return
		var active=front_behavior if mode==2 else behavior
		active.seed_value+=137
		if mode==2:active.begin_deployment(_squad)
		else:active.invalidate()
		active.reposition_standing(_squad))
	advanced.add_child(_shuffle)
	advanced.add_child(HSeparator.new())
