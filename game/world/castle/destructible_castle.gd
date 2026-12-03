extends Node3D
## Additive building combat: reads existing breath packets, never edits emitters.
const LAYER:=8
const GRID_CELL:=4.0
const LIBRARY:=preload("res://assets/destructible_castle/library.res")
const FIELDS:=[
	[&"castle_size","城堡大小倍率",0.25,4.0,0.25,1.0],
	[&"health","墙块耐久",20.0,500.0,10.0,100.0],
	[&"fire_damage","喷火伤害 / 秒",5.0,200.0,5.0,65.0],
	[&"burn_damage","着火后伤害 / 秒",0.0,100.0,2.0,16.0],
	[&"impact_speed","撞塌最低速度",0.5,20.0,0.5,2.0],
	[&"impact_damage","龙冲撞破坏强度",5.0,200.0,5.0,40.0],
	[&"debris_impulse","碎块飞散力度",0.0,20.0,0.5,5.0],
	[&"stone_chips","碎片密度（每块的小石片）",0.0,12.0,1.0,6.0],
	[&"debris_limit","同时模拟的碎块上限",16.0,200.0,8.0,96.0],
	[&"debris_life","碎块稳定时间 / 秒",2.0,30.0,1.0,10.0],
]
var settings:Dictionary={}
var pieces:Array[Dictionary]=[]
var enabled:=true
var _dragon:CharacterBody3D
var _panel:CanvasLayer
var _previous:=Vector3.ZERO
var _previous_speed:=0.0
var _contact_cooldown:=0.0
var _support_clock:=0.0
var _dynamic:Array[int]=[]
var _retired:Dictionary={}
var _stats:Label
var _burn_fx:MultiMeshInstance3D
var _chips: MultiMeshInstance3D
var _burn_settings:Dictionary
var _overlay_shader:Shader
var _exclude:Array[RID]=[]
var _rng:=RandomNumberGenerator.new()
var _built:=false
var update_ms:=0.0
var profile_stages:=Vector4.ZERO
var last_fire_candidates:=0
var _grid:Dictionary={}
var _world_bounds:Array[AABB]=[]
var _castle_bounds:=AABB()
var _index_transform:=Transform3D.IDENTITY
var _intact:=0
var _support_dirty:=false
var _batches:Array[MultiMeshInstance3D]=[]
var _batch_materials:Dictionary={}
var _size_multiplier:=1.0
var _size_spin:SpinBox
var _flak: Node3D
func _ready() -> void:
	process_physics_priority=240
	for field in FIELDS:settings[field[0]]=field[5]
	settings[&"fire_impact"] = true
	_chips = preload("res://game/world/castle/castle_stone_chips.gd").new()
	_chips.name = "StoneChips"
	add_child(_chips)
	_rng.seed=2481
	position=Vector3(-55,0,0)
	rotation.y=PI/2
	_overlay_shader=load("res://game/world/castle/shaders/castle_heat.gdshader")
	call_deferred("_setup")
func _setup() -> void:
	_dragon=get_parent().get_node("Dragon")
	_exclude.append(_dragon.get_rid())
	_panel=get_parent().get_node("RuntimeTuning")
	_previous=_dragon.collision_shape.global_position
	var modules:Dictionary=LIBRARY.get_meta("modules")
	for x in [-14.0,14.0]:
		for z in [-12.0,12.0]:_add_module(modules,"3",Vector3(x,0,z),0)
	_add_module(modules,"2",Vector3(0,0,12),0)
	for x in [-10.0,10.0]:_add_module(modules,"7",Vector3(x,0,12),0)
	for x in [-8.0,0.0,8.0]:_add_module(modules,"7",Vector3(x,0,-12),PI)
	for x in [-14.0,14.0]:
		for z in [-6.0,2.0]:_add_module(modules,"9",Vector3(x,0,z),PI/2 if x<0 else -PI/2)
	# A compact keep, with an ornate front and enclosed walls.
	for x in [-3.5,3.5]:
		_add_module(modules,"10",Vector3(x,0,-2),0)
		_add_module(modules,"7",Vector3(x,0,-10),PI)
	for x in [-7.0,7.0]:_add_module(modules,"7",Vector3(x,0,-6),PI/2)
	_flak = preload("res://game/world/castle/castle_flak.gd").new()
	_flak.name = "FlakTower"
	var mount := {"flak": [_flak.make_foundation()]}
	_add_module(mount, "flak", Vector3(0, 10.03, 12.5), 0.0)
	_flak.foundation = pieces.back()
	add_child(_flak)
	_build_supports()
	_build_spatial_index()
	_intact=pieces.size()
	_create_batches()
	_burn_fx=load("res://game/combat/fire/reference_fire_jet.gd").new()
	_burn_fx.name="CastleBurningOnly"
	add_child(_burn_fx)
	_burn_settings=load("res://game/combat/fire/reference_fire_debug.gd").default_settings()
	_burn_settings[&"ref_smoke_rate"]=35.0
	_burn_settings[&"ref_smoke_opacity"]=0.55
	_burn_settings[&"ref_spark_rate"]=15.0
	_burn_settings[&"ref_light"]=0.0
	_build_ui()
	_built=true
	print("CASTLE built ",pieces.size()," model chunks")
