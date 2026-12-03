extends Node3D
## Shoulder camera and screen-center reticle belong to the held-breath state.
## Camera offsets are base-dragon metres, orientation offsets are degrees.

var dragon: CharacterBody3D
var lava: Node3D
var camera: Camera3D
var crosshair: Control
var preview := false
var _aiming := false
var _layer: CanvasLayer
var _target := Vector3.ZERO
var _ground_pullback := 0.0

class Reticle extends Control:
	func _draw() -> void:
		var center := size * 0.5
		for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(center + direction * 5.0, center + direction * 13.0, Color(0,0,0,0.8), 4.0, true)
			draw_line(center + direction * 5.0, center + direction * 13.0, Color(1,0.93,0.76), 2.0, true)
		draw_circle(center, 2.0, Color(1,0.93,0.76))

func _ready() -> void:
	process_priority = 150
	process_physics_priority = 150
	camera = Camera3D.new()
	camera.name = "ShoulderCamera"
	camera.near = 0.15
	camera.far = 16384.0
	add_child(camera)
	camera.top_level = true
	_layer = CanvasLayer.new()
	_layer.layer = 30
	add_child(_layer)
	crosshair = Reticle.new()
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(crosshair)
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	crosshair.resized.connect(crosshair.queue_redraw)
	crosshair.hide()

func set_aiming(value: bool) -> void:
	_aiming = value
	if not value:
		_ground_pullback = 0.0
		var wheel := dragon.get_parent().get_node_or_null("LowBreathDebug")
		if wheel != null:
			wheel.reset_wheel()
	dragon.view_button.disabled = value
	preview = not value and dragon.tuning_paused
	var air := dragon.get_parent().get_node_or_null("FlightCombatDebug")
	if value and air != null:air.begin_camera_aim()
	_update_camera()
	if value:
		var view := get_aim_view()
		_target = view.global_position - view.global_basis.z * 300.0
	if not _aiming and not preview and dragon.control_enabled:
		dragon.get_follow_camera().current = true
	crosshair.visible = _aiming

func set_preview(value: bool) -> void:
	preview = value
	_update_camera()
	if not preview and not _aiming and dragon.control_enabled:
		dragon.get_follow_camera().current = true

func _process(_delta: float) -> void:
	if _aiming or preview:
		get_aim_view().current = true
	crosshair.visible = _aiming and dragon.control_enabled and not dragon.tuning_paused

func _physics_process(delta: float) -> void:
	if not _aiming and not preview:
		return
	if _aiming and not dragon.flight_mode:
		var wheel := dragon.get_parent().get_node_or_null("LowBreathDebug")
		var fraction: float = wheel.get_zoom_fraction() if wheel != null else 0.0
		var distance := float(lava.settings[&"lava_cam_ground_back"]) * fraction
		_ground_pullback = lerpf(_ground_pullback, distance, 1.0 - exp(-8.0 * delta))
	else:
		_ground_pullback = 0.0
	_update_camera()
	var view := get_aim_view()
	var exclusions: Array[RID] = [dragon.get_rid()]
	var rider := dragon.get_parent().get_node_or_null("Player") as CollisionObject3D
	if rider != null:
		exclusions.append(rider.get_rid())
	var space := get_world_3d().direct_space_state
	# Keep the camera outside world geometry while excluding dragon/rider bodies.
	var anchor: Vector3 = dragon.global_position + Vector3.UP * float(lava.settings[&"lava_cam_y"]) * dragon.dragon_size_multiplier
	# The airborne follow camera keeps its own SpringArm collision handling.
	if view == camera:
		var collision := space.intersect_ray(PhysicsRayQueryParameters3D.create(anchor, camera.global_position, 1, exclusions))
		if not collision.is_empty():
			camera.global_position = collision.position + collision.normal * 0.35
	var center := get_viewport().get_visible_rect().size * 0.5
	var from := view.project_ray_origin(center)
	var to := from + view.project_ray_normal(center) * 300.0
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1, exclusions))
	_target = hit.position if not hit.is_empty() else to

func _update_camera() -> void:
	if not _aiming and not preview:
		return
	if get_aim_view() != camera:
		dragon.get_follow_camera().current = true
		return
	var settings: Dictionary = lava.settings
	var yaw_basis := Basis(Vector3.UP, dragon.camera_yaw)
	var offset := Vector3(settings[&"lava_cam_x"], settings[&"lava_cam_y"], settings[&"lava_cam_z"])
	var air := dragon.get_parent().get_node_or_null("FlightCombatDebug")
	if air != null:offset=air.camera_offset(offset)
	camera.global_position = dragon.global_position + yaw_basis * offset * dragon.dragon_size_multiplier
	var aim := yaw_basis * Basis(Vector3.RIGHT, dragon.camera_pitch)
	var adjustment := Basis.from_euler(Vector3(deg_to_rad(settings[&"lava_cam_pitch"]), deg_to_rad(settings[&"lava_cam_yaw"]), deg_to_rad(settings[&"lava_cam_roll"])))
	camera.global_basis = aim * adjustment
	if not dragon.flight_mode:
		# Sliding along the viewing axis widens the framing while preserving
		# the center reticle's ray in open space.
		var pullback: float = settings[&"lava_cam_ground_back"] if preview else _ground_pullback
		camera.global_position += camera.global_basis.z * pullback * dragon.dragon_size_multiplier
	camera.fov = settings[&"lava_cam_fov"]
	if air != null:camera.fov=air.camera_fov(camera.fov)
	camera.current = true
	if _target == Vector3.ZERO:
		_target = camera.global_position - camera.global_basis.z * 300.0

func get_target_point() -> Vector3:
	return _target

func get_aim_view() -> Camera3D:
	var air := dragon.get_parent().get_node_or_null("FlightCombatDebug")
	if air != null and air.uses_flight_camera():return dragon.get_follow_camera()
	return camera
