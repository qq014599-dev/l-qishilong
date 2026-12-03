shader_type spatial;
render_mode cull_disabled;
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap;
uniform bool leaf = false;
uniform bool use_normal = false;
uniform float wind_amount = 0.18;
uniform float wind_speed = 1.2;
void vertex() {
	vec3 world = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	float crown = smoothstep(2.8,12.0,VERTEX.y);
	float gust = sin(TIME*wind_speed+world.x*0.12+world.z*0.08);
	VERTEX.x += gust*wind_amount*crown;
	VERTEX.z += sin(TIME*wind_speed*0.73+world.z*0.11)*wind_amount*crown*0.4;
}
void fragment() {
	vec4 tex = texture(albedo_map,UV);
	ALBEDO = tex.rgb*COLOR.rgb;
	ROUGHNESS = 0.9;
	if (leaf) {
		ALPHA = tex.a;
		ALPHA_SCISSOR_THRESHOLD = 0.4;
		BACKLIGHT = tex.rgb*0.15;
	} else { ALPHA = 1.0; ALPHA_SCISSOR_THRESHOLD = 0.4; }
	if (use_normal) { NORMAL_MAP = texture(normal_map,UV).rgb; }
}
