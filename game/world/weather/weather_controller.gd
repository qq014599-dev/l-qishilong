extends Node
## Weather presets own precipitation. The atmosphere controller owns the shared Environment.

enum Mode { CLEAR, FOG, RAIN, STORM }

const RAIN_SHADER := preload("res://game/world/weather/shaders/rain_streak.gdshader")
const THUNDER := preload("res://assets/weather/distant_thunder.wav")
const LABELS := ["晴朗", "大雾", "雨天", "雷雨"]
const PRESETS := {
	Mode.FOG: {
		"fog_end": 85.0, "fog_density": 0.99, "fog_color": Color(0.62, 0.69, 0.73),
		"sun_energy": 0.62, "ambient_energy": 0.94, "sun_color": Color(0.91, 0.94, 0.98),
		"overcast": 0.87, "sky_color": Vector3(0.53, 0.61, 0.69), "rain": 0.0,
	},
	Mode.RAIN: {
		"fog_end": 430.0, "fog_density": 0.85, "fog_color": Color(0.38, 0.46, 0.53),
		"sun_energy": 0.38, "ambient_energy": 0.76, "sun_color": Color(0.80, 0.88, 0.98),
		"overcast": 0.94, "sky_color": Vector3(0.25, 0.31, 0.39), "rain": 0.62,
	},
	Mode.STORM: {
		"fog_end": 260.0, "fog_density": 0.89, "fog_color": Color(0.24, 0.31, 0.41),
		"sun_energy": 0.17, "ambient_energy": 0.50, "sun_color": Color(0.72, 0.83, 1.0),
		"overcast": 1.0, "sky_color": Vector3(0.15, 0.19, 0.26), "rain": 1.0,
	},
}

var mode: Mode = Mode.CLEAR
var controls: VBoxContainer
var selector: OptionButton
var rain: GPUParticles3D
var flash: DirectionalLight3D

var _lightning_wait := 0.0
var _flash_time := 0.0
var _thunder_wait := -1.0
var _bolt: MeshInstance3D
var _bolt_material: StandardMaterial3D
var _thunder: AudioStreamPlayer
var _overcast_sky: Sky
var _rng := RandomNumberGenerator.new()

@onready var _atmosphere = $"../BattlefieldAtmosphereDebug"
@onready var _panel = $"../RuntimeTuning"


func _ready() -> void:
	set_process(false)
	_rng.randomize()
	_build_controls()
	_build_rain()
	_build_lightning()


func set_weather(next: int) -> void:
	if next < Mode.CLEAR or next > Mode.STORM or next == mode:
		return
	mode = next as Mode
	selector.select(next)
	if mode == Mode.CLEAR:
		_atmosphere.set_weather_profile({})
		rain.emitting = false
	else:
		var profile: Dictionary = PRESETS[mode].duplicate()
		profile["sky"] = _sky_for_mode(profile)
		_atmosphere.set_weather_profile(profile)
		var amount: float = profile["rain"]
		rain.amount_ratio = amount
		rain.emitting = amount > 0.0
		if rain.emitting:
			_follow_camera()
	if mode == Mode.STORM:
		_lightning_wait = _rng.randf_range(2.0, 4.0)
	else:
		_flash_time = 0.0
		_thunder_wait = -1.0
		flash.hide()
		_bolt.hide()
		_thunder.stop()
	rain.visible = rain.emitting
	set_process(rain.emitting)


func _sky_for_mode(profile: Dictionary) -> Sky:
	if _overcast_sky == null:
		var authored := _atmosphere.get_authored_sky() as Sky
		_overcast_sky = Sky.new()
		_overcast_sky.radiance_size = authored.radiance_size
		_overcast_sky.sky_material = authored.sky_material.duplicate(false)
	var material := _overcast_sky.sky_material as ShaderMaterial
	material.set_shader_parameter(&"overcast", profile["overcast"])
	material.set_shader_parameter(&"overcast_color", profile["sky_color"])
	return _overcast_sky


func _process(delta: float) -> void:
	_follow_camera()
	if mode != Mode.STORM:
		return
	_lightning_wait -= delta
	if _lightning_wait <= 0.0:
		_strike()
	if _flash_time > 0.0:
		_flash_time = maxf(_flash_time - delta, 0.0)
		# Two peaks separated by a short lull, followed by a fast fade.
		var pulse := maxf(0.0, 1.0 - absf(_flash_time - 0.36) * 17.0)
		pulse = maxf(pulse, maxf(0.0, 1.0 - absf(_flash_time - 0.23) * 9.0) * 0.67)
		flash.light_energy = 2.3 * pulse
		_bolt_material.albedo_color = Color(0.79, 0.88, 1.0, pulse)
		flash.visible = _flash_time > 0.0
		_bolt.visible = pulse > 0.02
	if _thunder_wait >= 0.0:
		_thunder_wait -= delta
		if _thunder_wait <= 0.0:
			_thunder_wait = -1.0
			_thunder.pitch_scale = _rng.randf_range(0.87, 1.07)
			_thunder.play()


