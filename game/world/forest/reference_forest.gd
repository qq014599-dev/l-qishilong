extends Node3D
## Fixed world forest; only explicit regeneration relocates it with the dragon.
var visuals: MultiMeshInstance3D
var transforms: Array[Transform3D] = []
var anchor := Vector3.ZERO
var actual_count := 0
var _world: Node
var _mesh: ArrayMesh
var _bounds := AABB()
var _signature: Array = []
var _bodies: Array[StaticBody3D] = []

func setup(world: Node) -> void:
	_world = world
	anchor = world.get_node("Dragon").global_position
	visible = false

func configure(active: bool,settings: Dictionary) -> void:
	visible = active
	if not active:
		for body in _bodies:
			body.collision_layer = 0
		return
	_load_mesh()
	for surface in _mesh.get_surface_count():
		var material := _mesh.surface_get_material(surface) as ShaderMaterial
		material.set_shader_parameter(&"wind_amount",settings[&"wind_amount"])
		material.set_shader_parameter(&"wind_speed",settings[&"wind_speed"])
	visuals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if settings[&"tree_shadows"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var signature: Array = [settings[&"tree_count"],settings[&"forest_inner"],settings[&"forest_outer"],settings[&"tree_scale"],settings[&"scale_variation"],settings[&"tree_spacing"],settings[&"tree_seed"],anchor]
	if signature!=_signature:
		_signature = signature
		_rebuild(settings)
	_update_collisions(settings[&"tree_collision"])

func relocate(point: Vector3) -> void:
	anchor = point
	_signature.clear()

func ground_height(point: Vector3) -> float:
	var flat := _world.get_node_or_null("FlatGrass")
	if flat!=null:
		return flat.get_ground_height(point)
	var terrain := _world.get_node_or_null("Terrain3D")
	if terrain!=null and terrain.data!=null:
		return terrain.data.get_height(point)
	return NAN

func get_tree_height() -> float:
	return _bounds.size.y

func _load_mesh() -> void:
	if _mesh!=null:
		return
	var original := load("res://assets/reference_forest/beech_tree.res") as ArrayMesh
	_mesh = original.duplicate(false)
	_bounds = _mesh.get_aabb()
	for surface in _mesh.get_surface_count():
		var source := original.surface_get_material(surface) as StandardMaterial3D
		var material := ShaderMaterial.new()
		material.shader = load("res://game/world/forest/shaders/reference_forest_tree.gdshader")
		material.set_shader_parameter(&"albedo_map",source.albedo_texture)
		material.set_shader_parameter(&"leaf",source.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR)
		material.set_shader_parameter(&"use_normal",source.normal_enabled and source.normal_texture!=null)
		if source.normal_texture!=null:
			material.set_shader_parameter(&"normal_map",source.normal_texture)
		_mesh.surface_set_material(surface,material)
	visuals = MultiMeshInstance3D.new()
	visuals.name = "ImportedBeechForest"
	visuals.multimesh = MultiMesh.new()
	visuals.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	visuals.multimesh.use_colors = true
	visuals.multimesh.mesh = _mesh
	visuals.extra_cull_margin = 1.5
	add_child(visuals)

func _rebuild(settings: Dictionary) -> void:
	transforms.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(settings[&"tree_seed"])
	var grid := {}
	var spacing: float = settings[&"tree_spacing"]
	var inner: float = settings[&"forest_inner"]
	var outer: float = settings[&"forest_outer"]
	var wanted := int(settings[&"tree_count"])
	var shades: Array[Color] = []
	for attempt in wanted*100:
		if transforms.size()>=wanted:
			break
		var angle := rng.randf()*TAU
		var radius := sqrt(lerpf(inner*inner,outer*outer,rng.randf()))
		var point := anchor+Vector3(sin(angle),0,cos(angle))*radius
		var cell := Vector2i(floori(point.x/spacing),floori(point.z/spacing))
		var occupied := false
		for x in range(-1,2):
			for z in range(-1,2):
				for other in grid.get(cell+Vector2i(x,z),[]):
					if Vector2(point.x,point.z).distance_squared_to(other)<spacing*spacing:
						occupied = true
		if occupied:
			continue
		var height := ground_height(point)
		if not is_finite(height):
			continue
		var scale_value := float(settings[&"tree_scale"])*rng.randf_range(1.0-float(settings[&"scale_variation"]),1.0+float(settings[&"scale_variation"]))
		point.y = height-_bounds.position.y*scale_value-0.06
		var basis := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*scale_value)
		transforms.append(Transform3D(basis,point))
		shades.append(Color(rng.randf_range(0.89,1.0),rng.randf_range(0.94,1.0),rng.randf_range(0.85,1.0)))
		if not grid.has(cell):
			grid[cell] = []
		grid[cell].append(Vector2(point.x,point.z))
	actual_count = transforms.size()
	visuals.multimesh.instance_count = actual_count
	for i in actual_count:
		visuals.multimesh.set_instance_transform(i,transforms[i])
		visuals.multimesh.set_instance_color(i,shades[i])

func _update_collisions(active: bool) -> void:
	while active and _bodies.size()<actual_count:
		var body := StaticBody3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = 0.3
		shape.height = 4.0
		var collision := CollisionShape3D.new()
		collision.shape = shape
		body.add_child(collision)
		body.collision_mask = 3
		body.collision_layer = 0
		add_child(body)
		_bodies.append(body)
	for i in _bodies.size():
		_bodies[i].collision_layer = 1 if active and i<actual_count else 0
		if i<actual_count:
			_bodies[i].transform = transforms[i]*Transform3D(Basis.IDENTITY,Vector3(0,2,0))
