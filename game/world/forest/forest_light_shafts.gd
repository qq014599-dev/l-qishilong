extends MultiMeshInstance3D
## Depth-tested world-space shaft cards approximate the reference's volume rays.
var _material: ShaderMaterial
func _ready() -> void:
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 60.0
	_material = ShaderMaterial.new()
	_material.shader = load("res://game/world/forest/shaders/forest_light_shafts.gdshader")
	material_override = _material
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad

func configure(active: bool,settings: Dictionary,forest: Node3D,sun: DirectionalLight3D) -> void:
	visible = active and forest.visible and forest.actual_count>0 and settings[&"beam_strength"]>0
	if not visible:
		return
	_material.set_shader_parameter(&"strength",settings[&"beam_strength"])
	_material.set_shader_parameter(&"light_color",settings.get(&"beam_color",settings[&"sun_color"]))
	var count := mini(int(settings[&"beam_count"]),forest.actual_count)
	multimesh.instance_count = count
	var axis := -sun.global_basis.z.normalized()
	var right := axis.cross(Vector3.RIGHT).normalized()
	if right.length_squared()<0.01:
		right = axis.cross(Vector3.FORWARD).normalized()
	var forward := right.cross(axis).normalized()
	for i in count:
		var tree: Transform3D = forest.transforms[floori(float(i)*forest.actual_count/count)]
		var height: float = forest.get_tree_height()*tree.basis.get_scale().y
		var top := tree.origin+Vector3(1.2,height*0.82,0.8)
		var ground: float = forest.ground_height(top)
		# A canopy offset can cross a streamed Terrain3D region boundary even
		# though its tree root was valid. Never send NaNs into a GPU transform.
		if not is_finite(ground):
			ground = tree.origin.y
		var length_value := minf(settings[&"beam_length"],maxf(1.0,(top.y-ground)/maxf(0.08,-axis.y)))
		var basis := Basis(right*float(settings[&"beam_width"]),axis*length_value,forward)
		multimesh.set_instance_transform(i,Transform3D(basis,top+axis*length_value*0.5))
		multimesh.set_instance_custom_data(i,Color(float(i)/maxi(count,1),0,0,1))
