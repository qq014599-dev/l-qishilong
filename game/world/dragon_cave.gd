extends Node3D
## The chamber uses real meshes and collision in the workshop viewport's World3D.

const ROCKS := [
	preload("res://demo/assets/models/RockA.glb"),
	preload("res://demo/assets/models/RockB.glb"),
	preload("res://demo/assets/models/RockC.glb"),
]
const STONE = preload("res://demo/assets/materials/M_rock23_tp.tres")
const SPAWN := Vector3(-22, 0.35, -31)
const SPAWN_FACING := Vector3(0, 6.4, -12)
const WALL_PROFILE := [
	Vector2(93, -2), Vector2(96, 3), Vector2(99, 13), Vector2(96, 25),
	Vector2(90, 37), Vector2(76, 47), Vector2(59, 54), Vector2(40, 57),
	Vector2(20, 59), Vector2(0.1, 60),
]
const PASSAGE_MARKS := [
	Vector3(-29, 0, -39), Vector3(-18, 0, -35),
	Vector3(-20, 0, -18), Vector3(17, 0, -23), Vector3(24, 0, 17),
]

var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _rock_material: StandardMaterial3D


func _ready() -> void:
	name = "DragonCave"
	_noise.seed = 732
	_noise.frequency = 0.078
	_noise.fractal_octaves = 4
	_rng.seed = 47831
	_rock_material = STONE.duplicate()
	_rock_material.albedo_color = Color("#758297")
	_rock_material.uv1_scale = Vector3.ONE * 0.24
	_rock_material.uv1_triplanar_sharpness = 2.7
	_rock_material.normal_scale = 1.2
	_rock_material.roughness = 0.96
	_environment()
	_surfaces()
	_formations()
	_lights()


func _environment() -> void:
	var world := WorldEnvironment.new()
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color("#0c161d")
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color("#afbcd4")
	air.ambient_light_energy = 0.61
	air.fog_enabled = true
	air.fog_light_color = Color("#263e4b")
	air.fog_density = 0.0048
	air.fog_light_energy = 0.65
	world.environment = air
	add_child(world)


func _surfaces() -> void:
	var rock := PackedVector3Array()
	const AROUND := 128
	const LEVELS := 45
	for row in LEVELS + 1:
		var slot := float(row) / LEVELS * (WALL_PROFILE.size() - 1)
		var level := mini(floori(slot), WALL_PROFILE.size() - 2)
		var contour: Vector2 = WALL_PROFILE[level].lerp(WALL_PROFILE[level + 1], slot - level)
		for item in AROUND + 1:
			var angle := TAU * (item % AROUND) / AROUND
			var radial := Vector3(cos(angle), 0, sin(angle))
			var p := radial * contour.x + Vector3.UP * contour.y
			var folds := 5.5 * sin(5 * angle + p.y * 0.055) + 2.4 * cos(11 * angle - p.y * 0.11)
			var ridges := 2.5 * sin(p.y * 0.45 + 2 * sin(3 * angle))
			p += radial * (folds + ridges + _noise.get_noise_3dv(p) * 13.0) * smoothstep(0.0, 30.0, contour.x)
			p.y += _noise.get_noise_3dv(p * 0.82 + Vector3(13, 8, 1)) * 4.8 * smoothstep(2.0, 25.0, p.y)
			p.z *= 1.08
			rock.append(p)
	_grid("CaveWalls", rock, AROUND, LEVELS, _rock_material, true)

	var earth := PackedVector3Array()
	const CELLS := 70
	for row in CELLS + 1:
		for column in CELLS + 1:
			var x := lerpf(-116.0, 116.0, float(column) / CELLS)
			var z := lerpf(-116.0, 116.0, float(row) / CELLS)
			var p := Vector3(x, 0, z)
			p.y = _noise.get_noise_3dv(p) * lerpf(0.32, 2.9, smoothstep(36.0, 100.0, p.length())) - 0.12
			earth.append(p)
	var ground := _rock_material.duplicate() as StandardMaterial3D
	ground.albedo_color = Color("#81786e")
	ground.uv1_scale = Vector3.ONE * 0.39
	ground.normal_scale = 0.85
	_grid("WalkableStone", earth, CELLS, CELLS, ground, false)


func _grid(mesh_name: String, points: PackedVector3Array, columns: int, rows: int, material: Material, wall: bool) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in points:
		var pigment := _noise.get_noise_3dv(p * 0.32 + Vector3(17, 4, 2))
		var tint := lerpf(0.65, 1.20, clampf(0.52 + pigment, 0.0, 1.0))
		surface.set_color(Color(tint, tint, tint))
		surface.add_vertex(p)
	var stride := columns + 1
	for row in rows:
		for column in columns:
			var a := row * stride + column
			var b := a + 1
			var c := a + stride
			var d := c + 1
			var quad := [a, c, b, b, c, d] if wall else [a, b, c, b, d, c]
			for vertex in quad:
				surface.add_index(vertex)
	surface.generate_normals()
	surface.set_material(material)
	var instance := MeshInstance3D.new()
	instance.name = mesh_name
	instance.mesh = surface.commit()
	# The chamber shell is lit from within, so it must not occlude the scene's fill light.
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	instance.create_trimesh_collision()


