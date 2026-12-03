extends SceneTree

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var flintscale := "--flintscale" in OS.get_cmdline_user_args()
	var scene := "res://game/world/flintscale_world.tscn" if flintscale else "res://game/world/main.tscn"
	var world: Node = load(scene).instantiate()
	root.add_child(world)
	await process_frame
	var workshop: CanvasLayer = world.get_node("DragonWorkshop")
	var profile := "res://artifacts/work/dragon/workshop_test_%d.cfg" % OS.get_process_id()
	workshop.profile_path = profile
	var original: Dictionary = workshop.applied.duplicate()
	var mouse_mode := Input.mouse_mode
	var world_mode := world.process_mode
	var overworld_player := world.get_node("Player") as Node3D
	_key(KEY_F7)
	await _frames()
	_check(world.process_mode == Node.PROCESS_MODE_DISABLED and is_instance_valid(workshop._screen),
		"F7 should enter the cave and suspend the overworld.")
	if not is_instance_valid(workshop._screen):
		quit(1)
		return
	await _verify_photo_poses(workshop)
	var preview: SubViewportContainer = workshop._preview
	var points: Dictionary = preview._points.duplicate()
	var baseline_nozzle: Vector3 = workshop.dragon.lava_breath.get_mouth_transform().origin
	var before_neck: float = points[&"neck"].distance_to(points[&"neck_root"])
	var before_tail: float = points[&"tail"].distance_to(points[&"tail_root"])
	workshop._sliders[&"neck"].value = 1.20
	workshop._sliders[&"tail"].value = 1.20
	await _frames()
	_check(preview._points[&"neck"].distance_to(points[&"neck_root"]) > before_neck * 1.18,
		"Neck bones should visibly extend during preview.")
	_check(preview._points[&"tail"].distance_to(points[&"tail_root"]) > before_tail * 1.18,
		"Tail bones should visibly extend during preview.")
	_check(workshop.applied == original, "Draft proportions should remain local to the preview.")
	_key(KEY_ESCAPE)
	_check(world.process_mode == world_mode and not is_instance_valid(workshop._screen) and Input.mouse_mode == mouse_mode,
		"Escape should resume play, restore input and discard the draft.")
	_check(workshop.applied == original, "Cancel should retain the applied values.")

	_key(KEY_F7)
	await _frames()
	preview = workshop._preview
	_select_pose(workshop._photo_pose_menu, 1)
	await _frames()
	var resting_span: float = preview._points[&"wings"].distance_to(preview._points[&"wing_root"])
	workshop._sliders[&"wings"].value = 1.20
	await _frames()
	_check(preview._points[&"wings"].distance_to(preview._points[&"wing_root"]) > resting_span * 1.18,
		"The wing should scale from the clavicle.")
	var head_landmark: Vector3 = preview._points[&"snout"]
	_check(preview._anchors.has(&"snout"), "Full view should expose the muzzle proportion handle.")
	if preview._anchors.has(&"snout"):
		_drag_handle(preview, &"snout")
		await _frames()
		_check(workshop._draft[&"snout"] > 1.05, "Dragging the muzzle handle should update its slider.")
		_check(preview._points[&"snout"].is_equal_approx(head_landmark),
			"Resizing the muzzle must keep its reference landmark fixed.")
	_select_pose(workshop._photo_pose_menu, 0)
	workshop._head_view.button_pressed = true
	await _frames()
	var sculpt: Control = preview._sculpt
	_check(sculpt.face_points.size() == 4 and sculpt.horn_guides.size() == 2,
		"Head close-up should expose four regions and two horn curves.")
	_check(not workshop._header.visible and not workshop._sidebar.visible and preview._anchors.is_empty(),
		"The sculpt view should hide headers, sliders and labeled handles.")
	_key(KEY_TAB)
	await _frames()
	_check(workshop._header.visible and workshop._sidebar.visible, "Tab should restore the full editing view.")
	workshop._head_view.button_pressed = true
	await _frames()
	var skeleton: Skeleton3D = preview._skeleton
	var face_bone := skeleton.find_bone("FaceBridge")
	var shared_bones: Array[int] = []
	for name in ["Head", "Jaw", "L-Nostril", "L-Eye", "Tongue", "HornL0"]:
		shared_bones.append(skeleton.find_bone(name))
	var sample := {"fixed": [], "face": Transform3D.IDENTITY}
	var sample_pose := func() -> void:
		sample.fixed = []
		for bone in shared_bones:
			sample.fixed.append(skeleton.get_bone_global_pose(bone))
		sample.face = skeleton.get_bone_global_pose(face_bone)
	skeleton.skeleton_updated.connect(sample_pose)
	skeleton.force_update_all_bone_transforms()
	await _frames()
	var fixed_before: Array = sample.fixed.duplicate()
	var face_before: Transform3D = sample.face
	var bridge: Vector2 = sculpt.face_points.get(&"FaceBridge", Vector2(750, 360))
	var crown: Vector2 = sculpt.face_points.get(&"FaceCrown", Vector2(760, 320))
	var jaw_before: Vector3 = sculpt._face_points_3d.get(&"FaceCheek", Vector3.ZERO)
	_press_mouse(bridge, true)
	_move_mouse(bridge, bridge + Vector2(18, -12), true)
	var planar: Vector3 = workshop._draft_features.get(&"FaceBridge", Vector3.ZERO)
	_move_mouse(bridge + Vector2(18, -12), bridge + Vector2(18, -21), true, true)
	_press_mouse(bridge + Vector2(18, -21), false)
	await _frames()
	_check(workshop._draft_features.has(&"FaceBridge"), "Dragging the nasal region should create a sculpt displacement.")
	var offset: Vector3 = workshop._draft_features.get(&"FaceBridge", Vector3.ZERO)
	var depth: Vector3 = sculpt._drag_frame.basis * sculpt._drag_direction
	_check((offset - planar).length() > 0.02 and depth.length_squared() > 0.0,
		"Shift-drag should resize the head region in depth.")
	var face_after: Transform3D = sample.face
	_check(face_after.origin.is_equal_approx(face_before.origin)
		and not face_after.basis.get_scale().is_equal_approx(face_before.basis.get_scale()),
		"Sculpting should scale skin about a fixed pivot.")
	for i in fixed_before.size():
		_check(sample.fixed[i].is_equal_approx(fixed_before[i]), "Head, jaw, mouth and accessory joints should stay fixed.")
	_check(Vector3(sculpt._face_points_3d.get(&"FaceCheek", Vector3.ZERO)).distance_to(jaw_before) < 0.08,
		"Dragging the nasal region should leave the jaw landmark anchored.")
	var horn: PackedVector2Array = sculpt.horn_guides.get(&"HornL", PackedVector2Array())
	if horn.size() >= 7:
		_press_mouse(horn[4], true)
		_press_mouse(horn[4], false)
		_check(sculpt._selected_horn != &"", "Clicking the horn should enter curve mode.")
		if sculpt._selected_horn != &"":
			var side: StringName = sculpt._selected_horn
			horn = sculpt.horn_guides[side]
			var start := horn[0]
			_press_mouse(start, true)
			var last := start
			for i in range(1, 8):
				var t := i / 7.0
				var at := start.lerp(horn[-1], t) + Vector2(65 * sin(t * PI), 25 * t + 13 * sin(TAU * t))
				_move_mouse(last, at, true)
				last = at
			var stroke: PackedVector2Array = sculpt._stroke
			var smoothed: PackedVector2Array = sculpt._smooth_path(stroke).get_baked_points()
			_check(smoothed.size() > stroke.size() and smoothed[0].is_equal_approx(start)
				and smoothed[-1].is_equal_approx(last), "The live horn stroke should be smooth and anchored to the horn root.")
			if "--capture" in OS.get_cmdline_user_args():
				var name := "flintscale" if flintscale else "embercrown"
				await _capture(name + "-horn-curve")
			_press_mouse(last, false)
			await _frames()
			_check(workshop._draft_features.has(side) and sculpt.horn_guides[side][-1].distance_to(horn[-1]) > 12.0,
				"The horn tip should follow the sketched curve.")
			_check(sculpt._stroke.is_empty() and sculpt.horn_guides[side][0].distance_to(start) < 0.5
				and sculpt.horn_guides[side][-1].distance_to(last) < 2.5,
				"Committing the stroke should keep the horn root fixed and place the tip on the drawn endpoint.")
			var finish := InputEventMouseButton.new()
			finish.button_index = MOUSE_BUTTON_RIGHT
			finish.pressed = true
			finish.position = crown
			root.push_input(finish, true)
			_check(sculpt._selected_horn == &"" and sculpt._stroke.is_empty(), "Right click should clear the horn guides.")
	_move_mouse(bridge, crown, false)
	workshop._sliders[&"skull"].value = 1.14
	workshop._sliders[&"neck"].value = 1.18
	workshop._sliders[&"tail"].value = 1.15
	await _frames()
	if "--capture" in OS.get_cmdline_user_args() and not flintscale:
		_select_pose(workshop._photo_pose_menu, 0)
		await _frames()
		var chin: Vector2 = sculpt.face_points.get(&"FaceChin", Vector2.ZERO)
		_move_mouse(chin, chin - Vector2(7, 2), false)
		await _frames()
		await _capture("embercrown-workshop-head")
		workshop._head_view.button_pressed = false
		await _frames()
		await _capture("embercrown-workshop")
		_select_pose(workshop._photo_pose_menu, 1)
		await _frames()
		await _capture("embercrown-workshop-wings")
	var chosen: Dictionary = workshop._draft.duplicate()
	var sculpted: Dictionary = workshop._draft_features.duplicate()
	workshop._apply()
	await _frames()
	var overworld_position := overworld_player.global_position
	_check(workshop._observing and workshop.applied == chosen and workshop._modifier.proportions == chosen,
		"Lock should enter the observation mode using the edited rig.")
	_check(preview._shape.proportions == chosen and not workshop._sidebar.visible and not preview._overlay.visible,
		"The cave should retain the edited dragon and hide the editing controls.")
	_check(preview._shape.features == sculpted and workshop._modifier.features == sculpted,
		"Lock should keep the same face and horns in the cave and overworld.")
	var knight: CharacterBody3D = preview._knight
	_check(knight.get_follow_camera().current and knight.get_world_3d() == preview._skeleton.get_world_3d(),
		"The inspection camera should follow a knight in the dragon's world.")
	for i in 15:
		await physics_frame
	var appendages: StaticBody3D = preview._appendages
	_check(appendages.collision_layer == 1 and appendages._tail.size() == 10 and appendages._wings.size() == 10,
		"Inspection should activate tail and wing collision volumes.")
	var tail: CollisionShape3D = appendages._tail[4]
	var panel: CollisionShape3D = appendages._wings[0].node
	_check(tail.position.length() > 5.0 and panel.shape.points.size() == 6,
		"Collision must follow the animated tail and build solid thin wing panels.")
	var space := knight.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var probe := SphereShape3D.new()
	probe.radius = 0.15
	query.shape = probe
	for volume in [tail, panel]:
		query.transform = Transform3D(Basis.IDENTITY, volume.global_position)
		var hits := space.intersect_shape(query)
		_check(hits.any(func(hit: Dictionary) -> bool: return hit.collider == appendages),
			"The physics world should report the wing and tail volumes as solid.")
	var walk_start := knight.position
	Input.action_press("move_forward")
	for i in 110:
		await physics_frame
	Input.action_release("move_forward")
	for i in 9:
		await physics_frame
	_check(knight.is_on_floor() and absf(knight.position.y) < 0.5 and knight.position.distance_to(walk_start) > 6.0,
		"The knight should walk toward the dragon on the cave floor (%s to %s, grounded=%s)."
		% [walk_start, knight.position, knight.is_on_floor()])
	if DisplayServer.get_name() != "headless":
		var pitch: float = knight.get_follow_camera().global_rotation.x
		var look := InputEventMouseMotion.new()
		look.relative = Vector2(0, -43)
		root.push_input(look, true)
		_check(absf(knight.get_follow_camera().global_rotation.x - pitch) > 0.05,
			"Mouse movement should rotate the walking camera.")
	if "--capture" in OS.get_cmdline_user_args() and not flintscale:
		var camera_rig := knight.get_node("CameraRig") as Node3D
		var pivot := camera_rig.get_node("CameraPivot") as Node3D
		var target := Vector3(-2, 8.1, -10) - knight.position
		var yaw := atan2(-target.x, -target.z)
		var pitch := atan2(target.y, Vector2(target.x, target.z).length())
		var aim := InputEventMouseMotion.new()
		aim.relative = Vector2(-angle_difference(camera_rig.rotation.y, yaw), pivot.rotation.x - pitch) / knight.mouse_sensitivity
		root.push_input(aim, true)
		await _frames()
		await _capture("embercrown-cave-observe")
	_key(KEY_F7)
	_check(not workshop._observing and workshop._preview == preview and not knight.visible,
		"F7 should reopen editing in the same chamber.")
	_key(KEY_ESCAPE)
	_check(workshop._observing and preview._knight == knight and knight.visible, "Canceling a re-edit should return to walking.")
	_key(KEY_ESCAPE)
	_check(overworld_player.global_position.is_equal_approx(overworld_position),
		"Leaving the cave should keep the overworld knight at the original position.")
	await _frames()
	_check(world.process_mode == world_mode and not is_instance_valid(workshop._screen),
		"Esc should return from inspection to the overworld.")
	_check(workshop.dragon.lava_breath.get_mouth_transform().origin.distance_to(baseline_nozzle) > 0.5,
		"The fire nozzle should follow a lengthened head and neck back in the overworld.")
	var config := ConfigFile.new()
	_check(config.load(profile) == OK, "Applying should persist a readable profile.")
	_check(workshop._load_profile() == chosen, "The startup profile loader should recover the edited values.")
	_check(workshop._load_features() == sculpted, "The startup profile loader should recover sculpt offsets and horn curves.")
	for key in chosen:
		_check(is_equal_approx(config.get_value("proportions", key, 0.0), chosen[key]), "The saved profile should contain %s." % key)
	DirAccess.remove_absolute(profile)
	print("DRAGON_WORKSHOP failures=", failures)
	world.queue_free()
	await process_frame
	quit(1 if failures else 0)


