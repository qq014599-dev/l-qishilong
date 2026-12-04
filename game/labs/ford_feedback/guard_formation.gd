extends "res://game/labs/playable_ford/formation_presentation.gd"
const RouteRules = preload("res://game/labs/ford_counterplay/route_assault.gd")
var pressure_group := PackedInt32Array()
var source_tick := -1
var blocked_at := -1

func sync_bodies(squad: Node3D) -> void:
	super.sync_bodies(squad)
	var sim = field.sim
	if not sim is RouteRules:
		return
	if sim.tick==0:
		pressure_group.clear()
		source_tick = -1
		blocked_at = -1
	elif sim.impact_at>source_tick:
		source_tick = sim.impact_at
		if sim.impact_kind==RouteRules.BLOCKED:
			blocked_at = sim.tick
		elif sim.opening_left()>0 and sim.last_hit_count>=sim.minimum_targets(sim.impact_kind):
			pressure_group = sim.impact_ids.duplicate()

func shoulder_drop(index: int) -> float:
	var s = field.sim
	if s.stage!=1 or s.opening_left()==0 or not pressure_group.has(index):
		return 0.0
	var age: float = float(s.window_for(s.opening_route)-s.opening_left())
	var delay := float(index%4)
	return smoothstep(delay,delay+5.0,age)*(0.73+0.27*smoothstep(0.0,18.0,float(s.opening_left())))

func get_fighting_pose(index: int, base: Transform3D) -> Transform3D:
	var pose := super.get_fighting_pose(index,base)
	var s = field.sim
	if not s is RouteRules or s.stage!=1 or index<s.half or not s.alive(index):
		return pose
	var drop := shoulder_drop(index)
	if s.ward_left()==0 and drop==0.0:
		return pose
	var face: Vector2 = s.ward_face if s.ward_left()>0 else Vector2.LEFT
	var look := atan2(-face.x,-face.y)
	if s.turning():
		var next: Vector2 = s.ward_next
		var progress := clampf(float(RouteRules.TURN_TELL-(s.ward_turn_at-s.tick))/RouteRules.TURN_TELL,0.0,1.0)
		var delay := float((index-s.half)%10)*.024
		look = lerp_angle(look,atan2(-next.x,-next.y),smoothstep(delay,.97,progress))
	pose.basis = Basis(Vector3.UP,look)
	var stagger := sin(float(index)*2.17)*drop
	pose.origin.y -= .22*drop
	pose.origin += pose.basis.z*(.42*drop)+pose.basis.x*(.34*stagger)
	pose.basis = pose.basis.rotated(pose.basis.x,.46*drop).rotated(pose.basis.z,.18*stagger)
	return pose

func shield_lift(index: int) -> float:
	var s = field.sim
	var lift := 0.0
	if s.stage==1 and s.ward_left()>0:
		var rise := smoothstep(0.0,float(RouteRules.WARD_CHARGE)-4.0,float(s.tick-(s.ward_raised_at-RouteRules.WARD_CHARGE)) - float(index%4)*1.1)
		lift = 1.0 if s.guard_live() else rise*.80
		if s.turning():
			var progress := float(RouteRules.TURN_TELL-(s.ward_turn_at-s.tick))/RouteRules.TURN_TELL
			lift *= 1.0-.92*smoothstep(0.0,.30,progress)
	var drop := shoulder_drop(index)
	return minf(lift,1.0-drop)

func shield_shock(index: int) -> float:
	var s = field.sim
	var hit := 0.0
	var age: int = s.tick-blocked_at
	if blocked_at>=0 and age<13:
		hit = sin(float(age)/13.0*PI)*shield_lift(index)
	return hit