func _formations() -> void:
	# Sloping buttresses leave the central approach and the circuit around the dragon open.
	for i in 24:
		var angle := TAU * i / 24.0 + _rng.randf_range(-0.08, 0.08)
		var radius := _rng.randf_range(69, 90)
		var height := _rng.randf_range(11, 31)
		_place_rock(Vector3(cos(angle) * radius, height * 0.62, sin(angle) * radius),
			Vector3(_rng.randf_range(3, 7), height * 0.29, _rng.randf_range(4, 9)), i)
	for point in [Vector3(43, 8, 34), Vector3(43, 11, -43), Vector3(-48, 8, 37), Vector3(14, 6, 53)]:
		_place_rock(point, Vector3(4.2, 4.4, 3.0), _rng.randi_range(0, 2), true)
	_place_rock(Vector3(-33, 5, -42), Vector3(3.0, 3.0, 2.2), 0, true)
	_place_rock(Vector3(-12, 3, -48), Vector3(2.1, 2.3, 2.8), 1, true)
	for i in 18:
		var angle := _rng.randf_range(0, TAU)
		var radius := _rng.randf_range(36, 67)
		var position_3d := Vector3(cos(angle) * radius, 0.25, sin(angle) * radius)
		if position_3d.distance_to(SPAWN) < 9.0:
			continue
		_place_rock(position_3d,
			Vector3(_rng.randf_range(0.45, 1.8), _rng.randf_range(0.28, 0.85), _rng.randf_range(0.6, 1.5)), i, true)
	for i in 18:
		var angle := _rng.randf_range(0, TAU)
		var radius := _rng.randf_range(59, 86)
		var roof_height := lerpf(54.0, 40.0, (radius - 59.0) / 27.0)
		_place_rock(Vector3(cos(angle) * radius, roof_height, sin(angle) * radius),
			Vector3(_rng.randf_range(1.7, 3.4), _rng.randf_range(2.7, 4.0), _rng.randf_range(1.8, 3.3)), i)


func _place_rock(at: Vector3, dimensions: Vector3, model_index: int, solid: bool = false) -> void:
	var rock: Node3D = ROCKS[model_index % ROCKS.size()].instantiate()
	add_child(rock)
	rock.position = at
	rock.rotation = Vector3(_rng.randf_range(-0.32, 0.32), _rng.randf_range(0, TAU), _rng.randf_range(-0.34, 0.34))
	rock.scale = dimensions
	for mesh in rock.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = _rock_material
		if solid:
			mesh.create_trimesh_collision()


func _lights() -> void:
	var skylight := DirectionalLight3D.new()
	skylight.rotation_degrees = Vector3(-36, -54, 0)
	skylight.light_color = Color("#ffdcba")
	skylight.light_energy = 0.82
	skylight.shadow_enabled = true
	skylight.directional_shadow_max_distance = 140.0
	add_child(skylight)
	_spot(Vector3(-26, 30, -19), Vector3(0, 5, -6), Color("#ffd5ad"), 6.5, 75, 53, false)
	_spot(Vector3(23, 40, 18), Vector3(0, 4, 4), Color("#98ccff"), 5.8, 88, 60, true)
	_spot(Vector3(34, 22, -46), Vector3(67, 20, 17), Color("#71abc4"), 5.4, 105, 52, false)
	_spot(Vector3(-34, 25, 32), Vector3(6, 7, 65), Color("#92bed0"), 4.6, 100, 59, false)
	for point in PASSAGE_MARKS:
		_waylight(point)


func _spot(at: Vector3, target: Vector3, color: Color, strength: float, reach: float, angle: float, shadows: bool) -> void:
	var light := SpotLight3D.new()
	light.position = at
	light.light_color = color
	light.light_energy = strength
	light.spot_range = reach
	light.spot_angle = angle
	light.spot_attenuation = 0.85
	light.shadow_enabled = shadows
	add_child(light)
	light.look_at(target)


func _waylight(at: Vector3) -> void:
	var ledge := MeshInstance3D.new()
	var foot := CylinderMesh.new()
	foot.top_radius = 0.40
	foot.bottom_radius = 0.56
	foot.height = 0.66
	foot.radial_segments = 7
	ledge.mesh = foot
	ledge.material_override = _rock_material
	ledge.position = at + Vector3.UP * 0.30
	add_child(ledge)
	var coal := MeshInstance3D.new()
	var ember := SphereMesh.new()
	ember.radius = 0.28
	ember.height = 0.30
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color("#ffc37a")
	glow.emission_enabled = true
	glow.emission = Color("#ff9a4c")
	glow.emission_energy_multiplier = 1.8
	coal.mesh = ember
	coal.material_override = glow
	coal.position = at + Vector3.UP * 0.69
	add_child(coal)
	var light := OmniLight3D.new()
	light.position = at + Vector3.UP * 1.05
	light.light_color = Color("#ffb366")
	light.light_energy = 2.6
	light.omni_range = 11
	add_child(light)
