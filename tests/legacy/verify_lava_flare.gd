extends SceneTree

var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FLARE_VERIFY: " + message)

func _init() -> void:
	var lava = load("res://game/combat/fire/dragon_lava.gd").new()
	lava.reset_settings()
	var defaults := {&"lava_cam_x": -0.1, &"lava_cam_y": 7.1, &"lava_cam_z": -1.0,
		&"lava_cam_pitch": -19.0, &"lava_cam_yaw": 5.0, &"lava_cam_roll": 2.0, &"lava_cam_fov": 90.0}
	for key in defaults:
		check(is_equal_approx(lava.settings[key], defaults[key]), "camera default mismatch: %s" % key)
	if not lava.has_method("build_surface_samples"):
		check(false, "distance-based expanding plume is missing")
		lava.free()
		quit(1)
		return
	# Render production samples into a real isosurface, then compare near/far
	# cross sections rather than just asserting the radius formula.
	for i in 25:
		lava._blobs.append({"position": Vector3(0,0,-i * 0.35), "radius": 0.4,
			"travel": i * 0.35, "age": 0.0, "cool": 0.0, "settled": false, "splash": false})
	var builder = load("res://game/combat/fire/lava_surface.gd").new()
	lava.apply_setting(&"lava_flare_angle", 20.0)
	var expanded: Array = builder.build(lava.build_surface_samples(), 0.3)
	var widths := measure(expanded[Mesh.ARRAY_VERTEX])
	check(widths.y > widths.x * 1.7, "far plume must be wider than the nozzle")
	lava.apply_setting(&"lava_flare_angle", 0.0)
	var straight: Array = builder.build(lava.build_surface_samples(), 0.3)
	var straight_width := measure(straight[Mesh.ARRAY_VERTEX])
	check(straight_width.y < straight_width.x * 1.4, "zero flare must restore a straight stream")
	check(widths.y > straight_width.y * 1.7, "debug flare angle must change rendered geometry")
	# Deposits and secondary splashes retain their own size.
	lava._blobs[10].settled = true
	lava._blobs[10].cool = 0.5
	lava.apply_setting(&"lava_flare_angle", 30.0)
	var samples30: Array = lava.build_surface_samples()
	lava.apply_setting(&"lava_flare_angle", 0.0)
	var samples0: Array = lava.build_surface_samples()
	check(is_equal_approx(samples30[10].radius, samples0[10].radius), "flare must not inflate resting lava")
	print("FLARE_VERIFY failures=%d near=%.2f far=%.2f" % [failures, widths.x, widths.y])
	lava.free()
	quit(0 if failures == 0 else 1)

func measure(vertices: PackedVector3Array) -> Vector2:
	var widths := Vector2.ZERO
	for vertex in vertices:
		if vertex.z < -0.1 and vertex.z > -1.1:
			widths.x = maxf(widths.x, absf(vertex.x))
		if vertex.z < -6.0 and vertex.z > -7.5:
			widths.y = maxf(widths.y, absf(vertex.x))
	return widths
