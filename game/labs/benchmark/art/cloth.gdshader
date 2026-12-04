shader_type spatial;
render_mode cull_disabled;

uniform vec4 cloth_color : source_color = vec4(.46,.21,.12,1);
void vertex() {
	VERTEX.z += (sin(UV.x*8.0-TIME*2.5 + UV.y*3.0)*.14 + sin(UV.x*17.0-TIME*3.2)*.053)*pow(UV.x,1.3);
}
void fragment() {
	vec2 p = UV;
	float hems = step(.035,p.y)*step(p.y,.958)*step(p.x,.965);
	float stripes = 1.0 - smoothstep(.014,.023,abs(p.y-.21));
	stripes += 1.0 - smoothstep(.014,.023,abs(p.y-.79));
	float crest = 1.0-smoothstep(.92,1.0,abs(p.x-.47)*5.7+abs(p.y-.5)*3.8);
	float center = 1.0-smoothstep(.48,.61,abs(p.x-.47)*5.7+abs(p.y-.5)*3.8);
	float weft = .95 + .037*sin(p.x*440.0)*sin(p.y*520.0);
	vec3 base = mix(cloth_color.rgb*.53,cloth_color.rgb,hems);
	ALBEDO = mix(base,vec3(.52,.36,.16), min(1.0,crest*.86+stripes*.49)-center*.65)*weft;
	ROUGHNESS = .93;
}
