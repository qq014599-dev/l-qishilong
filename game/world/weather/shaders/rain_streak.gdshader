shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

void fragment() {
	float distance_to_camera = length(VERTEX);
	float fade = smoothstep(1.0, 3.4, distance_to_camera)
		* (1.0 - smoothstep(12.0, 29.0, distance_to_camera));
	float edge = 1.0 - smoothstep(0.18, 0.5, abs(UV.x - 0.5));
	float taper = sin(UV.y * PI);
	ALBEDO = vec3(0.73, 0.82, 0.91);
	ALPHA = fade * edge * taper * 0.48;
}
