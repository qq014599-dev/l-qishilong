extends Node3D
## The mountain pass is placed against the imported terrain, using map-space
## offsets from the original mountain spawn so debug travel shares the route.

const ROAD := [
	Vector2(-6, 35), Vector2(-7, 19), Vector2(-10, 8), Vector2(-10, -12),
	Vector2(-13, -25), Vector2(-7, -39), Vector2(3, -54), Vector2(10, -68),
	Vector2(21, -81), Vector2(30, -88),
]
const LOOKOUT_PATH := [
	Vector2(-7, 19), Vector2(-16, 28), Vector2(-21, 41), Vector2(-30, 49),
	Vector2(-34, 52),
]
const LOOKOUT := Vector2(-33, 52)
const TOWER := Vector2(30, -95)
const GROVES := [
	Vector2(42, -49), Vector2(51, 28), Vector2(-50, -8), Vector2(-46, 82),
	Vector2(36, 106), Vector2(-2, -116), Vector2(63, -91), Vector2(83, 52),
]
const ROCKS := [
	preload("res://demo/assets/models/RockA.glb"),
	preload("res://demo/assets/models/RockB.glb"),
	preload("res://demo/assets/models/RockC.glb"),
]
const TREE = preload("res://assets/reference_forest/beech_tree.res")
const ROCK_MATERIAL = preload("res://demo/assets/materials/M_rock23_tp.tres")

var terrain: Terrain3D
var origin := Vector3.ZERO
var playable_bounds: Rect2
var _road := Curve2D.new()
var _lookout_path := Curve2D.new()
var _rng := RandomNumberGenerator.new()
var _stone := ROCK_MATERIAL.duplicate() as StandardMaterial3D
var _wood := StandardMaterial3D.new()
var _cloth := StandardMaterial3D.new()
var _masonry: Array[Transform3D] = []
var _masonry_colors: Array[Color] = []
var _unit_box := BoxMesh.new()
var _painted := {}


func _ready() -> void:
	_rng.seed = 8704
	_unit_box.size = Vector3.ONE
	_stone.uv1_scale = Vector3.ONE * 0.45
	_stone.albedo_color = Color("#938c7e")
	_stone.roughness = 0.93
	_wood.albedo_color = Color("#352820")
	_wood.roughness = 0.92
	_cloth.albedo_color = Color("#80352c")
	_cloth.roughness = 0.86
	_cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	_build_curve(_road, ROAD)
	_build_curve(_lookout_path, LOOKOUT_PATH)
	_paint_route(_road, 2.7)
	_paint_route(_lookout_path, 1.9)
	_paint_gravel(LOOKOUT, 4.4)
	_paint_gravel(TOWER + Vector2(0, 2), 6.5)
	terrain.data.update_maps(Terrain3DRegion.TYPE_CONTROL, true, false)
	terrain.data.update_maps(Terrain3DRegion.TYPE_COLOR, true)
	_painted.clear()
	_build_tower()
	_build_lookout()
	_build_wayfinding()
	_scatter_trees()
	_scatter_rocks()
	_build_horizon()
	_batch("WeatheredMasonry", _unit_box, _stone, _masonry, _masonry_colors)


func _build_curve(curve: Curve2D, points: Array) -> void:
	curve.bake_interval = 0.8
	for i in points.size():
		var previous: Vector2 = points[maxi(i - 1, 0)]
		var next: Vector2 = points[mini(i + 1, points.size() - 1)]
		var tangent := (next - previous) * 0.14
		curve.add_point(points[i], -tangent, tangent)


func ground_at(offset: Vector2) -> Vector3:
	var point := origin + Vector3(offset.x, 0, offset.y)
	point.y = terrain.data.get_height(point)
	return point


func _paint_route(curve: Curve2D, width: float) -> void:
	for point in curve.get_baked_points():
		var erosion := 0.27 * sin(point.x * 0.6 + point.y * 0.34)
		_paint_gravel(point, width + erosion)


func _paint_gravel(at: Vector2, radius: float) -> void:
	var step := terrain.vertex_spacing
	var world := Vector2(origin.x, origin.z) + at
	var cell := Vector2i((world / step).floor())
	var reach := ceili((radius + 1.3) / step)
	for x in range(cell.x - reach, cell.x + reach + 1):
		for z in range(cell.y - reach, cell.y + reach + 1):
			var grid := Vector2i(x, z)
			var sample := Vector2(grid) * step
			var blend := smoothstep(radius - 0.65, radius + 1.0, world.distance_to(sample))
			if blend > 0.91 or blend >= float(_painted.get(grid, 1.0)):
				continue
			var point := Vector3(sample.x, 0, sample.y)
			if terrain.data.get_control_hole(point):
				continue
			_painted[grid] = blend
			# The terrain's existing grass particles omit exposed stone texture 0.
			terrain.data.set_control_auto(point, false)
			terrain.data.set_control_base_id(point, 0)
			terrain.data.set_control_overlay_id(point, 1)
			terrain.data.set_control_blend(point, blend)
			var warmth := 0.04 * sin(sample.x * 0.19 + sample.y * 0.32)
			var dry_stone := Color(0.86 + warmth, 0.75 + warmth, 0.65 + warmth, 0.83)
			terrain.data.set_color(point, dry_stone.lerp(Color(1, 1, 1, 0.5), blend))


