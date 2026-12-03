shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;

// A low-opacity terrain mist illusion for Compatibility, not native volumetrics.
// Normal depth testing lets hills, soldiers and the dragon occlude these cards.
uniform float mist_opacity : hint_range(0.0, 1.0) = 0.10;
uniform float mist_speed : hint_range(0.0, 4.0) = 0.5;
uniform float mist_density : hint_range(0.0, 5.0) = 1.0;
uniform float height_falloff : hint_range(0.0, 8.0) = 0.0;
uniform float noise_scale : hint_range(0.1, 4.0) = 1.0;
uniform float edge_softness : hint_range(0.1, 1.0) = 0.84;
uniform vec2 field_extent = vec2(66.0,44.0);
uniform vec2 wind_direction = vec2(0.030,-0.012);
uniform vec4 mist_color : source_color = vec4(0.78, 0.71, 0.56, 1.0);
uniform float elapsed_time = 0.0;
uniform vec2 field_center = vec2(0.0);

varying vec3 world_position;
varying vec4 card_data;

float hash_2d(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 weight = fract(point);
	weight = weight * weight * (3.0 - 2.0 * weight);
	return mix(mix(hash_2d(cell), hash_2d(cell + vec2(1.0, 0.0)), weight.x),
		mix(hash_2d(cell + vec2(0.0, 1.0)), hash_2d(cell + vec2(1.0)), weight.x), weight.y);
}

void vertex() {
	card_data = INSTANCE_CUSTOM;
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 to_camera = INV_VIEW_MATRIX[3].xyz - center;
	vec3 right = vec3(to_camera.z, 0.0, -to_camera.x);
	if (length(right) < 0.001) {
		right = vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z);
	}
	if (length(right) < 0.001) {
		right = vec3(1.0, 0.0, 0.0);
	}
	right = normalize(right);
	vec3 up = vec3(0.0, 1.0, 0.0);
	// Yaw only: the base remains on the ground even when the camera pitches.
	mat4 billboard = mat4(
		vec4(right * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(up * length(MODEL_MATRIX[1].xyz), 0.0),
		vec4(cross(right, up), 0.0), vec4(center, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * billboard;
	world_position = (billboard * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 flow = wind_direction * elapsed_time * mist_speed;
	// Coherent world noise drifts gently across the fixed terrain cells.
	vec2 sample_point = (world_position.xz * 0.065 + world_position.y * vec2(0.019, 0.13))*noise_scale;
	float broad = value_noise(sample_point + flow);
	float fine = value_noise(sample_point * 2.43 - flow * 0.61 + vec2(9.2, 3.7));
	float density = smoothstep(0.17, 0.83, broad * 0.74 + fine * 0.26);
	vec2 shape = UV * 2.0 - 1.0;
	shape.x += (broad - 0.5) * 0.13;
	float feather = 1.0 - smoothstep(1.0-edge_softness, 1.0, length(shape * vec2(0.91, 1.0)));
	float near_fade = smoothstep(7.0, 18.0, distance(INV_VIEW_MATRIX[3].xyz, world_position));
	// Entering/leaving grid rows fade at the perimeter before they are recycled.
	float field_distance = length((world_position.xz - field_center) / field_extent);
	float field_fade = 1.0 - smoothstep(0.52, 1.0, field_distance);
	ALBEDO = mist_color.rgb;
	float vertical_fade = exp2(-height_falloff*(1.0-UV.y));
	ALPHA = min(0.85, mist_opacity * 0.80 * mist_density) * mix(0.24, 1.0, density)
		* feather * near_fade * field_fade * card_data.g * vertical_fade;
}
