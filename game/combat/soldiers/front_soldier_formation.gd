extends "res://game/combat/soldiers/soldier_fear.gd"
## Fixed deployment ahead of the dragon. Local fear steering remains inherited.
var origin:=Vector3.ZERO
var forward:=Vector3.FORWARD
var _has_anchor:=false
func begin_deployment(squad:Node3D) -> void:
	_count=-1
	_has_anchor=false
	_ensure_layout(squad)
func _ensure_layout(squad:Node3D) -> void:
	_keep=get_keep_radius(squad)
	if _count==squad.selected_count:return
	_count=squad.selected_count;_keep=get_keep_radius(squad)
	if not _has_anchor:
		origin=squad._dragon.global_position
		forward=-squad._dragon.global_basis.z;forward.y=0;forward=forward.normalized()
		_has_anchor=true
	var right:=forward.cross(Vector3.UP).normalized()
	var spacing:float=settings[&"fear_spacing"]
	_slots.clear();_velocities.resize(_count);_escape.resize(_count);_panic.resize(_count);reset_motion()
	var groups:=3 if _count==10 else (4 if _count==100 else 5)
	var per_group:=ceili(float(_count)/groups)
	for group in groups:
		var members:=mini(per_group,_count-group*per_group)
		if members<=0:break
		var columns:=ceili(sqrt(float(members)))
		var rows:=ceili(float(members)/columns)
		var center:=origin+forward*(110+(group%2)*35)+right*(group-(groups-1)*0.5)*36
		var best:=center
		var best_score:=INF
		# Search forward for a reasonably level footprint, including the outer plains.
		for step in 12:
			var candidate:=center+forward*step*24
			if squad._terrain.has_method("contains_deployment") and not squad._terrain.contains_deployment(candidate,columns*spacing,rows*spacing):continue
			var castle:=squad.get_parent().get_node_or_null("DestructibleCastle")
			if castle!=null and castle.enabled:
				var footprint:=AABB(candidate-Vector3(columns*spacing,0,rows*spacing),Vector3(columns*spacing*2,2000,rows*spacing*2))
				if footprint.intersects(castle._castle_bounds.grow(4)):continue
			var low:=INF;var high:=-INF
			for x in [-1,0,1]:
				for z in [-1,0,1]:
					var point:Vector3=candidate+right*x*columns*spacing*0.5+forward*z*rows*spacing*0.5
					var h:float=squad._ground_height(point)
					low=minf(low,h);high=maxf(high,h)
			var score:=high-low+step*0.12
			if score<best_score:best=candidate;best_score=score
			if high-low<2.0:break
		if best_score==INF and squad._terrain.has_method("clamp_deployment"):
			best=squad._terrain.clamp_deployment(center,columns*spacing,rows*spacing)
		for slot in members:
			var point:Vector3=best+right*((slot%columns)-(columns-1)*0.5)*spacing+forward*((slot/columns)-(rows-1)*0.5)*spacing
			_slots.append({"point":point-origin,"phase":float(_slots.size())*2.4,"courage":0.95,"cycle":3.5})
func get_target(squad:Node3D,index:int) -> Vector3:
	_ensure_layout(squad)
	return origin+Vector3(_slots[index].point)
func advance(squad:Node3D,delta:float) -> void:
	super.advance(squad,delta)
	if not squad._terrain.has_method("contains_deployment") or squad._terrain.contains_deployment(squad._dragon.global_position,100,100):return
	var changed:=false
	for i in squad.selected_count:
		if squad._knocked.has(i):continue
		var point:Vector3=squad.bodies[i].global_position
		var safe:Vector3=squad._terrain.clamp_deployment(point,2,2)
		if safe!=point:
			safe.y=squad._ground_height(safe)+squad.CUBE_SIZE*0.5+0.025
			squad.bodies[i].global_position=safe;changed=true
	if changed:squad._update_visuals()
