extends "res://game/labs/ford/pool_strategy.gd"
## Visual-only lean, step and shield recoil for the non-rigged Paladin mesh.
const Assault = preload("res://game/labs/playable_ford/assault.gd")
var old := PackedVector2Array()
var movement := PackedVector2Array()
var yaw := PackedFloat32Array()

func sync_bodies(squad: Node3D) -> void:
	super.sync_bodies(squad)
	if not field.sim is Assault:
		return
	if old.size()!=field.sim.pos.size() or field.sim.tick==0:
		old = field.sim.pos.duplicate()
		movement.resize(old.size())
		movement.fill(Vector2.ZERO)
		yaw.resize(old.size())
		for i in old.size():
			yaw[i] = -PI*.5 if i<field.sim.half else PI*.5
		return
	for i in old.size():
		var delta: Vector2 = field.sim.pos[i]-old[i]
		movement[i] = delta
		if delta.length_squared()>.0004:
			var next := atan2(-delta.x,-delta.y)
			yaw[i] = lerp_angle(yaw[i],next,.35)
		old[i] = field.sim.pos[i]

func get_fighting_pose(index: int, pose: Transform3D) -> Transform3D:
	if not field.sim is Assault or index>=old.size() or not field.sim.alive(index):
		return pose
	var frame: int = field.sim.tick
	var stage: int = field.sim.stage
	var speed := minf(1.0,movement[index].length()*10.0)
	var cycle := frame*.45+index*2.39996
	var breath_age: int = frame-field.sim.impact_at
	var recoil := 0.0
	if breath_age<30 and field.sim.impact_at>=0 and index>=field.sim.half and field.sim.impact_ids.has(index):
		recoil = sin(float(breath_age)/30.0*PI)*.49
	var lunge := 0.0
	if stage==1 and index%field.sim.half<15 and recoil<.08:
		lunge = pow(maxf(0.0,sin(frame*.36+index*3.31)),4.0)*.33
	var facing := yaw[index]
	if stage==1:
		facing = -PI*.5 if index<field.sim.half else PI*.5
	pose.basis = Basis(Vector3.UP,facing)
	pose.origin.y += (absf(sin(cycle))*.06)*speed+.02*sin(cycle*.43)
	pose.origin += -pose.basis.z*(lunge-recoil*.62)
	pose.basis = pose.basis.rotated(pose.basis.x,-lunge*.39+recoil*.72)
	pose.basis = pose.basis.rotated(pose.basis.z,sin(cycle)*.044*speed)
	return pose
