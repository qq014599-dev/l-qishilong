extends Node
## Presentation-only adapter. Reuses the live controls and all their signal bindings.
const PAGES:=[
	[&"weather","天气与天空","Ctrl+F6"],
	[&"flight","飞行与滞空","Ctrl+F5"],
	[&"general","角色与骑乘","P"], [ &"scene","场景与城堡","Ctrl+0"],
	[&"npc","士兵与战斗","Ctrl+F2"], [ &"lava","喷火效果","Ctrl+F1"],
	[&"camera","过肩相机",""], [ &"neck","龙头与低头姿态",""],
	[&"battlefield_environment","战场氛围","Ctrl+F3"], [ &"reference_forest","树林与光效","Ctrl+F4"],
]
var active:StringName=&"general"
var pages:Dictionary={}
var buttons:Dictionary={}
var search:LineEdit
var empty:Label
var _panel:CanvasLayer
var _title:Label
var _ready_ui:=false
var _last_section:StringName=&""
var _scrolls:Dictionary={}
var _category:OptionButton
var _mouse_filters:Dictionary={}
var _folds:Dictionary={}
var _searching:=false
var _editing_controller:CharacterBody3D
var _editing_was_enabled:=true
func _ready() -> void:
	for i in 4:await get_tree().process_frame
	_setup()
