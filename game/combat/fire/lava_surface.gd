extends RefCounted
## Compact-support density field + marching tetrahedra. Simulation samples are
## never drawn individually. This builder runs off the main thread.

const CORNERS := [Vector3i(0,0,0), Vector3i(1,0,0), Vector3i(1,1,0), Vector3i(0,1,0),
	Vector3i(0,0,1), Vector3i(1,0,1), Vector3i(1,1,1), Vector3i(0,1,1)]
const TETS := [[0,5,1,6], [0,1,2,6], [0,2,3,6], [0,3,7,6], [0,7,4,6], [0,4,5,6]]
const ISO := 0.65
var _field: Dictionary
var _heat: Dictionary
var _vertices: PackedVector3Array
var _normals: PackedVector3Array
var _uv2: PackedVector2Array
var _indices: PackedInt32Array
var _edge_cache: Dictionary
var _step: float
var build_milliseconds := 0.0

func build(samples: Array[Dictionary], step: float) -> Array:
	var started := Time.get_ticks_usec()
	_step = step
	var work_budget := maxf(240000.0, samples.size() * 800.0)
	# Bound work even for maximum debug radius/spread and minimum voxel size.
	# Adaptive coarsening preserves the complete surface rather than dropping
	# triangles or allowing a multi-million-cell worker to stall shutdown.
	for attempt in 10:
		var estimated_work := 0.0
		for sample in samples:
			var extent := _extent(sample)
			var dimensions := (extent * 2.0 / _step).ceil() + Vector3.ONE * 3.0
			estimated_work += dimensions.x * dimensions.y * dimensions.z
		if estimated_work <= work_budget:
			break
		_step *= maxf(1.05, pow(estimated_work / work_budget, 1.0 / 3.0))
	_field = {}
	_heat = {}
	_vertices = PackedVector3Array()
	_normals = PackedVector3Array()
	_uv2 = PackedVector2Array()
	_indices = PackedInt32Array()
	_edge_cache = {}
	# Coalesce samples occupying the same voxel, so resting deposits do not
	# become more expensive or inflate indefinitely with emission rate.
	var compact := {}
	for sample in samples:
		var cell := Vector3i((sample.position / _step).floor())
		var key := Vector4i(cell.x, cell.y, cell.z, 1 if sample.flatten else 0)
		var weight: float = maxf(0.00001, pow(sample.radius, 2.0 if sample.flatten else 3.0))
		if not compact.has(key):
			compact[key] = sample.duplicate()
			compact[key].weight = weight
		else:
			var merged: Dictionary = compact[key]
			merged.heat = (merged.heat * merged.weight + sample.heat * weight) / (merged.weight + weight)
			merged.weight += weight
			if sample.radius > merged.radius:
				merged.radius = sample.radius
				merged.position = sample.position
	for sample in compact.values():
		_splat(sample)
	var cells := {}
	for key in _field:
		if (_field[key] as Vector4).w < ISO:
			continue
		for corner in CORNERS:
			cells[key - corner] = true
	for cell: Vector3i in cells:
		var points: Array[Vector3i] = []
		var flags: Array[bool] = []
		var count := 0
		for corner in CORNERS:
			var point: Vector3i = cell + corner
			points.append(point)
			var is_inside := _density(point) >= ISO
			flags.append(is_inside)
			if is_inside:
				count += 1
		if count == 0 or count == 8:
			continue
		for tet in TETS:
			var inside: Array[Vector3i] = []
			var outside: Array[Vector3i] = []
			for index in tet:
				var point := points[index]
				if flags[index]:
					inside.append(point)
				else:
					outside.append(point)
			if inside.size() == 1:
				_triangle(_edge(inside[0], outside[0]), _edge(inside[0], outside[1]), _edge(inside[0], outside[2]))
			elif inside.size() == 3:
				_triangle(_edge(outside[0], inside[0]), _edge(outside[0], inside[2]), _edge(outside[0], inside[1]))
			elif inside.size() == 2:
				var a := _edge(inside[0], outside[0])
				var b := _edge(inside[0], outside[1])
				var c := _edge(inside[1], outside[0])
				var d := _edge(inside[1], outside[1])
				_triangle(a, b, c)
				_triangle(b, d, c)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_TEX_UV2] = _uv2
	arrays[Mesh.ARRAY_INDEX] = _indices
	build_milliseconds = (Time.get_ticks_usec() - started) / 1000.0
	return arrays

func _extent(sample: Dictionary) -> Vector3:
	# Conservative support guarantees a visible isosurface even for sub-voxel
	# spray. Its displayed minimum size is controlled by the surface precision.
	var radius: float = maxf(sample.radius * 1.65, _step * 2.6)
	var extent := Vector3.ONE * radius
	if sample.flatten:
		extent.y = maxf(_step * 2.6, radius * 0.20)
	return extent

func _splat(sample: Dictionary) -> void:
	if sample.radius < 0.001:
		return
	var position: Vector3 = sample.position
	var extent := _extent(sample)
	var low := Vector3i(((position - extent) / _step).floor())
	var high := Vector3i(((position + extent) / _step).ceil())
	var inv := Vector3.ONE / extent
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for z in range(low.z, high.z + 1):
				var key := Vector3i(x, y, z)
				var offset := Vector3(key) * _step - position
				var q := (offset * inv).length_squared()
				if q >= 1.0:
					continue
				var kernel := (1.0 - q) * (1.0 - q)
				var weight := kernel * (1.0 - q)
				var normal := offset * inv * inv * (6.0 * kernel)
				_field[key] = _field.get(key, Vector4.ZERO) + Vector4(normal.x, normal.y, normal.z, weight)
				_heat[key] = float(_heat.get(key, 0.0)) + float(sample.heat) * weight

func _density(point: Vector3i) -> float:
	return (_field.get(point, Vector4.ZERO) as Vector4).w

func _edge(a: Vector3i, b: Vector3i) -> int:
	# In this fixed tetrahedralization every grid/face/body edge has a unique
	# doubled midpoint. Reuse edge vertices instead of remeshing each triangle.
	var key := a + b
	if _edge_cache.has(key):
		return _edge_cache[key]
	var fa: Vector4 = _field.get(a, Vector4.ZERO)
	var fb: Vector4 = _field.get(b, Vector4.ZERO)
	var t := clampf((ISO - fa.w) / (fb.w - fa.w), 0.0, 1.0)
	var gradient := fa.lerp(fb, t)
	var normal := Vector3(gradient.x, gradient.y, gradient.z).normalized()
	var heat_a := float(_heat.get(a, 0.0)) / maxf(fa.w, 0.0001)
	var heat_b := float(_heat.get(b, 0.0)) / maxf(fb.w, 0.0001)
	var index := _vertices.size()
	_edge_cache[key] = index
	_vertices.append(Vector3(a).lerp(Vector3(b), t) * _step)
	_normals.append(normal)
	_uv2.append(Vector2(lerpf(heat_a, heat_b, t), 0.0))
	return index

func _triangle(a: int, b: int, c: int) -> void:
	var ab := _vertices[b] - _vertices[a]
	var ac := _vertices[c] - _vertices[a]
	if ab.cross(ac).dot(_normals[a] + _normals[b] + _normals[c]) > 0.0:
		var swap := b
		b = c
		c = swap
	_indices.append(a)
	_indices.append(b)
	_indices.append(c)
