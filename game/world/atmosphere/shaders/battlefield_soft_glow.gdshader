shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform float strength : hint_range(0.0,1.0) = 0.22;
uniform float threshold : hint_range(0.3,1.0) = 0.82;
uniform float radius : hint_range(2.0,40.0) = 12.0;
uniform vec4 glow_tint : source_color = vec4(1.0);
const vec2 OFFSETS[12] = {
	vec2(1,0),vec2(-1,0),vec2(0,1),vec2(0,-1),
	vec2(0.7,0.7),vec2(-0.7,0.7),vec2(0.7,-0.7),vec2(-0.7,-0.7),
	vec2(0.35,0.35),vec2(-0.35,0.35),vec2(0.35,-0.35),vec2(-0.35,-0.35)
};
void fragment() {
	vec3 source = texture(screen_tex,SCREEN_UV).rgb;
	vec3 glow = vec3(0.0);
	for (int i=0;i<12;i++) {
		vec3 sample_color = texture(screen_tex,SCREEN_UV+OFFSETS[i]*SCREEN_PIXEL_SIZE*radius).rgb;
		float highlight = smoothstep(threshold,min(1.001,threshold+0.18),dot(sample_color,vec3(0.2126,0.7152,0.0722)));
		glow += sample_color*highlight;
	}
	COLOR = vec4(source+glow*glow_tint.rgb*(strength/12.0)*0.45,1.0);
}