func _build_tower() -> void:
	var tower := Node3D.new()
	tower.name = "RidgeWatchtower"
	tower.position = ground_at(TOWER)
	add_child(tower)
	const SECTIONS := 18
	const RADIUS := 4.35
	const COURSE := 0.66
	const WALL_HEIGHTS := [14, 14, 15, 16, 16, 17, 17, 16, 14, 13, 12, 12, 13, 15, 16, 18, 18, 16]
	var entrance := Vector2i(4, 5)
	for row in 18:
		for i in SECTIONS:
			if row < 6 and (i == entrance.x or i == entrance.y):
				continue
			if row in [8, 9, 10] and i in [0, 7, 13]:
				continue
			if row >= WALL_HEIGHTS[i]:
				continue
			var angle := TAU * (i + (0.0 if row < 6 else 0.19 * (row % 2))) / SECTIONS
			var radial := Vector3(cos(angle), 0, sin(angle))
			var center := tower.position + radial * (RADIUS + _rng.randf_range(-0.08, 0.08))
			center.y += row * COURSE - 0.45
			_add_stone(center, Vector3(1.55, 0.64, _rng.randf_range(0.96, 1.22)), -angle - PI / 2)
			if row == 0:
				var wall_height: float = WALL_HEIGHTS[i] * COURSE
				var collision_center := center - tower.position + Vector3.UP * ((wall_height - COURSE) * 0.5)
				_solid_box(tower, collision_center, Vector3(1.56, wall_height, 1.05), -angle - PI / 2)
	# A lintel and two jambs mark the walk-in opening on the trail side.
	_add_stone(tower.position + Vector3(0, 3.35, 4.43), Vector3(3.15, 0.63, 1.28), 0.0)
	_solid_box(tower, Vector3(0, 3.35, 4.43), Vector3(3.15, 0.63, 1.05), 0.0)
	_banner(tower, Vector3(-2.7, 7.1, 3.75), 1.45, 3.1)
	_lantern(tower, Vector3(2.55, 2.15, 4.42))
	_add_stone(tower.position + Vector3(-2.9, 0.35, -0.6), Vector3(2.0, 0.63, 0.80), 0.17)
	_add_stone(tower.position + Vector3(2.4, 0.8, -2.4), Vector3(1.75, 1.3, 1.15), 0.38)


func _build_lookout() -> void:
	var lookout := Node3D.new()
	lookout.name = "ValleyLookout"
	lookout.position = ground_at(LOOKOUT)
	add_child(lookout)
	var previous := Vector3.ZERO
	for i in 10:
		var angle := lerpf(1.45, 4.24, float(i) / 9.0)
		var at := LOOKOUT + Vector2(cos(angle), sin(angle)) * 4.9
		var footing := ground_at(at)
		var yaw := -angle - PI / 2
		for row in 3:
			_add_stone(footing + Vector3.UP * (0.29 + row * 0.35), Vector3(1.47, 0.37, 0.82), yaw)
		_solid_box(lookout, footing - lookout.position + Vector3.UP * 0.63, Vector3(1.48, 1.2, 0.79), yaw)
		if i % 3 == 0:
			_add_stone(footing + Vector3.UP * 1.18, Vector3(0.97, 0.34, 0.93), yaw)
		previous = footing
	_add_stone(previous + Vector3.UP * 1.2, Vector3(0.82, 0.22, 0.83), 0.15)
	_lantern(lookout, previous - lookout.position + Vector3.UP * 1.42)
	_add_stone(lookout.position + Vector3(-1.7, 0.41, 0.65), Vector3(0.65, 0.57, 2.0), -0.2)


