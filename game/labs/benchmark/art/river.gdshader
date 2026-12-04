shader_type spatial;
render_mode cull_disabled;

varying vec3 world;

float wave(vec2 p, float t) {
	return sin(dot(p,vec2(2.35,.53))-t*1.65) + .54*sin(dot(p,vec2(-3.78,1.41))-t*2.16)
		+ .21*sin(dot(p,vec2(6.3,2.3))-t*2.91);
}
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	vec2 p = world.xz;
	float h = wave(p,TIME);
	float grad_x = (wave(p+vec2(.035,0),TIME)-h)*.28;
	float grad_y = (wave(p+vec2(0,.035),TIME)-h)*.28;
	vec3 up = normalize((VIEW_MATRIX*vec4(grad_x,1.0,grad_y,0.0)).xyz);
	NORMAL = up;
	float bend = (sin(p.y*.079)*.74+sin(p.y*.18)*.16)*smoothstep(5.0,15.0,abs(p.y))
		+ (sin(p.y*.028)*4.8+sin(p.y*.061)*1.4)*smoothstep(24.0,95.0,abs(p.y));
	float shallows = smoothstep(6.7,9.8,abs(p.x-bend));
	float fresnel = pow(1.0-max(dot(up,VIEW),0.0),4.0);
	float long_ripple = sin(p.y*1.29-TIME*1.93 + sin(p.x*2.9-p.y*.91)*.31);
	float foam = smoothstep(.75,.99,long_ripple) * smoothstep(.02,.91,sin(p.x*3.7+p.y*.45));
	vec3 deep = mix(vec3(.036,.084,.084),vec3(.06,.13,.117),h*.23+.34);
	vec3 shallow = vec3(.153,.184,.126);
	ALBEDO = mix(mix(deep,shallow,shallows),vec3(.46,.56,.60),fresnel*.86);
	ALBEDO += vec3(.23,.25,.21)*foam*shallows;
	ROUGHNESS = .26;
	SPECULAR = .53;
}
