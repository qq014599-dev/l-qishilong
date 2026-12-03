extends MultiMeshInstance3D
## Independent bounded smoke; no changes to the existing lava fire.
const CAPACITY := 192
var particles: Array[Dictionary] = []
var _budget := 0.0
var _rng := RandomNumberGenerator.new()
var _material: ShaderMaterial

func _ready() -> void:
	_rng.randomize()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material = ShaderMaterial.new()
	_material.shader = load("res://game/combat/fire/shaders/reference_fire_smoke.gdshader")
	material_override = _material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = QuadMesh.new()
	multimesh.instance_count = CAPACITY
	multimesh.visible_instance_count = 0

func set_noise(texture: Texture2D) -> void:
	_material.set_shader_parameter("noise_texture", texture)

func clear() -> void:
	particles.clear()
	_budget = 0.0
	multimesh.visible_instance_count = 0

func advance(delta: float, sources: Array[Dictionary], settings: Dictionary) -> void:
	_material.set_shader_parameter("opacity", settings[&"ref_smoke_opacity"])
	for i in range(particles.size()-1,-1,-1):
		var p := particles[i]
		p.age += delta
		if p.age >= p.life:
			particles.remove_at(i)
			continue
		p.position += p.velocity * delta
		p.velocity = Vector3(p.velocity).lerp(Vector3.UP * 2.2, 1.0-exp(-delta))
	if sources.is_empty():
		_budget = 0.0
	else:
		_budget += float(settings[&"ref_smoke_rate"]) * delta
		while _budget >= 1.0:
			_budget -= 1.0
			var source: Dictionary = sources[_rng.randi_range(0,sources.size()-1)]
			if particles.size() >= CAPACITY:
				particles.pop_front()
			particles.append({"position":source.position,"velocity":Vector3(source.velocity)*0.08+Vector3.UP*_rng.randf_range(1,3),
				"age":0.0,"life":_rng.randf_range(1.7,2.8),"size":_rng.randf_range(0.8,1.6),"seed":_rng.randf()})
	multimesh.visible_instance_count = particles.size()
	if particles.is_empty():
		return
	var bounds := AABB(particles[0].position,Vector3.ZERO)
	for i in particles.size():
		var p := particles[i]
		var phase: float = p.age/p.life
		var size: float = p.size * (0.5+phase*2.5)
		multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*size),p.position))
		multimesh.set_instance_custom_data(i,Color(phase,p.seed,0,0))
		bounds = bounds.expand(p.position)
	multimesh.custom_aabb = bounds.grow(5)
