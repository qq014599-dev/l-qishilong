extends CanvasLayer
## LDR highlight bloom without toggling the GLES3 3D post-process pipeline.
var _material: ShaderMaterial
func _init() -> void:
	layer = 0
	visible = false
func _ready() -> void:
	_material = ShaderMaterial.new()
	_material.shader = load("res://game/world/atmosphere/shaders/battlefield_soft_glow.gdshader")
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = _material
	add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
func configure(active: bool,settings: Dictionary) -> void:
	visible = active and settings[&"glow_intensity"]>0.0
	_material.set_shader_parameter(&"strength",settings[&"glow_intensity"])
	_material.set_shader_parameter(&"threshold",settings[&"glow_threshold"])
	_material.set_shader_parameter(&"radius",settings[&"glow_radius"])
	_material.set_shader_parameter(&"glow_tint",settings.get(&"glow_color",Color.WHITE))
