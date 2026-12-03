extends MultiMeshInstance3D
## Small additive world-space sparks shed by the surface flames.
const CAPACITY := 384
var particles: Array[Dictionary] = []
var _budget := 0.0
var _rng := RandomNumberGenerator.new()
var _material: ShaderMaterial
func _ready() -> void:
	_rng.randomize()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material = ShaderMaterial.new()
	_material.shader = load("res://game/combat/fire/shaders/fire_embers.gdshader")
	material_override = _material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = QuadMesh.new()
	multimesh.instance_count = CAPACITY
	multimesh.visible_instance_count = 0
func clear() -> void:
	particles.clear()
	_budget = 0
	multimesh.visible_instance_count = 0
func advance(delta: float, sources: Array[Dictionary], settings: Dictionary) -> void:
	_material.set_shader_parameter("brightness", settings[&"lava_spark_emission"])
	for i in range(particles.size()-1,-1,-1):
		var p := particles[i]
		p.age += delta
		if p.age >= p.life:
			particles.remove_at(i)
			continue
		p.velocity += Vector3.UP * 1.5 * delta
		p.velocity *= exp(-0.6*delta)
		p.position += p.velocity * delta
	if sources.is_empty():
		_budget = 0
	else:
		_budget += delta * float(settings[&"lava_spark_rate"])
		while _budget >= 1:
			_budget -= 1
			var source := sources[_rng.randi_range(0,sources.size()-1)]
			if source.heat < 0.2:
				continue
			if particles.size() >= CAPACITY:
				particles.pop_front()
			particles.append({"position":source.position, "velocity":source.velocity * 0.35 + Vector3(_rng.randf_range(-3,3),_rng.randf_range(2,7),_rng.randf_range(-3,3)),
				"age":0.0,"life":_rng.randf_range(0.45,1.1),"size":_rng.randf_range(0.025,0.065),"heat":source.heat})
	multimesh.visible_instance_count = particles.size()
	if particles.is_empty():
		return
	var bounds := AABB(particles[0].position,Vector3.ZERO)
	for i in particles.size():
		var p := particles[i]
		var axis: Vector3 = p.velocity.normalized()
		var x := axis.cross(Vector3.FORWARD if absf(axis.z)<0.9 else Vector3.RIGHT).normalized()
		var basis := Basis(x * p.size,axis * maxf(p.size*3,p.velocity.length()*0.025),x.cross(axis)*p.size)
		multimesh.set_instance_transform(i,Transform3D(basis,p.position))
		multimesh.set_instance_custom_data(i,Color(p.age/p.life,p.heat,0,1))
		bounds = bounds.expand(p.position)
	multimesh.custom_aabb = bounds.grow(2)
