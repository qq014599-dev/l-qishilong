shader_type spatial;

float jitter(float a) { return fract(sin(a*123.749)*7643.875); }
varying vec3 timber_pos;
varying vec2 grain;

void vertex() {
	timber_pos = VERTEX;
	grain = UV;
}
void fragment() {
	vec2 uv = grain;
	float knots = sin(uv.x*.85 + sin(uv.y*18.0)*.72);
	float grain_lines = sin(uv.y*420.0 + knots*4.25 + sin(uv.y*74.0)*1.3);
	float micro = sin(uv.y*1710.0 + sin(uv.x*1.1)*1.42);
	float cracks = step(.987, jitter(floor(uv.y*61.0))) * smoothstep(.2,.6,sin(uv.x*2.58+uv.y*22.0));
	float damp = mix(.67,1.0,smoothstep(-1.3,.13,timber_pos.y));
	ALBEDO = COLOR.rgb * damp * (.81 + .09*grain_lines + .06*micro + .13*knots - .22*cracks);
	ROUGHNESS = .94;
}
