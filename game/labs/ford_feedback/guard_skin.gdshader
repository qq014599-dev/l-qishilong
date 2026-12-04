shader_type spatial;
render_mode cull_disabled;
uniform sampler2D armor_texture : source_color,filter_linear_mipmap_anisotropic;
varying vec4 soldier_tint;
varying vec3 base_pos;
varying float plate;
float shield_region(vec3 p) {
	float height=smoothstep(-.39,-.28,p.y)*(1.0-smoothstep(.37,.49,p.y));
	float width=smoothstep(.07,.20,p.x);
	float depth=smoothstep(.095,.218,p.z);
	return height*width*depth;
}
void vertex() {
	soldier_tint=COLOR;
	base_pos=VERTEX;
	plate=shield_region(VERTEX);
	float weight=clamp(plate*1.34,0.0,1.0);
	float lift=INSTANCE_CUSTOM.r;
	float unwind=INSTANCE_CUSTOM.g;
	float shock=INSTANCE_CUSTOM.b;
	// Move the existing plate and blend into the same connected arm mesh.
	// There is no second shield or floating rigid attachment.
	VERTEX.y+=weight*(mix(-.17,.21,lift)-unwind*.07);
	VERTEX.z+=weight*(mix(-.025,.11,lift)-shock*.12);
	VERTEX.x+=weight*(1.0-lift)*.035;
}
void fragment() {
	vec3 armor=texture(armor_texture,UV).rgb*soldier_tint.rgb;
	float stain=.38+.18*sin(base_pos.x*232.0+sin(base_pos.y*11.0));
	vec3 ochre=vec3(.35,.083,.047)*(.86+stain*.37);
	ALBEDO=mix(armor,mix(armor,ochre,.63),smoothstep(.26,.85,plate)*.88);
	ROUGHNESS=.81;
}