func _add_module(modules:Dictionary,id:String,offset:Vector3,yaw:float) -> void:
	var basis:=Basis(Vector3.UP,yaw)
	for chunk in modules[id]:
		var center:=Vector3(chunk.center[0],chunk.center[1],chunk.center[2])
		var size:=Vector3(chunk.size[0],chunk.size[1],chunk.size[2])
		var body:=RigidBody3D.new()
		body.name="CastlePiece_%03d"%pieces.size()
		body.freeze=true
		body.freeze_mode=RigidBody3D.FREEZE_MODE_STATIC
		body.collision_layer=1|LAYER
		body.collision_mask=1
		body.mass=clampf(size.x*size.y*size.z*2.0,2,30)
		body.linear_damp=0.65
		body.angular_damp=0.7
		body.continuous_cd=true
		body.transform=Transform3D(basis,offset+basis*center)
		var shape:=CollisionShape3D.new()
		var box:=BoxShape3D.new()
		box.size=size.max(Vector3.ONE*0.1)
		shape.shape=box
		body.add_child(shape)
		var visual:=MeshInstance3D.new()
		visual.mesh=chunk.mesh
		var overlay:=ShaderMaterial.new()
		overlay.shader=_overlay_shader
		body.add_child(visual)
		add_child(body)
		var bounds:=body.transform*AABB(-size*0.5,size)
		pieces.append({"body":body,"visual":visual,"overlay":overlay,"home":body.transform,"bounds":bounds,"supports":[],"ground":bounds.position.y<0.3,"health":settings[&"health"],"heat":0.0,"burn":0.0,"broken":false,"age":0.0})
		pieces.back()["base_home"]=body.transform
		pieces.back()["base_bounds"]=bounds
		pieces.back()["base_size"]=box.size
		pieces.back()["base_mass"]=body.mass
func _build_supports() -> void:
	for i in pieces.size():
		var upper:AABB=pieces[i].bounds
		if pieces[i].ground:continue
		for j in pieces.size():
			if i==j:continue
			var lower:AABB=pieces[j].bounds
			if lower.get_center().y>=upper.get_center().y-0.15:continue
			if absf(lower.end.y-upper.position.y)>0.25:continue
			var overlap_x:=minf(lower.end.x,upper.end.x)-maxf(lower.position.x,upper.position.x)
			var overlap_z:=minf(lower.end.z,upper.end.z)-maxf(lower.position.z,upper.position.z)
			if overlap_x>0.07 and overlap_z>0.07:pieces[i].supports.append(j)
		# Thin top ornaments may only connect sideways: attach to a nearby lower block.
		if pieces[i].supports.is_empty():
			var nearest:=-1
			var distance:=INF
			for j in pieces.size():
				var lower:AABB=pieces[j].bounds
				if lower.get_center().y>=upper.get_center().y-0.15:continue
				var d:=upper.get_center().distance_squared_to(lower.get_center())
				if d<distance:distance=d;nearest=j
			if nearest>=0:pieces[i].supports.append(nearest)
func get_intact_count() -> int:
	return _intact
