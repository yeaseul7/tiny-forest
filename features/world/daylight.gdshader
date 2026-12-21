shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D field : hint_screen_texture, repeat_disable, filter_nearest;
uniform float hour = 12.0;
uniform float overcast = 0.0;

void fragment() {
	vec3 base = textureLod(field, SCREEN_UV, 0.0).rgb;
	// 환경광만 보정한다. 광원과 그림자는 월드 좌표에서 먼저 그린다.
	float return_to_dawn = smoothstep(21.9, 22.0, hour);
	float dawn = 1.0 - smoothstep(6.0, 10.0, hour) + return_to_dawn;
	float dusk = smoothstep(16.0, 18.5, hour) * (1.0 - smoothstep(18.5, 20.5, hour));
	float night = smoothstep(18.5, 20.5, hour) * (1.0 - return_to_dawn);
	vec3 sky = vec3(0.017, 0.018, 0.032) * dawn + vec3(0.023, 0.012, 0.033) * dusk;
	vec3 tone = base + (sky - base * (0.065 * dawn + 0.105 * dusk)) * (1.0 - overcast);
	// 달빛으로 암부를 들어 올리되 창문과 모닥불의 따뜻한 색은 유지한다.
	float shade = 1.0 - smoothstep(0.12, 0.62, max(base.r, base.g));
	tone += vec3(0.024, 0.037, 0.095) * shade * night;
	COLOR = vec4(tone, 1.0);
}
