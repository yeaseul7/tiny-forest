shader_type canvas_item;
render_mode unshaded, blend_add;

global uniform vec4 forest_sun;
uniform float night = 0.0;
uniform vec4 world_rect;
const float CELL_SIZE = 52.0;

float seed(float n) {
	return fract(52.982 * fract(n * 0.06711056));
}

float canopy(float x) {
	float i = floor(x);
	return mix(seed(i), seed(i + 1.0), smoothstep(0.0, 1.0, fract(x)));
}

void fragment() {
	vec2 world = world_rect.xy + UV * world_rect.zw;
	// 그림자가 뻗는 쪽으로 퍼지는 빛. 낮은 해일수록 한쪽에 모인다.
	float slope = forest_sun.x - night * 0.34;
	float source = 0.5 - slope * 0.54;
	float x = (UV.x - source) * world_rect.z;
	float y = UV.y * world_rect.w;
	float axis = (x - slope * y) / (1.0 + UV.y * 0.32);
	float u = axis + world_rect.x * 0.24 + sin(TIME * 0.36) * 2.0;
	float broad = canopy(u / 39.0);
	float fine = canopy(u / 9.0 + sin(TIME * 0.52) * 0.23);
	float streak = smoothstep(0.55, 0.89, canopy(u / 3.8));
	float shafts = smoothstep(0.31, 0.84, broad) * (0.17 + 0.68 * fine + 0.21 * streak);
	float falloff = 1.0 - smoothstep(0.0, 0.93, UV.y);
	float focus = 1.0 - smoothstep(0.0, 0.62, abs(axis) / world_rect.z);
	float glow = falloff * (0.4 + 0.6 * focus) * (0.22 * focus + shafts);
	vec3 sun = mix(vec3(1.0, 0.91, 0.57), vec3(1.0, 0.53, 0.21), max(0.0, -forest_sun.x));
	vec3 light = mix(sun * (0.16 + forest_sun.w * 0.15), vec3(0.09, 0.17, 0.31), night);

	// 작은 빛 입자는 월드에 고정해 카메라를 따라 움직이지 않게 한다.
	vec2 cell = floor(world / CELL_SIZE);
	float id = seed(dot(cell, vec2(1.0, 137.0))) * 413.0;
	float phase = seed(id) * 6.283;
	float t = TIME * (0.52 + 0.3 * seed(id + 2.0)) + phase;
	vec2 center = vec2(seed(id * 1.7), seed(id * 3.2)) * (CELL_SIZE - 24.0) + 12.0;
	center += vec2(sin(t), cos(0.72 * t + phase)) * 5.0;
	vec2 d = mod(world, CELL_SIZE) - center;
	float spark = 1.0 - smoothstep(0.5, 1.1, max(abs(d.x), abs(d.y)));
	float halo = 1.0 - smoothstep(0.0, 5.8, length(d));
	float pulse = smoothstep(0.12, 1.0, sin(t + phase));
	float motes = (spark + halo * (0.09 + 0.17 * night)) * pulse;
	motes *= mix(0.21 + glow * 0.92, 0.73, night);
	COLOR = vec4(light * glow + vec3(1.0, 0.85, 0.34) * motes, 1.0);
}
