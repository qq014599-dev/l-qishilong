// Noise-masked fire adapted from Binbun3D Flame FX fire_particle.gdshader (CC0).
// See assets/vfx/binbun_flame_license.txt. Billboard axes and particle envelope
// are adapted for the moving, world-space dragon lava surface.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform sampler2D noise_texture : repeat_enable, filter_linear;
uniform float emission = 2.2;
uniform float flame_density = 0.55;
uniform float flow_speed = 1.4;
uniform float turbulence = 1.6;
varying vec3 world_position;
varying vec4 particle;

void vertex() {
    particle = INSTANCE_CUSTOM;
    vec3 center = MODEL_MATRIX[3].xyz;
    vec3 up = normalize(MODEL_MATRIX[1].xyz);
    vec3 toward_camera = normalize(INV_VIEW_MATRIX[3].xyz - center);
    vec3 right = cross(up, toward_camera);
    if (length(right) < 0.01) { right = INV_VIEW_MATRIX[0].xyz; }
    right = normalize(right);
    mat4 billboard = mat4(vec4(right * length(MODEL_MATRIX[0].xyz), 0.0),
                          vec4(up * length(MODEL_MATRIX[1].xyz), 0.0),
                          vec4(normalize(cross(right, up)), 0.0), vec4(center, 1.0));
    MODELVIEW_MATRIX = VIEW_MATRIX * billboard;
    world_position = (billboard * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    float age = particle.r;
    float seed = particle.g;
    float heat = particle.b;
    float envelope = smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(0.5, 1.0, age));
    float height = 1.0 - UV.y;
    vec2 scroll = vec2(0.1, -1.0) * TIME * flow_speed;
    float broad = texture(noise_texture, world_position.xy * 0.35 + scroll * 0.5).r;
    vec2 warped = UV + vec2(broad-0.5,0.0) * height * turbulence * 0.13;
    vec2 coherent_uv = vec2(dot(world_position.xz,vec2(0.73,0.68)),world_position.y);
    float local_noise = texture(noise_texture, warped * vec2(1.3, 2.0) + vec2(seed * 11.0, broad * 0.4) + scroll).r;
    float coarse = mix(texture(noise_texture,coherent_uv*0.48+scroll).r,local_noise,0.3);
    float fine = texture(noise_texture,coherent_uv*1.43+scroll*1.73).r;
    float noise = coarse * 0.72 + fine * 0.28;
    vec2 shape_uv = UV * 2.0 - 1.0;
    shape_uv.x += (coarse - 0.5) * height * (0.6 + turbulence * 0.3);
    shape_uv.x *= 1.0 + height * 0.85;
    float mask = max(0.0, 1.0 - length(shape_uv));
    // The reference combines scrolling noise with a dense core before shaping
    // the edge. Keep that broken fire silhouette rather than exposing a quad.
    float value = noise * mask + pow(mask, 2.0) * flame_density;
    float alpha = smoothstep(0.045, 0.27, value) * envelope * heat * particle.a;
    float hot = smoothstep(0.25,0.75,value) * (1.0-age*0.7);
    vec3 color = mix(vec3(1.0,0.13,0.001),vec3(1.0,0.68,0.045),hot);
    color = mix(color,vec3(1.0,0.94,0.55),smoothstep(0.55,0.9,value)*(1.0-age));
    // Bound the unshaded radiance before the scene's ACES pass; raw HDR red
    // otherwise desaturates these transparent tongues into pale beige.
    ALBEDO = color * (1.0 - exp(-emission * 0.6));
    ALPHA = alpha;
}
