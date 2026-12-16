// 원화의 한 프레임 안에서 왼쪽 위를 향한 빛을 계산한다.
instance uniform vec4 frame_bounds = vec4(0.0, 0.0, 1.0, 1.0);
varying vec2 frame_position;

vec3 object_light(vec4 pixel, float neighbor_alpha, float strength) {
	vec3 c = pixel.rgb;
	float value = dot(c, vec3(0.25, 0.65, 0.1));
	float sun = 1.0 - dot(frame_position, vec2(0.94, 1.06));
	float hi = smoothstep(0.26, 0.68, value);
	float lo = 1.0 - smoothstep(0.12, 0.54, value);
	float edge = step(0.42, pixel.a) * (1.0 - step(0.3, neighbor_alpha));
	// 계단식 명암으로 원화의 픽셀 경계를 유지한다.
	float light = floor((0.29 * sun + 0.26 * hi - 0.23 * lo - 0.04) * 14.0 + 0.5) / 14.0;
	vec3 warm = vec3(1.0, 0.84, 0.45);
	vec3 dark = vec3(0.96, 0.99, 0.66);
	vec3 lit = c + max(light, 0.0) * warm * (0.28 + 0.36 * c) + min(light, 0.0) * c * dark;
	lit += edge * warm * 0.094 * step(0.05, value);
	lit += lo * vec3(0.012, 0.006, 0.025);
	return clamp(mix(c, lit, strength), 0.0, 1.0);
}