func _build_spatial_index() -> void:
	_grid.clear();_world_bounds.clear()
	_index_transform=global_transform
	for i in pieces.size():
		var bounds:AABB=global_transform*pieces[i].bounds
		_world_bounds.append(bounds)
		_castle_bounds=bounds if i==0 else _castle_bounds.merge(bounds)
		var low:=Vector3i((bounds.position/GRID_CELL).floor())
		var high:=Vector3i((bounds.end/GRID_CELL).floor())
		for x in range(low.x,high.x+1):
			for y in range(low.y,high.y+1):
				for z in range(low.z,high.z+1):
					var cell:=Vector3i(x,y,z)
					if not _grid.has(cell):_grid[cell]=[]
					_grid[cell].append(i)
func _nearby(bounds:AABB,cache:Dictionary) -> Array:
	if not global_transform.is_equal_approx(_index_transform):_build_spatial_index()
	if _intact==0 or not _castle_bounds.grow(0.001).intersects(bounds):return []
	var low:=Vector3i((bounds.position/GRID_CELL).floor())
	var high:=Vector3i((bounds.end/GRID_CELL).floor())
	var key:Array=[low,high]
	if cache.has(key):return cache[key]
	var found:Dictionary={}
	for x in range(low.x,high.x+1):
		for y in range(low.y,high.y+1):
			for z in range(low.z,high.z+1):
				for index in _grid.get(Vector3i(x,y,z),[]):found[index]=true
	var result:=found.keys()
	cache[key]=result
	return result
func _create_batches() -> void:
	var groups:Dictionary={}
	for i in pieces.size():
		var mesh:Mesh=pieces[i].visual.mesh
		if not groups.has(mesh):groups[mesh]=[]
		groups[mesh].append(i)
	for mesh in groups:
		var batch:=MultiMeshInstance3D.new()
		var copy:Mesh=mesh.duplicate()
		for surface in copy.get_surface_count():
			var source:StandardMaterial3D=mesh.surface_get_material(surface)
			if not _batch_materials.has(source):
				var material:StandardMaterial3D=source.duplicate()
				material.vertex_color_use_as_albedo=true
				_batch_materials[source]=material
			copy.surface_set_material(surface,_batch_materials[source])
		batch.multimesh=MultiMesh.new()
		batch.multimesh.transform_format=MultiMesh.TRANSFORM_3D
		batch.multimesh.use_colors=true
		batch.multimesh.mesh=copy
		batch.multimesh.instance_count=groups[mesh].size()
		batch.custom_aabb=AABB(Vector3(-120,-30,-120),Vector3(240,180,240))
		add_child(batch);_batches.append(batch)
		for slot in groups[mesh].size():
			var piece:Dictionary=pieces[groups[mesh][slot]]
			piece["batch"]=batch;piece["slot"]=slot
			_batch_piece(piece)
func _batch_piece(piece:Dictionary) -> void:
	piece.batch.multimesh.set_instance_transform(piece.slot,piece.body.transform*piece.visual.transform)
	_set_batch_heat(piece)
	piece.visual.hide()
func _set_batch_heat(piece:Dictionary) -> void:
	var shade:float=1.0-float(piece.heat)*0.8
	piece.batch.multimesh.set_instance_color(piece.slot,Color(shade,shade,shade))
func _unbatch_piece(piece:Dictionary) -> void:
	piece.batch.multimesh.set_instance_transform(piece.slot,Transform3D(Basis(Vector3.ZERO,Vector3.ZERO,Vector3.ZERO),Vector3.ZERO))
	piece.visual.show()
	if piece.heat>0.0:
		piece.visual.material_overlay=piece.overlay
		piece.overlay.set_shader_parameter("heat",piece.heat)
func get_dynamic_count() -> int:return _dynamic.size()
func find_ground_piece() -> int:
	for i in pieces.size():
		if pieces[i].ground:return i
	return 0
func set_enabled(value:bool) -> void:
	enabled=value
	rebuild()
	visible=value
func set_size_multiplier(value:float) -> void:
	var amount:=clampf(value,0.25,4.0)
	settings[&"castle_size"]=amount
	if is_instance_valid(_size_spin):_size_spin.set_value_no_signal(amount)
	if is_equal_approx(amount,_size_multiplier):return
	_size_multiplier=amount
	# Bake uniform size into shape dimensions and layout, not the RigidBody basis.
	for piece in pieces:
		var home:Transform3D=piece.base_home
		home.origin*=amount
		piece.home=home
		piece.bounds=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*amount),Vector3.ZERO)*AABB(piece.base_bounds)
		piece.body.get_child(0).shape.size=Vector3(piece.base_size)*amount
		piece.body.mass=clampf(float(piece.base_mass)*pow(amount,3),0.25,240)
		piece.visual.scale=Vector3.ONE*amount
	rebuild()
	_build_spatial_index()
