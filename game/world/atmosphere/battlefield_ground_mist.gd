extends Node3D
## Compatibility-renderer ground haze: a few terrain-anchored, noise-masked
## billboards suggest drifting mist; these are not volumetric fog or light rays.
## The atmosphere controller owns the clock and calls advance only when active.

const CARD_COLUMNS := 6
const CARD_ROWS := 4
const CARD_COUNT := CARD_COLUMNS * CARD_ROWS
const CELL_SPACING := 22.0
const MIST_SHADER := preload("res://game/world/atmosphere/shaders/battlefield_ground_mist.gdshader")

var enabled := false
var update_count := 0
var visuals: MultiMeshInstance3D

var _world: Node
var _terrain: Node
var _material: ShaderMaterial
var _opacity := 0.10
var _height := 2.8
var _speed := 0.5
var _density := 1.0
var _altitude := 0.0
var _range := 66.0
var _spacing := CELL_SPACING
var _falloff := 0.0
var _noise_scale := 1.0
var _softness := 0.84
var _wind_angle := -22.0
var _color := Color(0.78,0.71,0.56)
var _elapsed := 0.0
var _grid_center := Vector2i.ZERO
var _has_layout := false
var _layout_dirty := true
var _ground_cache: Dictionary = {}


func setup(world: Node) -> void:
	_world = world
	_terrain = _find_terrain()
	_ground_cache.clear()
	_has_layout = false
	_layout_dirty = true
	if not is_instance_valid(visuals):
		_material = ShaderMaterial.new()
		_material.shader = MIST_SHADER
		var card := QuadMesh.new()
		card.size = Vector2.ONE
		var cards := MultiMesh.new()
		cards.transform_format = MultiMesh.TRANSFORM_3D
		cards.use_custom_data = true
		cards.mesh = card
		cards.instance_count = CARD_COUNT
		cards.visible_instance_count = 0
		visuals = MultiMeshInstance3D.new()
		visuals.name = "TerrainMistCards"
		visuals.multimesh = cards
		visuals.material_override = _material
		visuals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visuals.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		# Shader yaw can turn the full card width into its local Z direction.
		visuals.extra_cull_margin = 28.0
		add_child(visuals)
		visuals.top_level = true
		visuals.transform = Transform3D.IDENTITY
	visible = false
	visuals.visible = false
	_apply_material_settings()
	set_process(false)
	set_physics_process(false)


func configure(active: bool, settings: Dictionary) -> void:
	var next_height := clampf(float(settings.get("mist_height", _height)), 0.2, 30.0)
	var next_altitude := clampf(float(settings.get("mist_altitude",_altitude)),-5.0,50.0)
	var next_range := clampf(float(settings.get("mist_range",_range)),20.0,240.0)
	if not is_equal_approx(next_height, _height) or not is_equal_approx(next_altitude,_altitude):
		_layout_dirty = true
	if not is_equal_approx(next_range,_range):
		# Grid keys now refer to different world positions; old heights are invalid.
		_ground_cache.clear()
		_layout_dirty = true
	_height = next_height
	_altitude = next_altitude
	_range = next_range
	_spacing = _range/3.0
	_opacity = clampf(float(settings.get("mist_opacity", _opacity)), 0.0, 1.0)
	_density = clampf(float(settings.get("mist_density",_density)),0.0,5.0)
	_falloff = clampf(float(settings.get("mist_height_falloff",_falloff)),0.0,8.0)
	_noise_scale = clampf(float(settings.get("mist_noise_scale",_noise_scale)),0.1,4.0)
	_softness = clampf(float(settings.get("mist_softness",_softness)),0.1,1.0)
	_wind_angle = float(settings.get("mist_wind_angle",_wind_angle))
	_speed = clampf(float(settings.get("mist_speed", _speed)), 0.0, 4.0)
	_color = settings.get("fog_color",_color)
	enabled = active and _density>0.0 and _opacity>0.0
	_apply_material_settings()
	visible = enabled and _has_layout
	if is_instance_valid(visuals):
		visuals.visible = visible
		visuals.extra_cull_margin = 28.0*_range/66.0
	# No terrain queries, per-card edits, or self-driven processing on disable.


