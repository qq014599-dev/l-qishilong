extends SceneTree
var failures:=0
func _init() -> void:
	call_deferred("run")
func check(ok:bool,message:String) -> void:
	if not ok:
		failures+=1
		push_error("CASTLE: "+message)
func run() -> void:
	var world=(load("res://game/world/main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	for i in 45: await physics_frame
	var castle=world.get_node_or_null("DestructibleCastle")
	check(castle!=null,"merged world needs a destructible castle assembled from supplied FBX")
	if castle==null:
		world.queue_free()
		await process_frame
		print("CASTLE failures=",failures)
		quit(1)
		return
	castle.set_physics_process(false)
	check(bool(castle.settings.get(&"fire_impact", false)),"instant fire impact must be enabled by default")
	# The wall/ray coordinates below use the authored model size.
	castle.set_size_multiplier(1.0)
	await physics_frame
	check(castle.pieces.size()>60,"castle must have individually destructible model chunks")
	var intact:int=castle.get_intact_count()
	# An untouched building must stay structurally stable.
	castle.resolve_supports()
	check(castle.get_intact_count()==intact,"intact building must not collapse by itself")
	var upper:=-1
	for i in castle.pieces.size():
		if not castle.pieces[i].ground and not castle.pieces[i].supports.is_empty():upper=i;break
	for support in castle.pieces[upper].supports:castle.break_piece(support,Vector3.DOWN)
	castle.resolve_supports()
	check(castle.pieces[upper].broken,"destroying supports must drop the supported upper block")
	castle.rebuild()
	var index:int=castle.find_ground_piece()
	var point:Vector3=castle.pieces[index].body.global_position
	castle.apply_blast(point,3.5,1000.0,Vector3(1,0,-1))
	castle.resolve_supports()
	check(castle.get_intact_count()<intact,"dragon impact must release real chunks")
	check(castle.get_dynamic_count()>0,"broken geometry must simulate physics")
	castle.rebuild()
	check(castle.get_intact_count()==intact and castle.get_dynamic_count()==0,"rebuild restores all pieces and clears debris")
	index=castle.find_ground_piece()
	point=castle.pieces[index].body.global_position
	castle.settings[&"fire_impact"]=false
	castle.apply_fire_segments(0.5,[{"from":point+Vector3(0,0,5),"to":point,"radius":1.5,"direction":Vector3.FORWARD}])
	check(castle.pieces[index].heat>0.0,"fire exposure must accumulate heat")
	check(not castle.pieces[index].broken,"disabling fire impact must restore gradual damage")
	for i in 6:castle._physics_process(1.0/60.0)
	check(not castle._burn_fx.particles.is_empty(),"heated building must emit its own burning effect")
	for i in 16:
		castle.apply_fire_segments(0.5,[{"from":point+Vector3(0,0,5),"to":point,"radius":1.5,"direction":Vector3.FORWARD}])
		castle.resolve_supports()
	check(castle.get_intact_count()<intact,"sustained fire must fracture the building")
	castle.rebuild()
	await physics_frame
	var start:Vector3=castle.global_position+Vector3(35,5,7)
	var end:Vector3=castle.global_position+Vector3(-35,5,7)
	var ray:Dictionary=castle.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(start,end,8))
	check(not ray.is_empty(),"assembled castle must provide real wall collision")
	var front_index:=-1
	for i in castle.pieces.size():
		if castle.pieces[i].body==ray.collider:front_index=i;break
	var segment:Dictionary={"from":start,"to":end,"radius":0.2,"direction":Vector3.LEFT}
	castle.settings[&"fire_impact"]=true
	castle.apply_fire_segments(1.0/60.0,[segment])
	var one_hit:float=castle.pieces[front_index].health
	check(castle.pieces[front_index].broken and one_hit<=0,"first fire contact must shatter the wall in one tick")
	check(castle.pieces[front_index].body.linear_velocity.dot(Vector3.LEFT)>0,"fire must throw the broken wall along the jet")
	var chips:=castle.get_node_or_null("StoneChips") as MultiMeshInstance3D
	check(chips!=null and chips.multimesh.visible_instance_count>=6,"fracture must spawn dense secondary stone chips")
	var shielded:=0
	for piece in castle.pieces:
		var bounds:AABB=castle.global_transform*piece.bounds
		if piece.body.global_position.x<castle.global_position.x-10 and bounds.has_point(Vector3(bounds.get_center().x,start.y,start.z)):
			check(piece.heat==0,"flame ray must not reach the opposite wall through an intact front wall")
			shielded+=1
	check(shielded>0,"opposite walls must remain shielded by the front wall")
	castle.rebuild()
	check(chips==null or chips.multimesh.visible_instance_count==0,"rebuild must clear secondary chips")
	await physics_frame
	castle.apply_fire_segments(1.0/60.0,[segment,segment,segment,segment])
	check(is_equal_approx(float(castle.pieces[front_index].health),one_hit),"multiple flame packets must damage a block once per frame")
	castle.rebuild()
	for i in castle.pieces.size():
		castle.break_piece(i,Vector3.UP)
	check(castle.get_dynamic_count()<=int(castle.settings[&"debris_limit"]),"active rigid debris must be bounded")
	check(chips==null or chips.multimesh.visible_instance_count<=384,"secondary debris must stay inside its render budget")
	castle.set_enabled(false)
	check(not castle.visible and castle.get_dynamic_count()==0,"disable hides and clears all debris")
	castle.set_enabled(true)
	check(castle.get_intact_count()==intact,"enable restores castle")
	# Real emitted fire packets must hit the building, rather than a fake damage call.
	castle.set_size_multiplier(3.0)
	await physics_frame
	castle.set_physics_process(true)
	var reference = world.get_node("ReferenceFireDebug")
	reference.set_physics_process(false)
	var mouth:=Transform3D(Basis(Vector3.UP,PI/2),castle.global_position+Vector3(54,15,21))
	var exclude:Array[RID]=[world.get_node("Dragon").get_rid()]
	for mode in [reference.VIDEO, reference.VOLUME]:
		reference.set_mode(mode)
		castle.rebuild()
		await physics_frame
		for i in 150:
			reference.jet.advance(1.0/60.0, true, mouth, Vector3.ZERO, reference.get_active_settings(), exclude)
			await physics_frame
		check(castle.get_intact_count()<intact,"both supported jets must destroy the front wall")
		check(not castle._burn_fx.particles.is_empty(),"real fire contact must leave visible building flames")
		print("CASTLE_FIRE mode=",mode," scale=3 broken=",intact-castle.get_intact_count())
	reference.jet.clear()
	castle.set_size_multiplier(1.0)
	castle.rebuild()
	castle.set_physics_process(false)
	var dragon=world.get_node("Dragon")
	dragon.set_physics_process(false)
	# Drive the real dragon capsule into the front wall, checking the sweep adapter.
	dragon.global_position=castle.global_position+Vector3(26,0.1,7)
	castle._previous=dragon.collision_shape.global_position
	castle._previous_speed=0.0
	castle._contact_cooldown=0.0
	for i in 70:
		dragon.velocity=Vector3(-12,0,0)
		dragon.move_and_slide()
		castle._detect_dragon(1.0/60.0)
		await physics_frame
	check(castle.get_intact_count()<intact,"actual dragon capsule must break the wall even when wall collision stops it")
	castle.rebuild()
	castle._previous=dragon.collision_shape.global_position
	castle._previous_speed=0.0
	castle._contact_cooldown=0.0
	for i in 10:castle._detect_dragon(1.0/60.0)
	check(castle.get_intact_count()==intact,"stationary contact must not damage walls")
	castle.settings[&"impact_damage"]=10.0
	dragon.global_position=castle.pieces[castle.find_ground_piece()].body.global_position-Vector3(0,7.2,0)
	castle._previous=dragon.collision_shape.global_position+Vector3(0.04,0,0)
	castle._previous_speed=2.4
	castle._contact_cooldown=0.0
	castle._detect_dragon(1.0/60.0)
	var lowest:=100.0
	for piece in castle.pieces:lowest=minf(lowest,float(piece.health))
	check(lowest>=75.9 and lowest<100,"one swept collision must damage each block only once")
	castle.rebuild()
	var low_index:int=castle.find_ground_piece()
	castle.break_piece(low_index,Vector3.ZERO)
	castle.pieces[low_index].body.global_position.y=0.9
	castle.pieces[low_index].body.rotation=Vector3.ZERO
	# Find a thin shard which can be above ground with its center below 1m.
	for i in castle.pieces.size():
		if castle._floor_center_height(i)<0.8:
			low_index=i
			castle.break_piece(i,Vector3.ZERO)
			castle.pieces[i].body.global_position.y=0.9
			castle._settle(i)
			break
	check(castle._retired.has(low_index),"retired debris with a low center must keep falling if its bottom is airborne")
	castle.rebuild()
	dragon.global_position=Vector3(0,0.1,0)
	castle.set_physics_process(true)
	for i in 40:await physics_frame
	for piece in castle.pieces:
		check(piece.body.transform.is_equal_approx(piece.home),"rebuilt rigid pieces must stay at their original transforms after physics updates")
	check(castle.get_intact_count()==intact,"rebuilt castle must remain stable")
	world.queue_free()
	await process_frame
	print("CASTLE failures=",failures)
	quit(1 if failures else 0)