func rebuild() -> void:
	_dynamic.clear();_retired.clear()
	if is_instance_valid(_chips):_chips.clear()
	_intact=pieces.size();_support_dirty=false
	for piece in pieces:
		var body:RigidBody3D=piece.body
		body.freeze=true
		body.linear_velocity=Vector3.ZERO
		body.angular_velocity=Vector3.ZERO
		body.transform=piece.home
		body.collision_layer=(1|LAYER) if enabled else 0
		body.collision_mask=1 if enabled else 0
		piece.health=float(settings[&"health"])
		piece.heat=0.0;piece.burn=0.0;piece.broken=false;piece.age=0.0
		piece.overlay.set_shader_parameter("heat",0.0)
		piece.visual.material_overlay=null
		if piece.has("batch"):_batch_piece(piece)
	if is_instance_valid(_burn_fx):_burn_fx.clear()
	if is_instance_valid(_dragon):_previous=_dragon.collision_shape.global_position
	_previous_speed=0.0;_contact_cooldown=0.5
	if is_instance_valid(_flak):_flak.reset_encounter()
func break_piece(index:int,direction:Vector3,impulse_multiplier:float=1.0) -> void:
	var piece:=pieces[index]
	if piece.broken:return
	piece.broken=true
	_unbatch_piece(piece)
	_intact-=1
	_support_dirty=true
	var body:RigidBody3D=piece.body
	body.collision_layer=16
	body.collision_mask=1
	body.freeze=false
	body.sleeping=false
	body.linear_velocity=direction.normalized()*float(settings[&"debris_impulse"])*impulse_multiplier+Vector3.UP*1.2
	body.angular_velocity=Vector3(_rng.randf_range(-2,2),_rng.randf_range(-2,2),_rng.randf_range(-2,2))
	_dynamic.append(index)
	var bounds: AABB = piece.bounds
	var chip_size := clampf(bounds.size.length() / _size_multiplier * 0.13, 0.08, 0.32) * _size_multiplier
	_chips.scatter(body.position, bounds.size, chip_size, global_basis.inverse() * body.linear_velocity,
		int(settings[&"stone_chips"]), float(piece.heat) >= 0.8)
	while _dynamic.size()>int(settings[&"debris_limit"]):_settle(_dynamic.pop_front())
func _settle(index:int) -> void:
	var body:RigidBody3D=pieces[index].body
	# Overflow keeps falling visually; limiting rigid bodies must never leave floating ruins.
	if body.global_position.y>_floor_center_height(index)+0.02:
		_retired[index]={"velocity":body.linear_velocity,"spin":body.angular_velocity}
	body.freeze=true
	body.linear_velocity=Vector3.ZERO;body.angular_velocity=Vector3.ZERO
	body.collision_layer=0;body.collision_mask=0
	_batch_piece(pieces[index])
func _floor_center_height(index:int) -> float:
	var body:RigidBody3D=pieces[index].body
	var size:Vector3=body.get_child(0).shape.size
	var world_basis:=body.global_basis
	return (absf(world_basis.x.y)*size.x+absf(world_basis.y.y)*size.y+absf(world_basis.z.y)*size.z)*0.5
func resolve_supports() -> void:
	if not _support_dirty:return
	# Iterate until a tower whose base failed has no unsupported hanging layers.
	for pass_index in 16:
		var changed:=false
		for i in pieces.size():
			var piece:=pieces[i]
			if piece.broken or piece.ground or piece.supports.is_empty():continue
			var supported:=false
			for support in piece.supports:
				if not pieces[support].broken:supported=true;break
			if not supported:
				break_piece(i,Vector3(_rng.randf_range(-0.4,0.4),-0.4,_rng.randf_range(-0.4,0.4)))
				changed=true
		if not changed:break
	_support_dirty=false
func apply_blast(point:Vector3,radius:float,damage:float,direction:Vector3,hit_once:Dictionary={}) -> void:
	for i in _nearby(AABB(point-Vector3.ONE*radius,Vector3.ONE*radius*2),{}):
		var piece:=pieces[i]
		if piece.broken or hit_once.has(i):continue
		var bounds:AABB=_world_bounds[i]
		var closest:=point.clamp(bounds.position,bounds.end)
		if closest.distance_squared_to(point)>radius*radius:continue
		hit_once[i]=true
		piece.health-=damage
		if piece.health<=0:break_piece(i,direction)
