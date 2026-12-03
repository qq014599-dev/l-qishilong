extends SceneTree

const CLOUD_SHADER := preload("res://tools/assets/weather/petalwake_cloud_bake.gdshader")
const OUTPUT := "res://assets/weather/petalwake_clouds.png"


func _initialize() -> void:
	call_deferred("_bake")


func _bake() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Cloud baking requires the graphics renderer.")
		quit(1)
		return
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1536, 384)
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var rect := ColorRect.new()
	rect.size = Vector2(viewport.size)
	var material := ShaderMaterial.new()
	material.shader = CLOUD_SHADER
	rect.material = material
	viewport.add_child(rect)
	root.add_child(viewport)
	await RenderingServer.frame_post_draw
	var result := viewport.get_texture().get_image()
	var peak_alpha := 0.0
	for y in range(16, result.get_height(), 16):
		for x in range(0, result.get_width(), 16):
			peak_alpha = maxf(peak_alpha, result.get_pixel(x, y).a)
	if result.get_pixel(0, 0).a > 0.02 or peak_alpha < 0.15:
		push_error("Cloud bake did not produce a transparent horizon and visible clouds.")
		quit(1)
		return
	var error := result.save_png(OUTPUT)
	print("PETALWAKE_CLOUDS size=", result.get_size(), " used=", result.get_used_rect(), " status=", error)
	quit(error)
