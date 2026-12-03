shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
uniform sampler2D noise_texture : repeat_enable, filter_linear;
uniform float opacity = 0.18;
varying vec4 packet;
void vertex() {
    packet = INSTANCE_CUSTOM;
    mat4 billboard = INV_VIEW_MATRIX;
    billboard[0].xyz *= length(MODEL_MATRIX[0].xyz);
    billboard[1].xyz *= length(MODEL_MATRIX[1].xyz);
    billboard[2].xyz *= length(MODEL_MATRIX[2].xyz);
    billboard[3] = MODEL_MATRIX[3];
    MODELVIEW_MATRIX = VIEW_MATRIX * billboard;
}
void fragment() {
    vec2 uv = UV * 2.0 - 1.0;
    float n = texture(noise_texture, UV * 1.6 + vec2(packet.g * 12.0, -TIME * 0.12)).r;
    float shape = max(0.0, 1.0 - dot(uv, uv));
    float fade = smoothstep(0.0, 0.18, packet.r) * (1.0 - smoothstep(0.35, 1.0, packet.r));
    ALBEDO = mix(vec3(0.09, 0.075, 0.06), vec3(0.28, 0.25, 0.22), n);
    ALPHA = smoothstep(0.04, 0.5, shape * n) * fade * opacity;
}