func apply_fire_segments(delta:float,segments:Array) -> void:
	last_fire_candidates=0
	if _intact==0 or segments.is_empty():return
	var hits:Dictionary={}
	var seen:Dictionary={}
	var cache:Dictionary={}
	var space:=get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1, _exclude)
	ray.hit_from_inside = true
	for segment in segments:
		var start:Vector3=segment.from
		var end:Vector3=segment.to
		var radius:float=segment.radius
		var signature:Array=[start,end,radius]
		if seen.has(signature):continue
		seen[signature]=true
		var sweep:=AABB(start,Vector3.ZERO).expand(end).grow(radius)
		var candidates := _nearby(sweep, cache)
		if candidates.is_empty():continue
		ray.from = start
		ray.to = end
		var contact := space.intersect_ray(ray)
		if not contact.is_empty():
			end = contact.position
			sweep = AABB(start, Vector3.ZERO).expand(end).grow(radius)
		for i in candidates:
			var piece:=pieces[i]
			if piece.broken or hits.has(i):continue
			last_fire_candidates+=1
			var bounds:AABB=_world_bounds[i]
			if not sweep.intersects(bounds):continue
			var point:=Geometry3D.get_closest_point_to_segment(bounds.get_center(),start,end)
			var nearest:=point.clamp(bounds.position,bounds.end)
			if point.distance_squared_to(nearest)>radius*radius:continue
			var target:=nearest.lerp(bounds.get_center(),0.05)
			ray.to = target
			var obstruction := space.intersect_ray(ray)
			if not obstruction.is_empty() and obstruction.collider!=piece.body:continue
			hits[i]=segment.direction
	for i in hits:
		var piece:=pieces[i]
		if settings[&"fire_impact"]:
			piece.health = 0.0
			piece.heat = 1.0
			piece.burn = 4.0
			break_piece(i, hits[i], 1.6)
			continue
		if piece.heat<1.0:
			piece.heat=minf(1.0,float(piece.heat)+delta*1.8)
			_set_batch_heat(piece)
		piece.health-=float(settings[&"fire_damage"])*delta
		if piece.heat>=0.8:piece.burn=4.0
		if piece.health<=0:break_piece(i,hits[i])
func _collect_fire() -> Array:
	var reference=get_parent().get_node("ReferenceFireDebug")
	return reference.jet.get_damage_segments() if is_instance_valid(reference.jet) else []
func _detect_dragon(delta:float) -> void:
	var shape:CollisionShape3D=_dragon.collision_shape
	var current:=shape.global_position
	var motion:=current-_previous
	var speed:=motion.length()/maxf(delta,0.001)
	_contact_cooldown=maxf(0,_contact_cooldown-delta)
	# A reset/scene teleport is not a dragon charge.
	if motion.length()<70.0 and _contact_cooldown<=0 and maxf(speed,_previous_speed)>=float(settings[&"impact_speed"]):
		var query:=PhysicsShapeQueryParameters3D.new()
		query.shape=shape.shape
		query.collision_mask=LAYER
		query.margin=0.5
		var steps:=clampi(ceili(motion.length()/2.0),1,24)
		var touched:=false
		var hit_once:Dictionary={}
		for step in range(steps+1):
			query.transform=shape.global_transform
			query.transform.origin=_previous.lerp(current,float(step)/steps)
			for hit in get_world_3d().direct_space_state.intersect_shape(query,64):
				var point:Vector3=hit.collider.global_position
				apply_blast(point,2.8,float(settings[&"impact_damage"])*maxf(speed,_previous_speed),motion if motion.length()>0.01 else -_dragon.global_basis.z,hit_once)
				touched=true
		if touched:_contact_cooldown=0.25
	_previous=current;_previous_speed=speed
