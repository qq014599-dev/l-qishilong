shader_type sky;

// Petalwake's afternoon palette and sun scattering, with its cloud bake.
uniform sampler2D cloud_map : filter_linear_mipmap, repeat_enable;
uniform float overcast : hint_range(0.0, 1.0) = 0.0;
uniform vec3 overcast_color = vec3(0.35, 0.42, 0.52);

const vec3 REFERENCE_SUN = vec3(-0.5104065, 0.5591929, -0.6532905);
const vec3 ZENITH = vec3(0.05, 0.17, 0.56);
const vec3 MID = vec3(0.135, 0.38, 0.86);
const vec3 HORIZON = vec3(0.56, 0.76, 0.93);
const vec3 HALO = vec3(1.0, 0.8, 0.52);

void sky() {
	vec3 direction = EYEDIR;
	float elevation = max(direction.y, 0.0);
	float horizon = pow(1.0 - elevation, 5.0);
	vec3 sun_direction = LIGHT0_ENABLED ? LIGHT0_DIRECTION : REFERENCE_SUN;
	float sun_angle = dot(direction, sun_direction);
	float facing_sun = max(sun_angle, 0.0);
	float halo = pow(facing_sun, 7.0) * 0.20 + pow(facing_sun, 40.0) * 0.28
		+ pow(facing_sun, 600.0) * 1.4;
	vec3 blue = mix(mix(MID, ZENITH, pow(elevation, 0.62)), HORIZON, horizon);
	blue += HALO * halo * (0.55 + 0.9 * horizon);
	blue *= 1.0 - 0.14 * pow(max(-sun_angle, 0.0), 2.0) * (1.0 - horizon);

	vec2 uv = vec2(atan(direction.z, direction.x) / TAU + 0.5,
		sqrt(clamp(asin(elevation) * 0.63661977, 0.0, 0.99999)));
	uv.y = min(uv.y, 1.0 - 0.5 / float(textureSize(cloud_map, 0).y));
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	dx.x -= floor(dx.x + 0.5);
	dy.x -= floor(dy.x + 0.5);
	vec4 clouds = textureGrad(cloud_map, uv, dx, dy);
	vec3 clear_sky = blue * (1.0 - clouds.a) + clouds.rgb * 4.0;
	float disc = smoothstep(0.99982, 0.99994, sun_angle);
	if (!AT_CUBEMAP_PASS) {
		clear_sky += vec3(3.3, 3.0, 2.55) * (disc * 14.0 + pow(facing_sun, 3000.0) * 3.0)
			* pow(1.0 - clouds.a, 2.0) * (1.0 - overcast);
	}
	float cloud_light = dot(clouds.rgb * 4.0, vec3(0.2126, 0.7152, 0.0722));
	vec3 cloud_deck = overcast_color * (0.73 + 0.31 * horizon + 0.34 * clouds.a + 0.30 * cloud_light);
	vec3 sky_color = mix(clear_sky, cloud_deck, overcast);
	vec3 below_horizon = mix(HORIZON * vec3(0.55, 0.7, 0.85), overcast_color, overcast);
	COLOR = mix(sky_color, below_horizon, smoothstep(0.0, 0.08, -direction.y));
}