func _build_wayfinding() -> void:
	var waymarker := Node3D.new()
	waymarker.name = "TrailFork"
	waymarker.position = ground_at(Vector2(-13, 25))
	add_child(waymarker)
	_mesh(waymarker, _unit_box, _wood, Transform3D(Basis.IDENTITY.scaled(Vector3(0.19, 2.65, 0.21)), Vector3.UP * 1.27))
	for sign_data in [[Vector3(-0.46, 2.16, 0), "‹ 观景台", -0.09], [Vector3(0.38, 1.69, 0), "哨塔 ›", 0.10]]:
		var board := Node3D.new()
		board.position = sign_data[0]
		board.rotation.z = sign_data[2]
		waymarker.add_child(board)
		_mesh(board, _unit_box, _wood, Transform3D(Basis.IDENTITY.scaled(Vector3(1.36, 0.34, 0.15)), Vector3.ZERO))
		var words := Label3D.new()
		words.text = sign_data[1]
		words.font_size = 38
		words.pixel_size = 0.0058
		words.outline_size = 0
		words.modulate = Color("#e0c297")
		words.position.z = 0.08
		board.add_child(words)
	for offset in [Vector2(-13, 10), Vector2(-14, -22), Vector2(2, -43), Vector2(15, -66), Vector2(-25, 40)]:
		var point := ground_at(offset)
		_add_stone(point + Vector3.UP * 0.27, Vector3(0.55, 0.54, 0.5), _rng.randf_range(0, PI))
		_add_stone(point + Vector3.UP * 0.58, Vector3(0.32, 0.17, 0.3), _rng.randf_range(0, PI))


func _banner(parent: Node3D, center: Vector3, width: float, height: float) -> void:
	var cloth := SurfaceTool.new()
	cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in 13:
		for column in 9:
			var u := float(column) / 8
			var v := float(row) / 12
			cloth.add_vertex(center + Vector3((u - 0.5) * width,
				-v * (height - 0.65 * (1.0 - absf(2.0 * u - 1.0))), 0.12 + 0.16 * sin(u * TAU * 2 - v * 1.4)))
	for row in 12:
		for column in 8:
			var a := row * 9 + column
			for index in [a, a + 9, a + 1, a + 1, a + 9, a + 10]:
				cloth.add_index(index)
	cloth.generate_normals()
	_mesh(parent, cloth.commit(), _cloth, Transform3D.IDENTITY)
	_mesh(parent, _unit_box, _wood, Transform3D(Basis.IDENTITY.scaled(Vector3(width + 0.25, 0.095, 0.09)), center))


func _lantern(parent: Node3D, center: Vector3) -> void:
	var amber := StandardMaterial3D.new()
	amber.albedo_color = Color("#b85d24")
	amber.emission_enabled = true
	amber.emission = Color("#ff9e4c")
	amber.emission_energy_multiplier = 2.0
	_mesh(parent, _unit_box, amber, Transform3D(Basis.IDENTITY.scaled(Vector3(0.23, 0.31, 0.23)), center))
	for offset_y in [-0.18, 0.18]:
		_mesh(parent, _unit_box, _wood, Transform3D(Basis.IDENTITY.scaled(Vector3(0.32, 0.1, 0.32)), center + Vector3.UP * offset_y))
	var light := OmniLight3D.new()
	light.position = center
	light.light_color = Color("#ffad67")
	light.light_energy = 0.75
	light.omni_range = 6.0
	parent.add_child(light)


func _scatter_trees() -> void:
	var transforms: Array[Transform3D] = []
	var planted: Array[Vector2] = []
	for grove in GROVES:
		var count := 0
		for attempt in 35:
			if count >= 7:
				break
			var at: Vector2 = grove + Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * 24
			if not _clear_of_route(at, 8.0) or at.length() < 27:
				continue
			if planted.any(func(other: Vector2) -> bool: return other.distance_squared_to(at) < 43.0):
				continue
			var point := ground_at(at)
			if not point.is_finite() or terrain.data.get_normal(point).y < 0.73:
				continue
			var scale_factor := _rng.randf_range(0.77, 1.46)
			point.y -= TREE.get_aabb().position.y * scale_factor + 0.17
			var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * scale_factor)
			transforms.append(Transform3D(basis, point))
			planted.append(at)
			count += 1
			_solid_box(self, point + Vector3.UP * 1.65, Vector3(0.66, 3.3, 0.66) * scale_factor, 0.0)
	_batch("RidgeWoodland", TREE, null, transforms)


func _scatter_rocks() -> void:
	var groups := [[], [], []]
	for attempt in 160:
		var at := Vector2(_rng.randf_range(-94, 91), _rng.randf_range(-115, 119))
		if not _clear_of_route(at, 4.4) or at.length() < 21:
			continue
		var point := ground_at(at)
		if not point.is_finite():
			continue
		var variant := attempt % ROCKS.size()
		var big := attempt % 5 == 0 and _clear_of_route(at, 7.5)
		var scale_factor := _rng.randf_range(0.73, 1.39) if big else _rng.randf_range(0.21, 0.56)
		var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(1.19, 0.74, 0.91) * scale_factor)
		groups[variant].append(Transform3D(basis, point))
	for kind in ROCKS.size():
		var source: Node = ROCKS[kind].instantiate()
		var visual := source.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var transforms: Array[Transform3D] = []
		for placement: Transform3D in groups[kind]:
			var bounds := visual.mesh.get_aabb()
			var point := placement.origin
			var footing := minf(point.y, terrain.data.get_height(point + placement.basis.x * bounds.size.x * 0.35))
			footing = minf(footing, terrain.data.get_height(point - placement.basis.x * bounds.size.x * 0.35))
			footing = minf(footing, terrain.data.get_height(point + placement.basis.z * bounds.size.z * 0.35))
			footing = minf(footing, terrain.data.get_height(point - placement.basis.z * bounds.size.z * 0.35))
			placement.origin.y = lerpf(point.y, footing, 0.53) - bounds.position.y * placement.basis.y.length() * 0.55
			transforms.append(placement)
			if placement.basis.y.length() > 0.53:
				var scale_3d := placement.basis.get_scale()
				var core := (bounds.size * scale_3d) * Vector3(0.65, 0.75, 0.65)
				var yaw := placement.basis.orthonormalized().get_euler().y
				_solid_box(self, placement * bounds.get_center(), core, yaw)
		_batch("RidgeScree%d" % kind, visual.mesh, _stone, transforms)
		source.free()