func _physics_process(delta:float) -> void:
	if not _built or not enabled:return
	var tick:=Time.get_ticks_usec()
	_detect_dragon(delta)
	var impact_end:=Time.get_ticks_usec()
	if _intact>0:apply_fire_segments(delta,_collect_fire())
	else:last_fire_candidates=0
	var fire_end:=Time.get_ticks_usec()
	var burning:Array[Vector3]=[]
	for i in pieces.size():
		var piece:=pieces[i]
		if piece.burn>0:
			piece.burn=maxf(0,float(piece.burn)-delta)
			if burning.size()<32:burning.append(piece.body.global_position)
			if not piece.broken:
				piece.health-=float(settings[&"burn_damage"])*delta
				if piece.health<=0:break_piece(i,Vector3.UP*0.1)
		if piece.broken:piece.age+=delta
	for i in range(_dynamic.size()-1,-1,-1):
		var index:=_dynamic[i]
		if pieces[index].age>float(settings[&"debris_life"]) or (pieces[index].age>1.5 and pieces[index].body.sleeping):
			_settle(index);_dynamic.remove_at(i)
	for index in _retired.keys():
		var falling:Dictionary=_retired[index]
		var body:RigidBody3D=pieces[index].body
		falling.velocity.y-=9.8*delta
		body.global_position+=Vector3(falling.velocity)*delta
		body.rotation+=Vector3(falling.spin)*delta
		pieces[index].batch.multimesh.set_instance_transform(pieces[index].slot,body.transform*pieces[index].visual.transform)
		var bottom:=_floor_center_height(index)
		if body.global_position.y<=bottom:
			body.global_position.y=bottom
			_retired.erase(index)
			_batch_piece(pieces[index])
	_support_clock+=delta
	if _support_clock>=0.18:resolve_supports();_support_clock=0.0
	_chips.advance(delta)
	var pieces_end:=Time.get_ticks_usec()
	if not burning.is_empty() or not _burn_fx.particles.is_empty() or not _burn_fx.smoke.particles.is_empty():
		_burn_fx.emit_burning(delta,burning,_burn_settings)
		_burn_fx.advance(delta,false,Transform3D.IDENTITY,Vector3.ZERO,_burn_settings,_exclude)
	var fx_end:=Time.get_ticks_usec()
	profile_stages=Vector4(impact_end-tick,fire_end-impact_end,pieces_end-fire_end,fx_end-pieces_end)/1000.0
	update_ms=(fx_end-tick)/1000.0
	if is_instance_valid(_stats) and _panel._panel.visible:
		_stats.text="完整墙块 %d / %d · 物理碎块 %d\n城堡CPU %.2f ms · 火焰局部检查 %d\n城堡位置 X=%.0f，Z=%.0f"%[get_intact_count(),pieces.size(),get_dynamic_count(),update_ms,last_fire_candidates,position.x,position.z]
func _build_ui() -> void:
	var column:VBoxContainer=_panel._scene_heading.get_parent()
	var group:=VBoxContainer.new()
	column.add_child(group)
	column.move_child(group,_panel._scene_heading.get_index()+3)
	var title:=Label.new();title.text="外围草原 · 可破坏城堡";title.add_theme_font_size_override("font_size",22);group.add_child(title)
	var check:=CheckBox.new();check.text="显示城堡（开关会重建）";check.button_pressed=true;check.toggled.connect(set_enabled);group.add_child(check)
	var fire_impact := CheckBox.new()
	fire_impact.text = "火流命中立即打碎墙块"
	fire_impact.button_pressed = settings[&"fire_impact"]
	fire_impact.toggled.connect(func(value: bool): settings[&"fire_impact"] = value)
	group.add_child(fire_impact)
	var button:=Button.new();button.text="重建城堡 / 清除残骸与燃烧";button.pressed.connect(rebuild);group.add_child(button)
	for field in FIELDS:
		var row:=HBoxContainer.new();group.add_child(row)
		var label:=Label.new();label.text=field[1];label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(label)
		var spin:=SpinBox.new();spin.min_value=field[2];spin.max_value=field[3];spin.step=field[4];spin.value=settings[field[0]];spin.custom_minimum_size.x=155
		if field[0]==&"castle_size":
			_size_spin=spin
			spin.suffix="倍"
			spin.value_changed.connect(set_size_multiplier)
		else:spin.value_changed.connect(func(value:float):settings[field[0]]=value)
		row.add_child(spin)
	var help:=Label.new();help.text="关闭火流即时破坏后，按喷火伤害持续扣除耐久。\n大小改变会重建城堡。承重块破坏时，上层随之坍塌。";help.add_theme_font_size_override("font_size",14);group.add_child(help)
	_stats=Label.new();group.add_child(_stats)
