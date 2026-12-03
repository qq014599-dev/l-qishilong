extends Node
## Optional draw budget for the video renderer, independent of the other mode.
var enabled:=true
var render_budget:=240
var original_jet:MultiMeshInstance3D
var fast_jet:MultiMeshInstance3D
var _reference:Node
var _ready_ui:=false
var _group:VBoxContainer
var _check:CheckBox
var _stats:Label
func _ready() -> void:
	for i in 5:await get_tree().process_frame
	_setup()
func _setup() -> void:
	_reference=get_parent().get_node("ReferenceFireDebug")
	original_jet=_reference.video_jet
	fast_jet=load("res://game/combat/fire/reference_fire_fast_jet.gd").new()
	fast_jet.name="OptimizedVideoReferenceJet"
	add_child(fast_jet)
	fast_jet.render_budget=render_budget
	_build_ui()
	_ready_ui=true
	set_enabled(true)
func set_enabled(value:bool) -> void:
	enabled=value
	if not _ready_ui:return
	var next:MultiMeshInstance3D=fast_jet if enabled else original_jet
	_reference.set_video_renderer(next)
	_check.set_pressed_no_signal(value)
func _process(_delta:float) -> void:
	if not _ready_ui:return
	_group.visible=_reference.mode==_reference.VIDEO
	if _group.is_visible_in_tree():
		_stats.text="物理采样 %d · 绘制火焰片 %d"%[_reference.jet.particles.size(),_reference.jet.multimesh.visible_instance_count]
func _exit_tree() -> void:
	if is_instance_valid(_reference) and is_instance_valid(original_jet):
		_reference.set_video_renderer(original_jet)
	if is_instance_valid(_group):_group.queue_free()
func _build_ui() -> void:
	_group=VBoxContainer.new()
	var parent:Node=_reference._mode_control.get_parent()
	parent.add_child(_group);parent.move_child(_group,_reference._mode_control.get_index()+1)
	_check=CheckBox.new();_check.text="视频火流性能优化";_check.button_pressed=true;_check.toggled.connect(set_enabled);_group.add_child(_check)
	var row:=HBoxContainer.new();_group.add_child(row)
	var label:=Label.new();label.text="火焰绘制预算";label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(label)
	var spin:=SpinBox.new();spin.min_value=96;spin.max_value=960;spin.step=24;spin.value=render_budget;spin.custom_minimum_size.x=150
	spin.value_changed.connect(func(value:float):render_budget=int(value);fast_jet.render_budget=render_budget);row.add_child(spin)
	var help:=Label.new();help.text="保留完整碰撞采样，预算越高，火焰细节越密。";help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;help.add_theme_font_size_override("font_size",14);_group.add_child(help)
	_stats=Label.new();_stats.add_theme_font_size_override("font_size",14);_group.add_child(_stats)