func _setup() -> void:
	_panel=get_parent().get_node("RuntimeTuning")
	_panel.layer=100
	var column:VBoxContainer=_panel._scroll.get_child(0)
	var original:=column.get_children()
	var panel:PanelContainer=_panel._panel
	panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left=-500;panel.offset_top=12;panel.offset_right=-12;panel.offset_bottom=-12
	var style:=StyleBoxFlat.new()
	style.bg_color=Color(0.045,0.065,0.09,0.97)
	style.border_color=Color(0.22,0.3,0.39)
	style.set_border_width_all(1);style.set_corner_radius_all(12)
	panel.add_theme_stylebox_override("panel",style)
	var margin:MarginContainer=panel.get_child(0)
	# Keep the original ScrollContainer object: addons retain direct references.
	margin.remove_child(_panel._scroll)
	var shell:=VBoxContainer.new();shell.add_theme_constant_override("separation",14);margin.add_child(shell)
	var header:=HBoxContainer.new();shell.add_child(header)
	var brand:=Label.new();brand.text="DEBUG";brand.add_theme_font_size_override("font_size",20);brand.size_flags_horizontal=Control.SIZE_EXPAND_FILL;header.add_child(brand)
	var hint:=Button.new();hint.text="Tab：鼠标 / 游戏";hint.pressed.connect(toggle_mouse);header.add_child(hint)
	var close:=Button.new();close.text="关闭 ×";close.pressed.connect(_panel._toggle_panel);header.add_child(close)
	shell.add_child(HSeparator.new())
	var body:=HBoxContainer.new();body.add_theme_constant_override("separation",22);body.size_flags_vertical=Control.SIZE_EXPAND_FILL;shell.add_child(body)
	var sidebar:=VBoxContainer.new();sidebar.hide();body.add_child(sidebar)
	var group:=ButtonGroup.new()
	for entry in PAGES:
		var button:=Button.new();button.text=entry[1]+("\n"+entry[2] if not entry[2].is_empty() else "")
		button.alignment=HORIZONTAL_ALIGNMENT_LEFT;button.custom_minimum_size.y=46;button.toggle_mode=true;button.button_group=group
		button.add_theme_font_size_override("font_size",16)
		var selected:=StyleBoxFlat.new();selected.bg_color=Color(0.09,0.27,0.34);selected.set_corner_radius_all(6);selected.content_margin_left=12
		button.add_theme_stylebox_override("pressed",selected)
		button.pressed.connect(select_page.bind(entry[0]));sidebar.add_child(button);buttons[entry[0]]=button
	var content:=VBoxContainer.new();content.size_flags_horizontal=Control.SIZE_EXPAND_FILL;content.add_theme_constant_override("separation",12);body.add_child(content)
	_category=OptionButton.new();_category.custom_minimum_size.y=38
	for entry in PAGES:_category.add_item(entry[1]+("  ·  "+entry[2] if not entry[2].is_empty() else ""))
	_category.item_selected.connect(func(index:int):select_page(PAGES[index][0]));content.add_child(_category)
	_title=Label.new();_title.hide();content.add_child(_title)
	search=LineEdit.new();search.placeholder_text="搜索本类参数…";search.clear_button_enabled=true;search.text_changed.connect(_filter);content.add_child(search)
	empty=Label.new();empty.text="未找到匹配参数，请更换关键词或清空搜索。";empty.modulate=Color(0.72,0.8,0.88);empty.hide();content.add_child(empty)
	content.add_child(_panel._scroll)
	column.custom_minimum_size.x=0;column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for entry in PAGES:
		var page:=VBoxContainer.new();page.add_theme_constant_override("separation",10);column.add_child(page);pages[entry[0]]=page
	var section:StringName=&"general"
	var row_keys:Dictionary={}
	for key in _panel._spin_boxes:row_keys[_panel._spin_boxes[key].get_parent()]=String(key)
	var atmosphere=get_parent().get_node("BattlefieldAtmosphereDebug")
	var forest=get_parent().get_node("ReferenceForestDebug")
	var reference=get_parent().get_node("ReferenceFireDebug")
	var weather := get_parent().get_node_or_null("Weather")
	var lava_description:=false
	for control in original:
		if control==_panel._scene_heading:section=&"scene"
		elif control==_panel._npc_heading:section=&"npc"
		elif control==_panel._lava_heading:section=&"lava";lava_description=true
		elif control==atmosphere._heading:section=&"battlefield_environment"
		elif control==forest._heading:section=&"reference_forest"
		var destination:=section
		if weather != null and control == weather.controls:destination = &"weather"
		var air=get_parent().get_node_or_null("FlightCombatDebug")
		if air!=null and control==air._group:destination=&"flight"
		var key:String=row_keys.get(control,"")
		if key.begins_with("lava_cam_"):destination=&"camera"
		elif key.begins_with("lava_aim_") or key.begins_with("lava_mouth_"):destination=&"neck"
		elif not key.is_empty() and not key.begins_with("lava_"):destination=&"general"
		if control==reference._mode_control.get_parent():destination=&"lava"
		if control==_panel._lava_heading:destination=&"lava"
		elif lava_description and control is Label:destination=&"lava";lava_description=false
		if control is Label and control.text=="P / Ctrl+F1：关闭面板    修改后立即生效":control.text="使用左侧分类导航，修改数值即时生效。"
		if control==_panel._status_label:destination=&"general"
		if control is HBoxContainer and control.get_child_count()>0 and control.get_child(0) is Button and control.get_child(0).text=="恢复推荐值":destination=&"general"
		if control is VBoxContainer and control.get_child_count()>0 and control.get_child(0) is CheckBox and "滚轮控制低头" in control.get_child(0).text:destination=&"neck"
		if control is HSeparator:control.hide();continue
		var wrapper:=VBoxContainer.new();wrapper.add_theme_constant_override("separation",6);pages[destination].add_child(wrapper)
		control.reparent(wrapper)
		if control is VBoxContainer and control.get_child_count()>5:
			var fold:=Button.new();fold.text="▾  "+_group_name(control,destination);fold.alignment=HORIZONTAL_ALIGNMENT_LEFT
			fold.toggle_mode=true;fold.button_pressed=true;fold.custom_minimum_size.y=38
			wrapper.add_child(fold);wrapper.move_child(fold,0)
			fold.toggled.connect(func(value:bool):control.visible=value;fold.text=("▾  " if value else "▸  ")+_group_name(control,destination))
			_folds[wrapper]={"body":control,"button":fold,"saved":true}
		_normalize(control)
	_ready_ui=true
	get_viewport().gui_focus_changed.connect(func(_control:Control):_update_edit_lock())
	select_page(&"general")
func _group_name(control:Control,destination:StringName) -> String:
	if destination==&"flight":return "飞行与滞空参数"
	if destination==&"lava":return "选择火焰方案与效果参数"
	if destination==&"neck":return "滚轮低头与颈部姿态"
	if destination==&"scene":return "可破坏城堡"
	if destination==&"npc":return "士兵战斗参数"
	return "更多参数"
