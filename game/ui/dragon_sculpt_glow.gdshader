shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

uniform vec2 brush_uv = vec2(-1.0);
uniform vec2 viewport_pixels = vec2(1280.0, 720.0);
uniform vec3 surface_center;
uniform float brush_radius = 75.0;
uniform float surface_radius = 2.6;
uniform float visibility = 0.0;
varying vec3 surface_position;

void vertex() {
	surface_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 delta = (SCREEN_UV - brush_uv) * viewport_pixels;
	float distance_to_pointer = length(delta / vec2(1.08, 0.85)) / brush_radius;
	float spread = 1.0 - smoothstep(0.05, 1.0, distance_to_pointer);
	float surface_fade = 1.0 - smoothstep(surface_radius * 0.38, surface_radius,
		distance(surface_position, surface_center));
	float alpha = visibility * surface_fade * pow(spread, 1.28);
	if (alpha < 0.004) {
		discard;
	}
	vec3 red = vec3(0.78, 0.051, 0.009);
	vec3 orange = vec3(1.0, 0.36, 0.058);
	ALBEDO = mix(red, orange, pow(spread, 1.65));
	ALPHA = alpha;
}