func _follow_camera() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		rain.global_position = camera.global_position + Vector3.UP * 7.0


func _build_rain() -> void:
	rain = GPUParticles3D.new()
	rain.name = "Rain"
	rain.emitting = false
	rain.visible = false
	rain.amount = 5400
	rain.lifetime = 0.8
	rain.preprocess = 0.3
	rain.visibility_aabb = AABB(Vector3(-40, -48, -40), Vector3(80, 63, 80))
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = Vector3(19.0, 11.0, 19.0)
	motion.direction = Vector3(0.12, -1.0, 0.06).normalized()
	motion.spread = 2.0
	motion.gravity = Vector3.ZERO
	motion.initial_velocity_min = 23.0
	motion.initial_velocity_max = 33.0
	motion.scale_min = 0.65
	motion.scale_max = 1.35
	motion.particle_flag_align_y = true
	motion.attractor_interaction_enabled = false
	rain.process_material = motion

	var material := ShaderMaterial.new()
	material.shader = RAIN_SHADER
	var streak := QuadMesh.new()
	streak.size = Vector2(0.031, 0.86)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, streak.get_mesh_arrays())
	var crossed := streak.get_mesh_arrays()
	var vertices: PackedVector3Array = crossed[Mesh.ARRAY_VERTEX]
	for index in vertices.size():
		vertices[index] = vertices[index].rotated(Vector3.UP, PI * 0.5)
	crossed[Mesh.ARRAY_VERTEX] = vertices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, crossed)
	rain.draw_pass_1 = mesh
	rain.material_override = material
	add_child(rain)


func _build_lightning() -> void:
	flash = DirectionalLight3D.new()
	flash.name = "LightningFlash"
	flash.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	flash.light_color = Color(0.69, 0.79, 1.0)
	flash.hide()
	add_child(flash)

	_bolt = MeshInstance3D.new()
	_bolt.name = "LightningBolt"
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt_material = StandardMaterial3D.new()
	_bolt_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bolt_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bolt_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bolt_material.disable_fog = true
	_bolt.material_override = _bolt_material
	_bolt.hide()
	add_child(_bolt)

	_thunder = AudioStreamPlayer.new()
	_thunder.stream = THUNDER
	_thunder.volume_db = -10.0
	add_child(_thunder)


func _strike() -> void:
	_lightning_wait = _rng.randf_range(6.0, 11.0)
	_flash_time = 0.38
	_thunder_wait = _rng.randf_range(0.65, 1.15)
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var forward := -camera.global_basis.z
	forward.y = 0.0
	forward = forward.normalized() if forward.length_squared() > 0.01 else Vector3.FORWARD
	var side := forward.cross(Vector3.UP)
	var base := camera.global_position + forward * 285.0 + side * _rng.randf_range(-72.0, 72.0)
	var start := base + Vector3.UP * _rng.randf_range(105.0, 135.0)
	flash.look_at(flash.global_position - (start - camera.global_position).normalized())
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var previous := start
	for index in 12:
		var next := start - Vector3.UP * (float(index + 1) * 7.5)
		next += side * (_rng.randf_range(-11.0, 11.0) + float(index) * 1.3)
		_add_segment(mesh, previous, next, forward, lerpf(0.75, 0.20, float(index) / 11.0))
		if index == 3 or index == 7:
			var branch := next + side * _rng.randf_range(-25.0, -15.0) - Vector3.UP * 13.0
			_add_segment(mesh, next, branch, forward, 0.22)
			_add_segment(mesh, branch, branch - Vector3.UP * 11.0 + side * 7.0, forward, 0.12)
		previous = next
	mesh.surface_end()
	_bolt.mesh = mesh


func _add_segment(mesh: ImmediateMesh, a: Vector3, b: Vector3, forward: Vector3, width: float) -> void:
	var offset := (b - a).cross(forward).normalized() * width
	for vertex in [a - offset, a + offset, b + offset, a - offset, b + offset, b - offset]:
		mesh.surface_add_vertex(vertex)


func _build_controls() -> void:
	controls = VBoxContainer.new()
	controls.add_theme_constant_override("separation", 10)
	var heading := Label.new()
	heading.text = "天气预设"
	heading.add_theme_font_size_override("font_size", 22)
	controls.add_child(heading)
	selector = OptionButton.new()
	selector.custom_minimum_size.y = 36
	for index in LABELS.size():
		selector.add_item(LABELS[index], index)
	selector.item_selected.connect(set_weather)
	controls.add_child(selector)
	var help := Label.new()
	help.text = "大雾、雨天和雷雨会暂时接管远景雾与日光。切回晴朗后恢复 F3 / F4 的设置。"
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.add_child(help)
	_panel._scroll.get_child(0).add_child(controls)


func _input(event: InputEvent) -> void:
	if not _panel._panel_enabled:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.ctrl_pressed \
			and (event.physical_keycode == KEY_F6 or event.keycode == KEY_F6):
		_panel._open_debug_section(&"weather")
		get_viewport().set_input_as_handled()
