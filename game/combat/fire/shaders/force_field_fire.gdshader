shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_test_disabled, depth_draw_never;

uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler3D turbulence_noise : filter_linear, repeat_enable;
uniform float brightness = 3.4;
uniform float turbulence = 1.0;
uniform float smoke_density = 1.1;

varying vec4 parcel;
varying vec3 local_surface;
varying vec3 local_eye;
varying vec3 local_to_view_z;

void vertex() {
    parcel = INSTANCE_CUSTOM;
    local_surface = VERTEX;
    local_eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
    local_to_view_z = vec3(MODELVIEW_MATRIX[0].z, MODELVIEW_MATRIX[1].z, MODELVIEW_MATRIX[2].z);
}

// Temperature ramp and hue-preserving compression adapted from Force Field
// VFX in three.js, Copyright (c) 2026 lejrimostfa, MIT (see asset license).
vec3 fire_color(float heat) {
    vec3 color = mix(vec3(1.0, 0.03, 0.015), vec3(1.0, 0.2, 0.015), smoothstep(0.16, 0.5, heat));
    color = mix(color, vec3(1.0, 0.42, 0.05), smoothstep(0.75, 1.25, heat));
    color = mix(color, vec3(1.0, 0.72, 0.32), smoothstep(1.4, 2.1, heat));
    return color * pow(max(heat - 0.2, 0.0), 1.9);
}

void fragment() {
    vec3 ray = normalize(local_surface - local_eye);
    float center = -dot(local_eye, ray);
    float discriminant = center * center - dot(local_eye, local_eye) + 1.0;
    if (discriminant <= 0.0) { discard; }
    float extent = sqrt(discriminant);
    float start = max(center - extent, 0.0);
    float finish = center + extent;

    float depth = texture(scene_depth, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
    vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
    vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
    vec4 view_hit = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
    float scene_distance = -view_hit.z / view_hit.w / max(-dot(local_to_view_z, ray), 0.0001);
    finish = min(finish, scene_distance);
    if (finish <= start) { discard; }

    float step_length = (finish - start) / 9.0;
    vec3 radiance = vec3(0.0);
    float transmittance = 1.0;
    vec3 flow = vec3(parcel.r * 0.81, -TIME * 0.42 + parcel.r * 0.37, parcel.r * 0.53);
    for (int i = 0; i < 9; i++) {
        vec3 p = local_eye + ray * (start + (float(i) + 0.5) * step_length);
        float coarse = texture(turbulence_noise, p * vec3(0.62, 0.40, 0.62) + flow).r;
        float fine = texture(turbulence_noise, p * 1.37 - flow * 0.44 + coarse * 0.24).r;
        float shape = 1.0 - dot(p, p) + (coarse - 0.51) * 1.35 * turbulence;
        float density = smoothstep(0.07, 0.77, shape) * (0.42 + fine * 0.9);
        float heat = parcel.g * density * (0.66 + coarse * 0.74);
        float soot = parcel.b * density;
        float sigma = 2.6 * density * smoothstep(0.06, 0.46, heat) + 3.3 * soot * smoke_density;
        float absorbed = 1.0 - exp(-sigma * step_length);
        vec3 smoke = mix(vec3(0.064, 0.058, 0.061), vec3(0.26, 0.21, 0.18), clamp(coarse + fine * 0.18, 0.0, 1.0));
        vec3 color = smoke + fire_color(heat) * brightness;
        radiance += color * (transmittance * absorbed);
        transmittance *= 1.0 - absorbed;
        if (transmittance < 0.04) { break; }
    }
    float opacity = 1.0 - transmittance;
    if (opacity < 0.01) { discard; }
    vec3 color = radiance / opacity;
    float peak = max(color.r, max(color.g, color.b));
    ALBEDO = color * ((1.0 - exp(-peak)) / max(peak, 0.0001));
    ALPHA = opacity;
}
