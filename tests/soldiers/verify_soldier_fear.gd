extends SceneTree
var failures := 0
func _init() -> void:
	call_deferred("_run")
func check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		push_error("SOLDIER_FEAR: "+message)
func _run() -> void:
	var world := (load("res://game/world/main.tscn") as PackedScene).instantiate()
	world.get_node("Dragon").set_script(load("res://tests/support/verify_lava_input_driver.gd"))
	root.add_child(world)
	for frame in 40:
		await physics_frame
	if not world.has_node("SoldierFearDebug"):
		check(false,"soldiers need the new irregular fear encirclement behavior")
		world.queue_free()
		await process_frame
		quit(1)
		return
	var debug = world.get_node("SoldierFearDebug")
	var fear = debug.behavior
	var squad = world.get_node("NPCSquad")
	var dragon = world.get_node("Dragon")
	dragon.set_physics_process(false)
	squad.set_physics_process(false)
	debug.set_mode(1)
	check(squad.formation_behavior==fear,"fear layout must still be selectable")
	for count in [10,100,500]:
		squad.configure(true,count)
		var sectors := {}
		var low := INF
		var high := 0.0
		for i in count:
			var p: Vector3 = squad.bodies[i].global_position-dragon.global_position
			p.y = 0
			var distance := p.length()
			low = minf(low,distance)
			high = maxf(high,distance)
			sectors[posmod(floori(atan2(p.x,p.z)/TAU*12.0),12)] = true
		check(sectors.size()>=(6 if count==10 else 10),"soldiers must surround the dragon, not occupy rectangular blocks")
		check(high-low>3.0,"encirclement must have irregular depth instead of a thin exact circle")
		check(low>=fear.get_keep_radius(squad)-0.1,"new formation must leave a safe central space")
		print("FEAR_LAYOUT count=%d sectors=%d radii=%.1f..%.1f" % [count,sectors.size(),low,high])
	var idle_start: Vector3 = squad.bodies[10].global_position
	for frame in 180:
		squad._physics_process(1.0/60.0)
	check(squad.bodies[10].global_position.distance_to(idle_start)<0.8,"safe soldiers must hold their place instead of mechanically orbiting")
	if not fear.has_method("get_breath_avoidance"):
		check(false,"fear behavior needs a 3D breath danger volume")
	else:
		var nozzle := Transform3D(Basis.IDENTITY,Vector3(0,1,0))
		var escape: Vector3 = fear.get_breath_avoidance(Vector3(0,0.675,-12),nozzle,0.4)
		check(absf(escape.x)>0.8 and absf(escape.z)<0.2,"soldier in the breath path should dodge sideways")
		check(fear.get_breath_avoidance(Vector3(20,0.675,-12),nozzle,0.4)==Vector3.ZERO,"soldier outside cone must not panic at empty space")
		check(fear.get_breath_avoidance(Vector3(0,0.675,5),nozzle,0.4)==Vector3.ZERO,"soldier behind the nozzle must not count as in its forward cone")
		nozzle.origin.y = 20
		check(fear.get_breath_avoidance(Vector3(0,0.675,-12),nozzle,0.4)==Vector3.ZERO,"fire aimed high overhead must not cause ground units to dodge its path")
		nozzle = Transform3D(Basis(Vector3.RIGHT,Vector3(0,0,-1),Vector3.UP),Vector3(0,10,0))
		check(fear.get_breath_avoidance(Vector3(0,0.675,0),nozzle,0.4).length()>0.8,"soldier directly under vertical fire must have a horizontal escape direction")
	# A soldier within the personal space should back away, capped to human speed.
	squad.configure(true,10)
	world.get_node("Player").walk_speed = 4.5
	var center: Vector3 = dragon.global_position
	var keep: float = fear.get_keep_radius(squad)
	squad.bodies[0].global_position = center+Vector3(keep-3.0,0.575,0)
	var before: Vector3 = squad.bodies[0].global_position
	for frame in 60:
		squad._physics_process(1.0/60.0)
	var after: Vector3 = squad.bodies[0].global_position
	check(Vector2(after.x-center.x,after.z-center.z).length()>Vector2(before.x-center.x,before.z-center.z).length()+0.8,"approached soldier must retreat from the dragon")
	check(Vector2(after.x-before.x,after.z-before.z).length()<=4.51,"fear cannot exceed the player's walk speed")
	var face: Vector3 = -squad.bodies[0].global_basis.z
	var toward: Vector3 = center-after
	toward.y = 0
	check(face.dot(toward.normalized())>0.8,"retreating soldier should keep facing the dragon")
	squad.configure(true,10)
	squad.bodies[0].global_position = dragon.global_position+Vector3(keep+0.5,0.575,0)
	for frame in 180:
		dragon.global_position.x += 2.0/60.0
		squad._physics_process(1.0/60.0)
	var relative: Vector3 = squad.bodies[0].global_position-dragon.global_position
	check(Vector2(relative.x,relative.z).length()>=keep-0.7,"soldier should preserve personal space as the dragon advances at walking pace")
	# Zero speed and a real fallen rigid body must not get moved by formation AI.
	world.get_node("Player").walk_speed = 0.0
	before = squad.bodies[0].global_position
	squad._physics_process(0.1)
	check(squad.bodies[0].global_position.distance_to(before)<0.01,"zero walk speed must stop AI movement")
	squad._knocked[1] = 0.0
	squad.bodies[1].freeze = false
	squad.bodies[1].linear_velocity = Vector3(2,4,0)
	squad._physics_process(1.0/60.0)
	check(not squad.bodies[1].freeze and squad._knocked.has(1),"new AI must leave knocked/burning units to physics")
	debug.set_mode(0)
	check(squad.formation_behavior==null,"original formation must remain selectable")
	debug.set_mode(1)
	squad.configure(false,500)
	check(squad.get_active_count()==0,"hiding soldiers must keep original collision/visibility behavior")
	squad.configure(true,500)
	check(squad.get_active_count()==500,"rebuilding the full crowd must retain the fear behavior")
	print("SOLDIER_FEAR failures=%d" % failures)
	world.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