func advance(delta: float, anchor: Vector3) -> void:
	if not enabled or not is_instance_valid(visuals) or not anchor.is_finite():
		return
	if not is_instance_valid(_terrain) or _terrain.is_queued_for_deletion():
		var next_terrain := _find_terrain()
		if is_instance_valid(next_terrain) and not next_terrain.is_queued_for_deletion():
			_terrain = next_terrain
			_ground_cache.clear()
			_layout_dirty = true
	update_count += 1
	_elapsed += maxf(delta, 0.0)
	_material.set_shader_parameter("elapsed_time", _elapsed)
	_material.set_shader_parameter("field_center", Vector2(anchor.x, anchor.z))
	var center := Vector2i(roundi(anchor.x / _spacing), roundi(anchor.z / _spacing))
	if not _has_layout or _layout_dirty or center != _grid_center:
		_grid_center = center
		_rebuild_layout()
	visible = true
	visuals.visible = true


func get_card_count() -> int:
	return visuals.multimesh.instance_count if is_instance_valid(visuals) else 0


func _apply_material_settings() -> void:
	if _material == null:
		return
	_material.set_shader_parameter("mist_opacity", _opacity)
	_material.set_shader_parameter("mist_density", _density)
	_material.set_shader_parameter("height_falloff", _falloff)
	_material.set_shader_parameter("noise_scale", _noise_scale)
	_material.set_shader_parameter("edge_softness", _softness)
	_material.set_shader_parameter("field_extent", Vector2(_range,_range*2.0/3.0))
	_material.set_shader_parameter("wind_direction", Vector2.from_angle(deg_to_rad(_wind_angle))*0.032311)
	_material.set_shader_parameter("mist_speed", _speed)
	_material.set_shader_parameter("mist_color", _color)


func _find_terrain() -> Node:
	if not is_instance_valid(_world):
		return null
	# Standalone scenes can provide a flat ground height sampler.
	var flat := _world.get_node_or_null("FlatGrass")
	if flat != null:
		return flat
	return _world.get_node_or_null("Terrain3D")


func _ground_height(point: Vector3) -> float:
	if not is_instance_valid(_terrain) or _terrain.is_queued_for_deletion():
		_terrain = _find_terrain()
	if not is_instance_valid(_terrain):
		return NAN
	if _terrain.has_method("get_ground_height"):
		return float(_terrain.call("get_ground_height", point))
	var data: Object = _terrain.get("data")
	if data != null and data.has_method("get_height"):
		return float(data.call("get_height", point))
	return NAN


func _rebuild_layout() -> void:
	var retained_heights: Dictionary = {}
	for index in CARD_COUNT:
		var column := index % CARD_COLUMNS
		var row := floori(float(index) / float(CARD_COLUMNS))
		var cell := _grid_center + Vector2i(column - 3, row - 2)
		# Cell-derived variation is stable across movement and repeated toggles.
		var seed_value := posmod((cell.x * 73856093) ^ (cell.y * 19349663), 10007)
		var seed := float(seed_value) / 10007.0
		var jitter := Vector2(sin(seed * TAU), cos(seed * TAU * 1.7)) * _spacing * 0.16
		var point := Vector3((float(cell.x) + 0.5) * _spacing + jitter.x, 0.0,
			(float(cell.y) + 0.5) * _spacing + jitter.y)
		var ground: float
		if _ground_cache.has(cell):
			ground = float(_ground_cache[cell])
		else:
			ground = _ground_height(point)
		retained_heights[cell] = ground
		var card_height := _height * lerpf(0.85, 1.15, seed)
		var width := lerpf(34.0, 50.0, seed)*_range/66.0
		# Outside a Terrain3D region its height is NaN: hide that slot, and keep
		# NaNs out of MultiMesh transforms instead of floating haze at sea level.
		var density := lerpf(0.78, 1.0, seed) if is_finite(ground) else 0.0
		point.y = (ground if is_finite(ground) else 0.0) + _altitude + card_height * 0.5 + 0.04
		var basis := Basis.IDENTITY.scaled(Vector3(width, card_height, 1.0))
		visuals.multimesh.set_instance_transform(index, Transform3D(basis, point))
		visuals.multimesh.set_instance_custom_data(index, Color(seed, density, 0.0, 1.0))
	_ground_cache = retained_heights
	visuals.multimesh.visible_instance_count = CARD_COUNT
	_layout_dirty = false
	_has_layout = true
