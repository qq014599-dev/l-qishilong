extends SceneTree
var failures:=0
func _init() -> void:call_deferred("run")
func check(ok:bool,message:String) -> void:
	if not ok:failures+=1;push_error("DEBUG_UI: "+message)
func run() -> void:
	if DisplayServer.get_name()=="headless":
		push_error("DEBUG_UI requires a graphical run to verify viewport size and mouse capture")
		quit(1);return
	var world=load("res://game/world/main.tscn").instantiate()
	world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"))
	root.add_child(world)
	for i in 50:await physics_frame
	var nav=world.get_node_or_null("DebugNavigation")
	check(nav!=null,"debug requires category navigation instead of one long list")
	if nav==null:quit(1);return
	var panel=world.get_node("RuntimeTuning")
	panel._open_debug_section(&"lava")
	await process_frame
	await process_frame
	print("DEBUG_UI view_width=", root.size.x, " dock_width=", panel._panel.size.x)
	check(panel._panel.size.x<root.size.x*0.42,"debug must leave most of the game view unobscured")
	check(nav.active==&"lava","F1 must select fire effects")
	nav.select_page(&"camera")
	check(panel._spin_boxes[&"lava_cam_x"].is_visible_in_tree(),"camera values belong on the camera page")
	check(not panel._spin_boxes[&"walk_speed"].is_visible_in_tree(),"other categories must be hidden")
	panel._spin_boxes[&"lava_cam_x"].value=0.3
	check(is_equal_approx(float(world.get_node("Dragon").lava_breath.settings[&"lava_cam_x"]),0.3),"existing live parameter callbacks must survive")
	panel._open_debug_section(&"npc")
	await process_frame
	check(nav.active==&"npc" and panel._npc_enabled.is_visible_in_tree(),"F2 opens soldiers")
	panel._debug_section=&"battlefield_environment"
	await process_frame
	check(nav.active==&"battlefield_environment","F3 environment shortcut selects its page")
	panel._debug_section=&"reference_forest"
	await process_frame
	check(nav.active==&"reference_forest","F4 forest shortcut selects its page")
	nav.select_page(&"lava")
	var fire = world.get_node("ReferenceFireDebug")
	check(fire._mode_control.item_count == 2 and fire.mode == fire.VIDEO,"only the two supported fire modes should be listed, with video as default")
	fire._mode_control.item_selected.emit(fire._mode_control.get_item_index(fire.VOLUME))
	check(fire._volume_controls.is_visible_in_tree() and not fire._video_controls.visible,"selecting volume must expose its own controls")
	check(not nav.pages.has(&"fluid") and not nav.pages.has(&"particles"),"retired lava pages should be removed")
	fire.set_mode(fire.VIDEO)
	nav.select_page(&"camera")
	nav.search.text="不存在的参数"
	nav.search.text_changed.emit(nav.search.text)
	await process_frame
	check(nav.empty.visible,"empty search gives feedback")
	nav.search.text="相机 X"
	nav.search.text_changed.emit(nav.search.text)
	await process_frame
	check(not nav.empty.visible,"search locates matching fields")
	nav.select_page(&"neck")
	for fold in nav._folds.values():
		if fold.body.get_parent().get_parent()==nav.pages[&"neck"]:
			fold.button.button_pressed=false
			nav.search.text="低头";nav.search.text_changed.emit("低头")
			check(fold.body.visible,"search must reveal matches inside a collapsed group")
			nav.search.text="";nav.search.text_changed.emit("")
			check(not fold.body.visible,"clearing search restores prior collapse state")
	nav.select_page(&"scene")
	check(nav.search.text.is_empty(),"switching category clears prior filtering")
	check(world.get_node("DestructibleCastle")._stats.is_visible_in_tree(),"castle controls remain in scene category")
	panel._toggle_panel()
	check(not panel._panel.visible,"panel close still works")
	world.get_node("CharacterDragonFlow")._complete_mount()
	panel._open_debug_section(&"lava")
	var dragon=world.get_node("Dragon")
	check(dragon.control_enabled and not dragon.tuning_paused,"opening debug must keep mounted gameplay enabled")
	nav.toggle_mouse()
	check(panel._panel.visible and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED,"Tab must restore game mouse capture without closing debug")
	var before:Vector3=dragon.global_position
	var move:=InputEventKey.new();move.keycode=KEY_W;move.physical_keycode=KEY_W;move.pressed=true;Input.parse_input_event(move)
	for i in 30:await physics_frame
	move.pressed=false;Input.parse_input_event(move)
	check(dragon.global_position.distance_to(before)>0.3,"W movement must continue while the debug dock stays open")
	var click:=InputEventMouseButton.new();click.button_index=MOUSE_BUTTON_RIGHT;click.pressed=true
	dragon._unhandled_input(click)
	for i in 80:await physics_frame
	check(dragon.lava_held and fire.jet.get_jet_count()>0,"dragon can continuously breathe with debug visible")
	click.pressed=false;dragon._unhandled_input(click)
	nav.toggle_mouse()
	check(Input.mouse_mode==Input.MOUSE_MODE_VISIBLE and panel._panel.visible,"Tab must return to editing with debug still visible")
	nav.search.grab_focus()
	await process_frame
	check(dragon.tuning_paused,"typing in a debug text field must block gameplay keys")
	check(not paused,"editing must not pause the world")
	before=dragon.global_position
	move.pressed=true;Input.parse_input_event(move)
	for i in 15:await physics_frame
	move.pressed=false;Input.parse_input_event(move)
	check(dragon.global_position.distance_to(before)<0.01,"typing W in search must not move the dragon")
	nav.toggle_mouse()
	check(not dragon.tuning_paused,"returning to gameplay releases the edit input guard")
	dragon.aim_camera.set_preview(true)
	panel.set_active_controller(world.get_node("Player"))
	check(not dragon.aim_camera.preview,"changing controller clears shoulder preview")
	print("DEBUG_UI failures=",failures)
	world.queue_free();await process_frame;quit(1 if failures else 0)
