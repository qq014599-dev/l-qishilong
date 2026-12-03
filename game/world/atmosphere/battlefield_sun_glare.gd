extends CanvasLayer
## Lightweight backlight glare for Compatibility; this is not volumetric lighting.
## The atmosphere owner calls advance() from physics, where occlusion queries are safe.

const GLARE_SHADER: Shader = preload("res://game/world/atmosphere/shaders/battlefield_sun_glare.gdshader")
const DEFAULT_SUN_COLOR := Color(1.0, 0.86, 0.63)
const OCCLUSION_INTERVAL := 0.1
const OFFSCREEN_MARGIN := 0.16

var visibility_weight := 0.0
var _sun: DirectionalLight3D
var _camera: Camera3D
var _active := false
var _strength := 0.18
var _sun_color := DEFAULT_SUN_COLOR
var _rect: ColorRect
var _material: ShaderMaterial
var _occlusion_weight := 0.0
var _occlusion_target := 0.0
var _occlusion_remaining := 0.0
var _update_count := 0


func _init() -> void:
	layer = 0
	visible = false


func _ready() -> void:
	_build_overlay()
	set_process(false)
	set_physics_process(false)


func setup(sun: DirectionalLight3D) -> void:
	_sun = sun
	_build_overlay()
	_reset_visibility()


func configure(active: bool, settings: Dictionary) -> void:
	_strength = clampf(float(settings.get(&"rays_strength", 0.18)), 0.0, 1.0)
	var color: Variant = settings.get(&"rays_color",settings.get(&"sun_color",DEFAULT_SUN_COLOR))
	_sun_color = color if color is Color else DEFAULT_SUN_COLOR
	var was_active := _active
	_active = active and _strength > 0.0
	if not _active or not was_active:
		_reset_visibility()
	if _material != null:
		_material.set_shader_parameter(&"rays_strength", _strength)
		_material.set_shader_parameter(&"sun_color", _sun_color)


func advance(delta: float) -> void:
	# No projection, physics query, or shader update while switched off.
	if not _active:
		return
	_update_count += 1
	var camera := get_viewport().get_camera_3d()
	if camera != _camera:
		_reset_visibility()
		_camera = camera
	if not is_sun_in_front(camera):
		_reset_visibility()
		return
	var viewport_rect := get_viewport().get_visible_rect()
	var viewport_size := viewport_rect.size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		_reset_visibility()
		return
	# DirectionalLight3D emits along -Z, so its +Z points toward the real sun.
	var sun_direction := _sun.global_basis.z.normalized()
	var origin := camera.get_camera_transform().origin
	var projected := camera.unproject_position(origin + sun_direction * 1000.0)
	if not is_finite(projected.x) or not is_finite(projected.y):
		_reset_visibility()
		return
	var sun_uv := (projected - viewport_rect.position) / viewport_size
	var outside := maxf(maxf(-sun_uv.x, sun_uv.x - 1.0), maxf(-sun_uv.y, sun_uv.y - 1.0))
	var screen_weight := 1.0 - smoothstep(0.0, OFFSCREEN_MARGIN, maxf(outside, 0.0))
	if screen_weight <= 0.0:
		_reset_visibility()
		return
	var safe_delta := maxf(delta, 0.0)
	_occlusion_remaining -= safe_delta
	if _occlusion_remaining <= 0.0:
		var ray_distance := clampf(camera.far, 2000.0, 10000.0)
		var query := PhysicsRayQueryParameters3D.create(origin, origin + sun_direction * ray_distance, 1)
		# A mounted/first-person camera can sit inside its own coarse capsule.
		# Keep terrain/walls as occluders, but never let that invisible owner
		# suppress the sun. Rebuild this tiny list when the active camera changes.
		var excluded: Array[RID] = []
		var ancestor: Node = camera.get_parent()
		while ancestor != null:
			if ancestor is CollisionObject3D:
				excluded.append(ancestor.get_rid())
			ancestor = ancestor.get_parent()
		query.exclude = excluded
		query.collide_with_areas = false
		query.hit_from_inside = true
		_occlusion_target = 1.0 if camera.get_world_3d().direct_space_state.intersect_ray(query).is_empty() else 0.0
		_occlusion_remaining = OCCLUSION_INTERVAL
	# Covering the sun fades faster than uncovering it, limiting glare behind walls.
	var response := 30.0 if _occlusion_target < _occlusion_weight else 7.0
	_occlusion_weight = lerpf(_occlusion_weight, _occlusion_target, 1.0 - exp(-safe_delta * response))
	visibility_weight = screen_weight * _occlusion_weight
	visible = visibility_weight > 0.001
	if not visible:
		return
	_material.set_shader_parameter(&"sun_uv", sun_uv.clamp(Vector2(-OFFSCREEN_MARGIN, -OFFSCREEN_MARGIN), Vector2.ONE * (1.0 + OFFSCREEN_MARGIN)))
	_material.set_shader_parameter(&"aspect_ratio", viewport_size.x / viewport_size.y)
	_material.set_shader_parameter(&"visibility_weight", visibility_weight)


func is_sun_in_front(camera: Camera3D) -> bool:
	if not is_instance_valid(camera) or not is_instance_valid(_sun):
		return false
	if not camera.is_inside_tree() or not _sun.is_inside_tree():
		return false
	return (-camera.get_camera_transform().basis.z).dot(_sun.global_basis.z.normalized()) > 0.001


func get_update_count() -> int:
	return _update_count


func _reset_visibility() -> void:
	visibility_weight = 0.0
	_occlusion_weight = 0.0
	_occlusion_target = 0.0
	_occlusion_remaining = 0.0
	visible = false


func _build_overlay() -> void:
	if _rect != null:
		return
	_material = ShaderMaterial.new()
	_material.shader = GLARE_SHADER
	_material.set_shader_parameter(&"rays_strength", _strength)
	_material.set_shader_parameter(&"sun_color", _sun_color)
	_rect = ColorRect.new()
	_rect.name = "SunGlare"
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _material
	add_child(_rect)
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
