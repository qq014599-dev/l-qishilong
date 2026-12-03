shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// =============================================================================
// 第 1 节：可以在 Godot Inspector 中调节的沙漠颜色
// =============================================================================
// uniform 类似 GDScript 的公开变量。Godot 会把它们显示在材质面板中。
uniform vec3 sand_light : source_color = vec3(0.52, 0.34, 0.17);
uniform vec3 sand_mid : source_color = vec3(0.31, 0.19, 0.10);
uniform vec3 rock_dark : source_color = vec3(0.105, 0.085, 0.070);
uniform float dune_height = 1.15;
uniform float grit_strength = 0.32;

// terrain_position 把顶点阶段的位置传给像素阶段，让颜色固定在地面上。
varying vec3 terrain_position;


// =============================================================================
// 第 2 节：伪随机数和二维噪声
// =============================================================================
// GPU Shader 没有直接可用的“沙地纹理”，所以这里用数学函数产生稳定随机值。
float hash_21(vec2 point) {
	point = fract(point * vec2(123.34, 456.21));
	point += dot(point, point + 45.32);
	return fract(point.x * point.y);
}


float value_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 local = fract(point);
	vec2 smooth_local = local * local * (3.0 - 2.0 * local);
	float a = hash_21(cell);
	float b = hash_21(cell + vec2(1.0, 0.0));
	float c = hash_21(cell + vec2(0.0, 1.0));
	float d = hash_21(cell + vec2(1.0, 1.0));
	return mix(mix(a, b, smooth_local.x), mix(c, d, smooth_local.x), smooth_local.y);
}


// =============================================================================
// 第 3 节：叠加多层噪声形成大沙丘、小岩块和颗粒
// =============================================================================
// FBM 的思路是：低频噪声负责大形状，高频噪声负责小细节。
float fbm(vec2 point) {
	float result = 0.0;
	float amplitude = 0.5;
	for (int octave = 0; octave < 5; octave++) {
		result += value_noise(point) * amplitude;
		point = point * 2.03 + vec2(17.1, 9.2);
		amplitude *= 0.5;
	}
	return result;
}


// =============================================================================
// 第 4 节：顶点阶段，把平面真正变成崎岖地形
// =============================================================================
void vertex() {
	float broad_dunes = fbm(VERTEX.xz * 0.035);
	float broken_rocks = fbm(VERTEX.xz * 0.16 + vec2(30.0));
	float wind_ridges = sin(VERTEX.x * 0.22 + fbm(VERTEX.xz * 0.05) * 4.0) * 0.16;
	VERTEX.y += (broad_dunes - 0.48) * dune_height;
	VERTEX.y += (broken_rocks - 0.5) * 0.36 + wind_ridges;
	terrain_position = VERTEX;
}


// =============================================================================
// 第 5 节：像素阶段，根据高度和噪声生成沙粒、岩石与风蚀颜色
// =============================================================================
void fragment() {
	float broad_color = fbm(terrain_position.xz * 0.06);
	float grit = value_noise(terrain_position.xz * 3.6);
	float rock_mask = smoothstep(0.62, 0.86, fbm(terrain_position.xz * 0.32 + vec2(8.0)));
	float ridge_mask = smoothstep(0.46, 0.72, broad_color + terrain_position.y * 0.08);

	vec3 sand = mix(sand_mid, sand_light, ridge_mask);
	sand *= mix(1.0 - grit_strength, 1.0 + grit_strength * 0.55, grit);
	ALBEDO = mix(sand, rock_dark, rock_mask * 0.72);
	ROUGHNESS = mix(0.98, 0.82, rock_mask);
	METALLIC = 0.0;
}

