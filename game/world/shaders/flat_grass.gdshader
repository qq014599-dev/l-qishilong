shader_type spatial;
varying vec3 position_world;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1,311.7))) * 43758.5453); }
float noise(vec2 p) {
 vec2 i = floor(p); vec2 f = fract(p); f = f*f*(3.0-2.0*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void vertex() { position_world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment() {
 float broad = noise(position_world.xz * 0.32);
 float blades = noise(position_world.xz * vec2(18.0,42.0));
 blades = mix(blades,0.5,smoothstep(0.4,2.0,length(fwidth(position_world.xz))*42.0));
 ALBEDO = vec3(0.14,0.26,0.045) * mix(0.9,1.1,broad) * mix(0.88,1.12,blades);
 ROUGHNESS = 0.95;
}
