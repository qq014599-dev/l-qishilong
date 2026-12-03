extends SceneTree

var failures := 0

func _init() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FLAME_VERIFY: " + message)

func _run() -> void:
	if not ResourceLoader.exists("res://game/combat/fire/lava_flames.gd"):
		check(false, "lava needs a surface and surrounding flame particle layer")
		quit(1)
		return
	var lava = load("res://game/combat/fire/dragon_lava.gd").new()
	lava.reset_settings()
	var flames = load("res://game/combat/fire/lava_flames.gd").new()
	root.add_child(flames)
	for i in 20:
		flames.advance(1.0 / 60.0, lava)
	check(flames.get_particle_count() == 0, "no lava must produce no flames")
	lava.spawn_blob(Vector3(12, 8, -25), Vector3(0, 0, -10))
	lava.apply_setting(&"lava_flame_light",1.0)
	var blob: Dictionary = lava._blobs[0]
	for frame in 90:
		flames.advance(1.0 / 60.0, lava)
	check(flames.get_particle_count() > 30, "hot airborne lava must produce flame particles")
	check(flames.fire_light.light_energy > 0 and flames.fire_light.visible, "explicitly enabled fire light must illuminate while burning")
	if not flames.has_method("get_spark_count"):
		check(false, "enhanced fire needs a separate trailing ember layer")
		flames.queue_free()
		lava.free()
		await process_frame
		quit(1)
		return
	check(flames.get_spark_count() > 0, "burning lava must shed moving embers")
	check(flames.multimesh.instance_count == flames.CAPACITY and flames.multimesh.visible_instance_count == flames.get_particle_count(), "flames must render with one bounded instanced draw")
	var attached := 0
	var drifting := 0
	for particle in flames._particles:
		if particle.attached:
			attached += 1
		else:
			drifting += 1
	check(attached > 0 and drifting > 0, "need both surface fire and surrounding drifting tongues")
	# Attached fire follows the actual moving lava sample, not dragon/camera axes.
	var anchor_particle: Dictionary
	for particle in flames._particles:
		if particle.attached:
			anchor_particle = particle
			break
	if not anchor_particle.is_empty():
		var before: Vector3 = anchor_particle.position
		blob.position += Vector3(20, 0, 0)
		flames.advance(0.001, lava)
		check(anchor_particle.position.x - before.x > 19.9, "surface flame must follow a displaced lava sample")
	for frame in 600:
		flames.advance(1.0 / 60.0, lava)
	check(flames.get_particle_count() <= flames.CAPACITY, "long sprays must keep particle count bounded")
	lava.apply_setting(&"lava_flame_rate", 0.0)
	for frame in 120:
		flames.advance(1.0 / 60.0, lava)
	check(flames.get_particle_count() == 0, "zero emission must let existing fire expire")
	check(flames.get_spark_count() == 0, "zero emission must also let the ember layer finish")
	check(flames.fire_light.light_energy == 0, "expired fire must stop its light")
	lava.reset_settings()
	lava.apply_setting(&"lava_flame_light",1.0)
	blob.settled = true
	blob.cool = float(lava.settings[&"lava_cooling"])
	for frame in 60:
		flames.advance(1.0 / 60.0, lava)
	check(flames.get_particle_count() == 0, "fully cooled deposits must not emit fire")
	blob.cool = 0.0
	for frame in 30:
		flames.advance(1.0 / 60.0, lava)
	check(flames.get_particle_count() > 0, "fresh hot deposits must still burn")
	lava.apply_setting(&"lava_flame_enabled", 0.0)
	flames.advance(1.0 / 60.0, lava)
	check(flames.get_particle_count() == 0 and flames.multimesh.visible_instance_count == 0, "debug disable must immediately hide all flame particles")
	check(flames.get_spark_count() == 0, "fire disable must also clear embers")
	check(flames.fire_light.light_energy == 0, "disabled fire must stop its environment light")
	lava.reset_settings()
	lava.apply_setting(&"lava_flame_light",1.0)
	flames.advance(0.1, lava)
	flames.clear()
	check(flames.get_particle_count() == 0, "clear must remove all remaining fire")
	check(flames.fire_light.light_energy == 0 and not flames.fire_light.visible, "clear must remove enabled fire light too")
	# Fused surfaces can extend well beyond the radius of one simulation blob.
	# Fire must originate on the actual rendered surface instead of inside it.
	var surface: Array = []
	surface.resize(Mesh.ARRAY_MAX)
	surface[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(32, 12, -25)])
	surface[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP])
	surface[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2(1, 0)])
	lava.flame_surface = surface
	flames.advance(0.1, lava)
	check(flames.get_particle_count() > 0, "rendered molten surface must emit fire")
	for particle in flames._particles:
		check(particle.position.y >= 12.0, "flames must spawn outside the visible fused mesh")
	print("FLAME_VERIFY failures=%d attached=%d drifting=%d" % [failures, attached, drifting])
	flames.queue_free()
	lava.free()
	await process_frame
	quit(0 if failures == 0 else 1)