func _normalize(node:Node) -> void:
	if node is HBoxContainer:
		for child in node.get_children():
			if child is Label:
				child.custom_minimum_size.x=0;child.size_flags_horizontal=Control.SIZE_EXPAND_FILL
				child.add_theme_font_size_override("font_size",16)
			elif child is SpinBox or child is ColorPickerButton:
				child.custom_minimum_size.x=150;child.size_flags_horizontal=0
	if node is Label:
		node.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	for child in node.get_children():_normalize(child)
func select_page(key:StringName) -> void:
	if not _ready_ui or not pages.has(key):return
	if active==&"camera" and key!=&"camera":_panel._dragon.aim_camera.set_preview(false)
	_scrolls[active]=_panel._scroll.scroll_vertical
	active=key
	_panel._debug_section=key
	_last_section=key
	search.set_text("")
	for index in PAGES.size():
		if PAGES[index][0]==key:_category.select(index)
	for entry in PAGES:
		pages[entry[0]].visible=entry[0]==key
		buttons[entry[0]].set_pressed_no_signal(entry[0]==key)
		if entry[0]==key:_title.text=entry[1]
	_filter("")
	_panel._scroll.set_deferred("scroll_vertical",int(_scrolls.get(key,0)))
func _text(node:Node) -> String:
	var result:=""
	if node is Label or node is Button:result=node.text
	for child in node.get_children():result+=" "+_text(child)
	return result
func _filter(query:String) -> void:
	if not pages.has(active):return
	var searching:=not query.strip_edges().is_empty()
	if searching and not _searching:
		for fold in _folds.values():fold.saved=fold.button.button_pressed
	elif not searching and _searching:
		for fold in _folds.values():
			fold.button.set_pressed_no_signal(fold.saved);fold.body.visible=fold.saved
	_searching=searching
	var matches:=0
	for wrapper in pages[active].get_children():
		wrapper.visible=query.strip_edges().is_empty() or _text(wrapper).containsn(query.strip_edges())
		if wrapper.visible:matches+=1
		if searching and wrapper.visible and _folds.has(wrapper):
			_folds[wrapper].body.show();_folds[wrapper].button.set_pressed_no_signal(true)
	empty.visible=matches==0
	if not query.is_empty():_panel._scroll.scroll_vertical=0
func toggle_mouse() -> void:
	var gameplay:=Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED
	var owner:=get_viewport().gui_get_focus_owner()
	if owner!=null:owner.release_focus()
	release_edit_lock()
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if gameplay else Input.MOUSE_MODE_VISIBLE
	if gameplay:_panel._dragon.aim_camera.set_preview(false)
	_mouse_access(_panel._panel,gameplay)
func _mouse_access(node:Node,gameplay:bool) -> void:
	if node is Control:
		if gameplay:
			if not _mouse_filters.has(node):_mouse_filters[node]=node.mouse_filter
			node.mouse_filter=Control.MOUSE_FILTER_IGNORE
		elif _mouse_filters.has(node):node.mouse_filter=_mouse_filters[node]
	for child in node.get_children():_mouse_access(child,gameplay)
func _input(event:InputEvent) -> void:
	if _ready_ui:_update_edit_lock()
	if _ready_ui and _panel._panel.visible and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_TAB:
		toggle_mouse();get_viewport().set_input_as_handled()
func _process(_delta:float) -> void:
	if not _ready_ui:return
	_update_edit_lock()
	if _panel._panel.visible and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE and not _mouse_filters.is_empty():_mouse_access(_panel._panel,false);_mouse_filters.clear()
	if _panel._debug_section!=_last_section and pages.has(_panel._debug_section):select_page(_panel._debug_section)
func _update_edit_lock() -> void:
	var owner:=get_viewport().gui_get_focus_owner()
	var typing:bool=_panel._panel.visible and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE and (owner is LineEdit or owner is TextEdit)
	if not typing:
		release_edit_lock();return
	if _editing_controller==null:
		_editing_controller=_panel._active_controller
		_editing_was_enabled=_panel._is_controller_enabled(_editing_controller)
		if _editing_controller==_panel._dragon:_panel._dragon.set_tuning_paused(true)
		else:_editing_controller.set_control_enabled(false)
func release_edit_lock(restore:bool=true) -> void:
	if not is_instance_valid(_editing_controller):_editing_controller=null;return
	if restore:
		if _editing_controller==_panel._dragon:_panel._dragon.set_tuning_paused(false)
		else:_editing_controller.set_control_enabled(_editing_was_enabled)
	_editing_controller=null
