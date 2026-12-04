shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

varying vec4 tint;
void vertex() {
	tint = COLOR;
	float scale_x = length(MODEL_MATRIX[0].xyz);
	float scale_y = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = mat4(vec4(scale_x,0,0,0),vec4(0,scale_y,0,0),vec4(0,0,1,0),VIEW_MATRIX*MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = UV*2.0-1.0;
	float radius = length(p * vec2(.83,1.0));
	float turbulent = sin(p.x*11.0 + sin(p.y*10.0+TIME*11.0)*1.4) * sin(p.y*12.0-TIME*14.0);
	float shell = (1.0-smoothstep(.14,.99,radius+turbulent*.16));
	float core = (1.0-smoothstep(.02,.52,radius+turbulent*.08));
	ALBEDO = tint.rgb*vec3(1.0,.57,.18)+vec3(.75,.42,.15)*core;
	ALPHA = shell*shell*tint.a*.78;
}
