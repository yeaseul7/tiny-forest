global uniform vec4 forest_sun;

vec2 sun_neighbor(vec2 texel) {
	return texel * vec2(smoothstep(-0.24, 0.24, forest_sun.x) * 2.0 - 1.0, 1.0);
}
instance uniform vec4 frame_bounds = vec4(0.0, 0.0, 1.0, 1.0);
varying vec2 frame_position;

vec3 object_light(vec4 pixel, float neighbor_alpha, float strength) {
	vec3 c = pixel.rgb;
	float value = dot(c, vec3(0.25, 0.65, 0.1));
	float west = smoothstep(-0.24, 0.24, forest_sun.x);
	vec2 face = vec2(mix(1.0 - frame_position.x, frame_position.x, west), frame_position.y);
	float sun = 1.0 - dot(face, vec2(0.94, 1.06));
	float hi = smoothstep(0.26, 0.68, value);
	float lo = 1.0 - smoothstep(0.12, 0.54, value);
	float edge = step(0.42, pixel.a) * (1.0 - step(0.3, neighbor_alpha));
	// 계단식 명암으로 원화의 픽셀 경계를 유지한다.
	float light = floor((0.29 * sun + 0.26 * hi - 0.23 * lo - 0.04) * 14.0 + 0.5) / 14.0;
	// 빛을 받는 면의 밝은 픽셀과 외곽에만 크림색·호박색 빛을 얹는다.
	vec3 warm = mix(vec3(1.0, 0.54, 0.10), vec3(1.0, 0.87, 0.59), west);
	float facing = smoothstep(-0.18, 0.63, sun);
	float glint = floor((facing * (0.18 + 0.82 * hi) + edge * 0.45) * 6.0 + 0.5) / 6.0;
	vec3 lit = c + light * 0.12 * c + forest_sun.w * (glint * warm * 0.29 - lo * (1.0 - facing) * c * 0.14);
	return clamp(mix(c, lit, strength), 0.0, 1.0);
}
