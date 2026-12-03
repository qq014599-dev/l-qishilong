shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform float strength : hint_range(0,0.3) = 0.06;
uniform vec4 light_color : source_color = vec4(1.0,0.86,0.65,1.0);
varying float phase;
void vertex() {
	phase = INSTANCE_CUSTOM.r;
	vec3 axis = normalize(MODEL_MATRIX[1].xyz);
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 right = cross(axis,INV_VIEW_MATRIX[3].xyz-center);
	if (length(right)<0.001) { right = MODEL_MATRIX[0].xyz; }
	right = normalize(right)*length(MODEL_MATRIX[0].xyz);
	mat4 facing = mat4(vec4(right,0),MODEL_MATRIX[1],vec4(normalize(cross(right,axis)),0),vec4(center,1));
	MODELVIEW_MATRIX = VIEW_MATRIX*facing;
}
void fragment() {
	float width = abs(UV.x*2.0-1.0);
	float feather = pow(max(0.0,1.0-width),2.5)*pow(max(0.0,sin(UV.y*3.14159)),0.8);
	float drift = 0.8+0.2*sin(UV.y*15.0+TIME*0.4+phase*31.0);
	float fade = smoothstep(3.0,14.0,-VERTEX.z);
	ALBEDO = light_color.rgb;
	ALPHA = feather*drift*strength*fade;
}
