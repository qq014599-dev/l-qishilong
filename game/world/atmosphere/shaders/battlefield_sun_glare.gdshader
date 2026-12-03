shader_type canvas_item;
render_mode blend_add, unshaded;

uniform vec2 sun_uv = vec2(0.5, 0.15);
uniform float aspect_ratio = 1.777778;
uniform float rays_strength : hint_range(0.0, 1.0) = 0.18;
uniform float visibility_weight : hint_range(0.0, 1.0) = 0.0;
uniform vec4 sun_color : source_color = vec4(1.0, 0.86, 0.63, 1.0);

void fragment() {
	// Work in viewport-height units so the sun halo stays round at any aspect.
	vec2 from_sun = (UV - sun_uv) * vec2(aspect_ratio, 1.0);
	float radius = length(from_sun);
	float angle = atan(from_sun.y, from_sun.x);
	float broad_bands = pow(0.5 + 0.5 * cos(angle * 7.0 + 0.4), 4.0);
	float secondary_bands = pow(0.5 + 0.5 * cos(angle * 11.0 + 1.7), 5.0);
	float streak_falloff = exp(-radius * 3.6) * smoothstep(0.025, 0.12, radius);
	float streaks = (broad_bands * 0.075 + secondary_bands * 0.025) * streak_falloff;
	float halo = exp(-radius * radius / 0.0055) * 0.30;
	float soft_glare = exp(-radius * radius / 0.12) * 0.012;
	float amount = clamp((streaks + halo + soft_glare) * rays_strength * visibility_weight, 0.0, 0.35);
	// Add light only; there is no screen-texture read or full-frame color filter.
	COLOR = vec4(sun_color.rgb, amount);
}
