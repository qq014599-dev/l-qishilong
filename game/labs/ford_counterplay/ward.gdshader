shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float strength = 1.0;
uniform float flare = 0.0;
uniform bool telegraph = false;
void fragment() {
	float rim = smoothstep(.65,.99,UV.y) * (1.0-smoothstep(.978,1.0,UV.y));
	float foot = (1.0-smoothstep(.015,.105,UV.y))*.33;
	float columns = smoothstep(.86,.97,cos(UV.x*88.0));
	float runes = columns*pow(max(0.0,sin(UV.y*16.0-UV.x*60.0-TIME*2.0)),5.0);
	float ends = smoothstep(.0,.14,UV.x)*(1.0-smoothstep(.86,1.0,UV.x));
	float bands = smoothstep(.93,1.0,sin(UV.y*42.0-TIME*2.5))*columns;
	float middle = sin(UV.y*3.14159);
	ALBEDO = mix(vec3(.82,.25,.105),vec3(1.0,.79,.35),min(1.0,rim*2.4+flare*.55+runes*.6));
	ALPHA = ends * strength * (.15*middle + .60*rim + .28*runes + .20*bands + foot + flare*.35*middle);
	if (telegraph) {
		float dash = step(.42, fract(UV.x*12.0));
		ALBEDO = vec3(1.0,.72,.33);
		ALPHA = strength * ends * dash * (rim*.95 + foot + .12*columns);
	}
}
