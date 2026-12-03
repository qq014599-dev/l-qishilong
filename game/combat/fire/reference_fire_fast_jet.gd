extends "res://game/combat/fire/reference_fire_jet.gd"
## Rendering budget is independent from the full original collision simulation.
var render_budget:=240
var _room_counts:=PackedInt32Array([-1,-1])
func _ready() -> void:
	super._ready()
	_material.shader=preload("res://game/combat/fire/shaders/reference_fire_fast.gdshader")
func clear() -> void:
	super.clear()
	_room_counts=PackedInt32Array([-1,-1])
func advance(delta:float,emitting:bool,mouth:Transform3D,inherited_velocity:Vector3,settings:Dictionary,exclude:Array[RID],emit_duration:float=-1.0,emit_delay:float=0.0) -> void:
	_room_counts=PackedInt32Array([-1,-1])
	super.advance(delta,emitting,mouth,inherited_velocity,settings,exclude,emit_duration,emit_delay)
	_room_counts=PackedInt32Array([-1,-1])
func _make_room(kind:int) -> void:
	var group:=1 if kind==2 else 0
	if _room_counts[group]<0:
		_room_counts[group]=0
		for p in particles:
			if (p.kind==2)==(kind==2):_room_counts[group]+=1
	var limit:=BURN_LIMIT if kind==2 else JET_LIMIT
	if _room_counts[group]>=limit:
		for i in particles.size():
			if (particles[i].kind==2)==(kind==2):
				particles.remove_at(i);_room_counts[group]-=1;break
	_room_counts[group]+=1
func draw(settings:Dictionary) -> void:
	_material.set_shader_parameter("brightness",settings[&"ref_brightness"])
	_material.set_shader_parameter("opacity",settings[&"ref_opacity"])
	_material.set_shader_parameter("turbulence",settings[&"ref_turbulence"])
	var count:=mini(particles.size(),render_budget)
	multimesh.visible_instance_count=count
	if count==0:return
	var stride:=float(particles.size())/count
	_material.set_shader_parameter("density_compensation",stride)
	var bounds:=AABB(particles[0].position,Vector3.ZERO)
	for i in count:
		var p:Dictionary=particles[mini(particles.size()-1,int((i+0.5)*stride))]
		var phase:float=p.age/p.life
		var axis:Vector3=p.axis
		var x:=axis.cross(Vector3.FORWARD if absf(axis.z)<0.9 else Vector3.RIGHT).normalized()
		var size:float=p.size*(0.85+phase*0.45)
		var basis:=Basis(x*size*2,axis*size*3,x.cross(axis)*size)
		multimesh.set_instance_transform(i,Transform3D(basis,p.position))
		multimesh.set_instance_custom_data(i,Color(phase,p.seed,p.heat,0))
		bounds=bounds.expand(p.position)
	multimesh.custom_aabb=bounds.grow(float(settings[&"ref_far_radius"])*4)