func _build_horizon() -> void:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var corner := playable_bounds.position - Vector2(16, 16)
	var east := Vector2(playable_bounds.end.x + 3100, corner.y)
	var south := Vector2(corner.x, playable_bounds.end.y + 2100)
	_build_range("NorthHorizon", corner - Vector2(850, 0), east, Vector2.UP, material, 501)
	_build_range("WestHorizon", corner, south, Vector2.LEFT, material, 812)


func _build_range(label: String, start: Vector2, finish: Vector2, outward: Vector2, material: Material, seed: int) -> void:
	const ACROSS := 180
	const DEPTH := 47
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.frequency = 0.0026
	noise.fractal_octaves = 4
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in DEPTH + 1:
		var depth := float(row) / DEPTH
		for column in ACROSS + 1:
			var along := float(column) / ACROSS
			var at := start.lerp(finish, along) + outward * depth * 1850.0
			var folds := noise.get_noise_2dv(at)
			var spur := sin(along * 45.0 + 1.1 * cos(along * 22.0)) * 0.5 + 0.5
			var rise := smoothstep(0.0, 0.29, depth) * (1.0 - smoothstep(0.76, 1.3, depth))
			var ridge := (42.0 + 157.0 * pow(spur, 1.7) + folds * 180.0) * rise
			var mountains := smoothstep(0.22, 0.78, depth) * (62 + absf(folds) * 280)
			var y := ridge + mountains - 6.0
			var color := Color("#405c4e").lerp(Color("#8a9fb2"), pow(depth, 0.6))
			color = color.darkened(maxf(0.0, 0.26 * (1.0 - spur) * rise + folds * 0.23))
			mesh.set_color(color)
			mesh.add_vertex(Vector3(at.x, y, at.y))
	for row in DEPTH:
		for column in ACROSS:
			var a := row * (ACROSS + 1) + column
			var b := a + ACROSS + 1
			for index in [a, a + 1, b, a + 1, b + 1, b]:
				mesh.add_index(index)
	var range_visual := MeshInstance3D.new()
	range_visual.name = label
	range_visual.mesh = mesh.commit()
	range_visual.material_override = material
	range_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(range_visual)


func _clear_of_route(at: Vector2, clearance: float) -> bool:
	return _road.get_closest_point(at).distance_to(at) > clearance and +		_lookout_path.get_closest_point(at).distance_to(at) > clearance and +		at.distance_to(TOWER) > clearance + 6.0 and at.distance_to(LOOKOUT) > clearance + 4.0


func _add_stone(center: Vector3, size: Vector3, yaw: float) -> void:
	var basis := Basis(Vector3.UP, yaw + _rng.randf_range(-0.025, 0.025)).scaled_local(size)
	_masonry.append(Transform3D(basis, center))
	var value := _rng.randf_range(0.69, 1.0)
	_masonry_colors.append(Color(value, value, value * _rng.randf_range(0.93, 1.0)))


func _mesh(parent: Node3D, mesh: Mesh, material: Material, placement: Transform3D) -> void:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	visual.transform = placement
	parent.add_child(visual)


func _solid_box(parent: Node3D, center: Vector3, size: Vector3, yaw: float) -> void:
	var body := StaticBody3D.new()
	body.position = center
	body.rotation.y = yaw
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)


func _batch(batch_name: String, mesh: Mesh, material: Material, placements: Array[Transform3D], colors: Array[Color] = []) -> void:
	var batch := MultiMeshInstance3D.new()
	batch.name = batch_name
	batch.material_override = material
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_colors = not colors.is_empty()
	instances.mesh = mesh
	instances.instance_count = placements.size()
	for index in placements.size():
		instances.set_instance_transform(index, placements[index])
		if instances.use_colors:
			instances.set_instance_color(index, colors[index])
	batch.multimesh = instances
	add_child(batch)
