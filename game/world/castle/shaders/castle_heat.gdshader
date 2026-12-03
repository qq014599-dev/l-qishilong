shader_type spatial;
render_mode blend_mix, depth_draw_never;
uniform float heat : hint_range(0.0,1.0) = 0.0;
void fragment(){
	ALBEDO=vec3(0.035,0.023,0.015);
	ROUGHNESS=1.0;
	ALPHA=heat*0.8;
}
