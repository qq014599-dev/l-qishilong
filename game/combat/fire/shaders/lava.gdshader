shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 hot_color : source_color = vec4(1.0, 0.12, 0.008, 1.0);
uniform vec4 cold_color : source_color = vec4(0.035, 0.018, 0.012, 1.0);
uniform float glow = 1.25;
uniform float crust = 0.65;
uniform float flow_speed = 1.0;
varying vec3 field_position;
varying float heat;

float hash3(vec3 p) {
    p = fract(p * 0.1031);
    p += dot(p, p.yzx + 33.33);
    return fract((p.x + p.y) * p.z);
}
float noise3(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(hash3(i), hash3(i+vec3(1,0,0)), f.x),
                   mix(hash3(i+vec3(0,1,0)), hash3(i+vec3(1,1,0)), f.x), f.y),
               mix(mix(hash3(i+vec3(0,0,1)), hash3(i+vec3(1,0,1)), f.x),
                   mix(hash3(i+vec3(0,1,1)), hash3(i+vec3(1,1,1)), f.x), f.y), f.z);
}
float fbm(vec3 p) {
    return noise3(p)*0.55 + noise3(p*2.07+17.1)*0.28
         + noise3(p*4.21+9.7)*0.12 + noise3(p*8.37)*0.05;
}
void vertex() {
    field_position = VERTEX;
    heat = UV2.x;
}
void fragment() {
    vec3 p = field_position * vec3(4.5, 2.0, 4.5);
    p.y += TIME * flow_speed * 0.65;
    float warp = fbm(p * 0.65);
    float islands = fbm(p + vec3(warp * 2.2, warp, -warp * 1.7));
    float crust_mask = smoothstep(0.52 - crust*0.15, 0.76 - crust*0.10, islands);
    float molten = 1.0 - crust_mask * mix(1.0, 0.82, heat);
    float temperature = heat * molten;
    vec3 ember = mix(vec3(0.42, 0.006, 0.001), hot_color.rgb, smoothstep(0.15, 0.9, temperature));
    float grain = noise3(p * 8.0);
    vec3 gradient = vec3(noise3(p*8.0+vec3(0.12,0,0))-grain,
                         noise3(p*8.0+vec3(0,0.12,0))-grain,
                         noise3(p*8.0+vec3(0,0,0.12))-grain);
    NORMAL = normalize(NORMAL - (VIEW_MATRIX * vec4(gradient,0.0)).xyz * 2.5);
    ALBEDO = mix(cold_color.rgb * (0.55 + grain*0.6), ember, temperature);
    EMISSION = ember * glow * pow(temperature, 1.5);
    ROUGHNESS = mix(0.94, 0.3, temperature);
    METALLIC = 0.05;
}