func _verify_photo_poses(workshop: CanvasLayer) -> void:
	var preview: SubViewportContainer = workshop._preview
	var menu: OptionButton = workshop._photo_pose_menu
	var animation: AnimationPlayer = preview._animation
	var map_animation: AnimationPlayer = workshop.dragon.animation_player
	var active_map_clip := map_animation.assigned_animation
	var shape_before: Dictionary = workshop._draft.duplicate()
	var features_before: Dictionary = workshop._draft_features.duplicate()
	var photo_button := workshop._sidebar.find_child("PhotoMode", true, false) as Button
	for index in menu.item_count:
		_select_pose(menu, index)
		await _frames()
		var sample := animation.current_animation_position
		_check(preview._photo_pose == index and animation.assigned_animation == preview.PHOTO_POSES[index][1],
			"The menu should select the correct cave animation.")
		_check(not animation.is_playing() and is_equal_approx(sample, preview.PHOTO_POSES[index][2]),
			"Each pose should freeze at the selected time.")
		photo_button.pressed.emit()
		await _frames()
		_check(not workshop._sidebar.visible and not workshop._header.visible and preview._anchors.is_empty(),
			"The photo view should hide the editor and its handles.")
		_check(is_equal_approx(sample, animation.current_animation_position), "The dragon should remain posed during a photo.")
		if "--capture-poses" in OS.get_cmdline_user_args():
			await _capture("flintscale-photo-%d" % index)
		if index == 1:
			var camera_position: Vector3 = preview._camera.position
			var at := preview.size * 0.5
			_press_mouse(at, true)
			_move_mouse(at, at + Vector2(35, 0), true)
			_press_mouse(at + Vector2(35, 0), false)
			var wheel := InputEventMouseButton.new()
			wheel.button_index = MOUSE_BUTTON_WHEEL_UP
			wheel.position = at
			wheel.pressed = true
			root.push_input(wheel, true)
			await _frames()
			_check(not preview._camera.position.is_equal_approx(camera_position) and preview._zoom < 1.0,
				"Orbit and wheel zoom should work with the photo controls hidden.")
			preview.focus_head(false)
		_key(KEY_ESCAPE)
		_check(workshop._sidebar.visible and preview._photo_pose == index, "Esc should restore editing with the same pose.")
	_select_pose(menu, 0)
	await _frames()
	_check(workshop._draft == shape_before and workshop._draft_features == features_before
		and map_animation.assigned_animation == active_map_clip,
		"Photo poses should leave the shape draft and overworld animation alone.")


func _select_pose(menu: OptionButton, index: int) -> void:
	menu.select(index)
	menu.item_selected.emit(index)


func _frames() -> void:
	for i in 5:
		await process_frame


func _press_mouse(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.position = at
	event.pressed = pressed
	root.push_input(event, true)


func _move_mouse(from: Vector2, to: Vector2, pressed: bool, depth: bool = false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = to
	event.relative = to - from
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.shift_pressed = depth
	root.push_input(event, true)


func _capture(name: String) -> void:
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png("res://artifacts/screenshots/%s.png" % name) == OK,
		"The workshop screenshot should be written.")


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event)


func _drag_handle(preview: SubViewportContainer, key: StringName) -> void:
	var point: Vector2 = preview.get_global_rect().position + preview._chips[key].get_rect().get_center()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.position = point
	press.pressed = true
	root.push_input(press, true)
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.relative = preview._drag_axis * 53.0
	motion.position = point + motion.relative
	root.push_input(motion, true)
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	release.button_mask = 0
	release.position = motion.position
	root.push_input(release, true)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("DRAGON_WORKSHOP " + message)
