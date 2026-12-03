extends SceneTree

var failures := 0

func _init() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("REFERENCE_FIRE: " + message)

func _run() -> void:
	if not ResourceLoader.exists("res://game/combat/fire/reference_fire_jet.gd"):
		check(false, "independent reference jet is not implemented")
		quit(1)
		return
	var jet = load("res://game/combat/fire/reference_fire_jet.gd").new()
	root.add_child(jet)
	var settings: Dictionary = load("res://game/combat/fire/reference_fire_debug.gd").default_settings()
	settings[&"ref_light"] = 0.0
	var mouth := Transform3D(Basis.IDENTITY, Vector3(0, 3, 0))
	var exclude: Array[RID] = []
	jet.advance(0.05, false, mouth, Vector3.ZERO, settings, exclude)
	check(jet.particles.is_empty(), "idle emitter must not make fire")
	for frame in 20:
		jet.advance(1.0/60.0, true, mouth, Vector3.ZERO, settings, exclude)
	check(jet.get_jet_count() > 50, "held breath must continuously emit reference fire")
	var old: Dictionary = jet.particles[0]
	var before: Vector3 = old.position
	var moved_mouth := Transform3D(Basis(Vector3.UP, PI/2), Vector3(100, 3, 0))
	jet.advance(1.0/60.0, true, moved_mouth, Vector3.ZERO, settings, exclude)
	check(old.position.distance_to(before) < 3.0 and old.position.x < 10, "turning or moving the head must not drag existing fire")
	check(old.position.z < before.z, "old fire must retain its forward motion")
	check(not jet.get_damage_segments().is_empty(), "the rendered moving fire must expose swept hit segments")
	for frame in 150:
		jet.advance(1.0/60.0, true, mouth, Vector3.ZERO, settings, exclude)
	check(jet.particles.size() <= jet.CAPACITY, "held fire must keep a fixed particle bound")
	for frame in 300:
		jet.advance(1.0/60.0, false, mouth, Vector3.ZERO, settings, exclude)
	check(jet.particles.is_empty() and jet.smoke.particles.is_empty(), "released fire and smoke must finish naturally")
	# A real world collider must stop both visual packets and their hit segments.
	var wall := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(100,100,1)
	collision.shape = shape
	wall.add_child(collision)
	root.add_child(wall)
	wall.position = Vector3(0,3,-8)
	await physics_frame
	await physics_frame
	for frame in 80:
		jet.advance(1.0/60.0, true, mouth, Vector3.ZERO, settings, exclude)
		for segment in jet.get_damage_segments():
			check(segment.to.z >= -7.6, "fire damage must not pass through a blocking wall")
	check(jet.get_impact_count() > 0, "blocked jet must produce impact fire")
	jet.clear()
	check(jet.particles.is_empty() and jet.smoke.particles.is_empty() and jet.embers.particles.is_empty(), "switching off must clear all added layers")
	wall.queue_free()
	await physics_frame
	# All particles emitted during one long frame must occupy different forward
	# distances, otherwise the nozzle produces disconnected rings at low FPS.
	jet.advance(1.0/30.0,true,mouth,Vector3.ZERO,settings,exclude)
	var nearest := INF
	var farthest := -INF
	for p in jet.particles:
		nearest = minf(nearest,-float(p.position.z))
		farthest = maxf(farthest,-float(p.position.z))
	check(farthest-nearest>0.8,"subframe emission must form a continuous stream at 30 FPS")
	jet.clear()
	var many_sources: Array[Vector3] = []
	for i in 500:
		many_sources.append(Vector3(i%25,1,float(i/25)))
	for frame in 240:
		jet.advance(1.0/60.0,false,mouth,Vector3.ZERO,settings,exclude)
		jet.emit_burning(1.0/60.0,many_sources,settings)
	check(jet.particles.size()<=jet.BURN_LIMIT,"500 burning soldiers must share a bounded fire budget")
	check(jet.smoke.particles.size()<=jet.smoke.CAPACITY and jet.embers.particles.size()<=jet.embers.CAPACITY,"secondary effects must stay bounded under mass ignition")
	print("REFERENCE_FIRE failures=%d" % failures)
	jet.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
