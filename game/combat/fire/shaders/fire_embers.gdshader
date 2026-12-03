shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float brightness = 2.0;
varying vec2 life_heat;
void vertex() {
 life_heat = INSTANCE_CUSTOM.rg;
 vec3 center=MODEL_MATRIX[3].xyz;
 vec3 up=normalize(MODEL_MATRIX[1].xyz);
 vec3 right=cross(up,normalize(INV_VIEW_MATRIX[3].xyz-center));
 if(length(right)<0.01){right=INV_VIEW_MATRIX[0].xyz;}
 mat4 billboard=mat4(vec4(normalize(right)*length(MODEL_MATRIX[0].xyz),0),vec4(up*length(MODEL_MATRIX[1].xyz),0),vec4(normalize(cross(right,up)),0),vec4(center,1));
 MODELVIEW_MATRIX=VIEW_MATRIX*billboard;
}
void fragment() {
 float mask=pow(max(0.0,1.0-length(UV*2.0-1.0)),2.0);
 ALBEDO=mix(vec3(1.0,0.8,0.2),vec3(1.0,0.09,0.002),life_heat.x)*brightness;
 ALPHA=mask*(1.0-life_heat.x)*life_heat.y;
}
