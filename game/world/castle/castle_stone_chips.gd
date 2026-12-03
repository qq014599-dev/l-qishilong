extends MultiMeshInstance3D
## Small visual fragments share one mesh and settle without rigid bodies.
const CAPACITY := 384
const SPAWN_BUDGET := 96

class Chip:
	var position: Vector3
	var velocity: Vector3
	var rotation: Vector3
	var spin: Vector3
	var size: float

var _moving: Dictionary = {}
var _next_slot := 0
var _spawned := 0
var _random := RandomNumberGenerator.new()

func _ready() -> void:
	_random.seed = 62491
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = _make_stone_mesh()
	multimesh.instance_count = CAPACITY
	multimesh.visible_instance_count = 0

func _make_stone_mesh() -> ArrayMesh:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(material)
	tool.set_smooth_group(-1)
	var top := Vector3(-0.12, 0.5, 0.08)
	var bottom := Vector3(0.16, -0.46, -0.1)
	var rim := [Vector3(0.56, 0.09, 0.03), Vector3(-0.1, -0.04, 0.49),
		Vector3(-0.49, -0.14, -0.08), Vector3(0.08, 0.12, -0.59)]
	for i in rim.size():
		var next := (i + 1) % rim.size()
		for vertex in [top, rim[i], rim[next], bottom, rim[next], rim[i]]:
			tool.add_vertex(vertex)
	tool.generate_normals()
	return tool.commit()

func scatter(origin: Vector3, spread: Vector3, size: float, launch: Vector3, count: int, scorched: bool) -> void:
	var spawn_count := mini(count, SPAWN_BUDGET - _spawned)
	if spawn_count <= 0:
		return
	var visible_count := multimesh.visible_instance_count
	var tone := Color(0.36, 0.31, 0.25) if scorched else Color(0.56, 0.51, 0.43)
	for i in spawn_count:
		var slot := _next_slot
		_next_slot = (_next_slot + 1) % CAPACITY
		var chip := Chip.new()
		chip.size = size * _random.randf_range(0.5, 1.4)
		chip.position = origin + _scatter_vector() * spread * 0.32
		chip.position.y = maxf(chip.position.y, chip.size * 0.6)
		chip.velocity = launch * _random.randf_range(0.7, 1.4) + _scatter_vector() * 4.0 + Vector3.UP * 2.6
		chip.rotation = _scatter_vector() * PI
		chip.spin = _scatter_vector() * 9.0
		_moving[slot] = chip
		multimesh.set_instance_color(slot, tone.darkened(_random.randf_range(0.0, 0.3)))
		_draw_chip(slot, chip)
		visible_count = maxi(visible_count, slot + 1)
	multimesh.visible_instance_count = visible_count
	_spawned += spawn_count

func _scatter_vector() -> Vector3:
	return Vector3(_random.randf_range(-1.0, 1.0), _random.randf_range(-1.0, 1.0), _random.randf_range(-1.0, 1.0))

func _draw_chip(slot: int, chip: Chip) -> void:
	var basis := Basis.from_euler(chip.rotation).scaled(Vector3.ONE * chip.size)
	multimesh.set_instance_transform(slot, Transform3D(basis, chip.position))

func advance(delta: float) -> void:
	_spawned = 0
	for slot in _moving.keys():
		var chip: Chip = _moving[slot]
		chip.velocity.y -= 12.0 * delta
		chip.position += chip.velocity * delta
		chip.rotation += chip.spin * delta
		var floor_height := chip.size * 0.5
		if chip.position.y <= floor_height:
			chip.position.y = floor_height
			_moving.erase(slot)
		_draw_chip(slot, chip)

func clear() -> void:
	_moving.clear()
	_next_slot = 0
	_spawned = 0
	multimesh.visible_instance_count = 0
