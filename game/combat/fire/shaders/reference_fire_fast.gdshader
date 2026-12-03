shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform sampler2D noise_texture : repeat_enable, filter_linear;
uniform float density_compensation = 1.0;
uniform float brightness = 1.6;
uniform float opacity = 0.72;
uniform float turbulence = 1.3;
varying vec4 packet;
varying vec3 world_point;

void vertex() {
    packet = INSTANCE_CUSTOM;
    vec3 center = MODEL_MATRIX[3].xyz;
    vec3 forward = normalize(MODEL_MATRIX[1].xyz);
    vec3 view_dir = normalize(INV_VIEW_MATRIX[3].xyz - center);
    // Keep the plume visible when looking along its axis as well as from the side.
    vec3 up = normalize(mix(forward, INV_VIEW_MATRIX[1].xyz,
                           smoothstep(0.8, 0.99, abs(dot(forward, view_dir)))));
    vec3 right = normalize(cross(up, view_dir));
    up = normalize(cross(view_dir, right));
    mat4 billboard = mat4(vec4(right * length(MODEL_MATRIX[0].xyz), 0.0),
                          vec4(up * length(MODEL_MATRIX[1].xyz), 0.0),
                          vec4(view_dir, 0.0), vec4(center, 1.0));
    MODELVIEW_MATRIX = VIEW_MATRIX * billboard;
    world_point = (billboard * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    vec2 p = UV * 2.0 - 1.0;
    float phase = packet.r;
    float seed = packet.g;
    vec2 flow = vec2(seed * 7.3, -TIME * 1.3);
    float curl = texture(noise_texture, UV * 1.1 + flow * 0.45).r;
    p.x += (curl - 0.5) * turbulence;
    float round_mask = max(0.0, 1.0 - dot(p, p));
    if (round_mask <= 0.0) { discard; }
    vec2 coherent = vec2(dot(world_point.xz, vec2(0.73, 0.68)), world_point.y);
    float broad = texture(noise_texture, coherent * 0.22 + flow * 0.3).r;
    float detail = texture(noise_texture, UV * vec2(1.1, 1.4) + flow + curl * 0.4).r;
    float density = round_mask * (0.22 + broad * 0.9 + detail * 0.25);
    float broken_edge = smoothstep(0.06, 0.42, density);
    float fade = smoothstep(0.0, 0.012, phase) * (1.0 - smoothstep(0.55, 1.0, phase));
    float core = smoothstep(0.22, 0.85, density) * (1.0 - phase * 0.35);
    vec3 orange = vec3(1.0, 0.19, 0.018);
    vec3 yellow = vec3(1.0, 0.67, 0.17);
    vec3 white_hot = vec3(1.0, 0.93, 0.68);
    vec3 color = mix(orange, yellow, core);
    color = mix(color, white_hot, smoothstep(0.55, 0.95, core));
    ALBEDO = color * (0.8 + brightness * 0.3);
    ALPHA = 1.0 - pow(max(0.0, 1.0 - broken_edge * fade * opacity * packet.b), density_compensation);
}
