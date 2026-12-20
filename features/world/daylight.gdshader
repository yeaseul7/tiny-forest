shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D field : hint_screen_texture, repeat_disable, filter_nearest;
uniform float hour = 12.0;
uniform float overcast = 0.0;

void fragment() {
	vec3 base = textureLod(field, SCREEN_UV, 0.0).rgb;
	float light = dot(base, vec3(0.299, 0.587, 0.114));
	float sunlit = smoothstep(0.16, 0.72, light);
	// 아침은 좌상단에서, 해 질 녘은 반대편에서 낮은 빛이 스민다.
	float dawn_light = 1.0 - smoothstep(0.0, 1.05, dot(SCREEN_UV, vec2(0.67, 0.60)));
	float evening_light = smoothstep(-0.36, 0.80, dot(SCREEN_UV, vec2(0.85, -0.56)));
	vec3 morning = base * vec3(1.0, 1.03, 0.89) + vec3(0.024, 0.033, 0.052);
	morning += dawn_light * vec3(0.15, 0.095, 0.04) + sunlit * vec3(0.11, 0.066, 0.005);

	// 그늘은 자주색으로 남기고 밝은 잎과 지붕만 꿀빛으로 물들인다.
	vec3 sunset = base * vec3(0.94, 0.78, 0.79) + vec3(0.048, 0.006, 0.082);
	sunset += (sunlit * 0.85 + evening_light * 0.65) * vec3(0.19, 0.066, 0.005);
	vec3 dusk = base * vec3(0.69, 0.58, 0.84) + vec3(0.056, 0.026, 0.115);
	dusk += evening_light * vec3(0.145, 0.045, 0.028) * (0.4 + sunlit);

	// 달빛에는 녹색 잎과 흙의 명도 차를 살리고, 창가와 불꽃의 온기는 남긴다.
	vec3 night = base * vec3(0.38, 0.53, 0.84) + vec3(0.018, 0.035, 0.115);
	night += light * vec3(0.014, 0.067, 0.28) + sunlit * vec3(0.04, 0.055, 0.095);
	night += overcast * base * vec3(0.19, 0.20, 0.10);
	float amber = smoothstep(0.56, 1.0, base.r) * smoothstep(0.30, 0.58, base.r - base.b);
	amber *= smoothstep(0.13, 0.38, base.g - base.b);
	vec3 lamplight = base * vec3(0.94, 0.92, 0.90) + vec3(0.05, 0.02, 0.08);
	night = mix(night, lamplight, amber * 0.92);
	dusk = mix(dusk, lamplight, amber * 0.77);

	morning = mix(morning, base, 0.68 * overcast);
	sunset = mix(sunset, base, 0.75 * overcast);
	dusk = mix(dusk, base, 0.4 * overcast);
	vec3 tone = mix(morning, base, smoothstep(6.5, 10.0, hour));
	tone = mix(tone, sunset, smoothstep(16.0, 18.5, hour));
	tone = mix(tone, dusk, smoothstep(18.5, 19.25, hour));
	tone = mix(tone, night, smoothstep(19.25, 20.25, hour));
	tone = mix(tone, morning, smoothstep(21.9, 22.0, hour));
	COLOR = vec4(tone, 1.0);
}
