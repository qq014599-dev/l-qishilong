shader_type spatial;

uniform sampler2D meadow : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world;

float rand2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1,311.7))) * 43758.5453);
}
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(rand2(i), rand2(i+vec2(1,0)), f.x),
		mix(rand2(i+vec2(0,1)), rand2(i+vec2(1,1)), f.x), f.y);
}
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world.xz;
	float weather = vnoise(p*.054) * .63 + vnoise(p*.28) * .37;
	float track_z = (sin(p.x*.082)*1.8 + sin(p.x*.033)*2.6) * smoothstep(12.0,30.0,abs(p.x));
	float track = 1.0-smoothstep(1.6,3.1, abs(p.y-track_z)+weather*.72);
	float bend = (sin(p.y*.079)*.74+sin(p.y*.18)*.16)*smoothstep(5.0,15.0,abs(p.y))
		+ (sin(p.y*.028)*4.8+sin(p.y*.061)*1.4)*smoothstep(24.0,95.0,abs(p.y));
	float shore = 1.0-smoothstep(9.0,16.0,abs(p.x-bend) + 4.0*(weather-.5));
	vec3 grass = texture(meadow,p*.22).rgb * mix(vec3(.29,.36,.24),vec3(.66,.74,.51),weather);
	vec3 gravel = texture(rock,p*.38).rgb;
	float wheel = 1.0-smoothstep(.12,.49,abs(abs(p.y-track_z)-1.14));
	vec3 dirt = mix(gravel, vec3(.157,.105,.066), .42) * (1.0-wheel*.23);
	vec3 wet = gravel * mix(vec3(.31,.33,.29),vec3(.69,.63,.47), weather);
	ALBEDO = mix(mix(grass,dirt,track*.92*(1.0-smoothstep(83.0,168.0,abs(p.x))*.66)),wet,shore*(1.0-track*.51));
	ROUGHNESS = mix(.95,.76,shore);
}
