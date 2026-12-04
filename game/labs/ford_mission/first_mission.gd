extends "res://game/labs/ford_counterplay/routes_ford.gd"
const MissionRules = preload("res://game/labs/ford_mission/mission_rules.gd")
const MissionHUD = preload("res://game/labs/ford_mission/battlefront_hud.gd")

func _ready() -> void:
	super._ready()
	var layer := mission_ui.get_parent()
	mission_ui.free()
	mission_ui = MissionHUD.new()
	layer.add_child(mission_ui)
	mission_ui.game = self
	mission_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mission_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	refresh(1.0/60.0)

func restart() -> void:
	super.restart()
	sim = MissionRules.new()
	strategy.sync_bodies(squad)
	redraw_pool = true
	if wyvern.is_inside_tree():
		refresh(1.0/60.0)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode if event.physical_keycode!=0 else event.keycode
		if is_instance_valid(mission_ui) and sim is MissionRules and ((sim.stage==3 and key==KEY_ENTER) or (started and key==KEY_R)):
			restart()
			begin()
			get_viewport().set_input_as_handled()
			return
	super._input(event)
