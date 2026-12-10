shader_type canvas_item;

uniform float saturation : hint_range(0.0, 1.0) = 1.0;
uniform vec4 shadow_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 highlight_color : source_color = vec4(1.0);

uniform vec4 woody_roof_tint : source_color = vec4(0.0);

void fragment() {
	// 우디 집 지붕의 남색 기와만 바꾼다. 같은 팔레트의 기단은 원래 색을 쓴다.
	if (woody_roof_tint.a > 0.0 && UV.y < 49.0 / 92.0) {
		vec3 pixel = texture(TEXTURE, UV).rgb;
		if (pixel.b > pixel.r && pixel.b > pixel.g) {
			COLOR.rgb *= woody_roof_tint.rgb * (pixel.r / 0.48) / max(pixel, vec3(0.001));
		}
	}
	float luma = dot(COLOR.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 toned = mix(vec3(luma), COLOR.rgb, saturation);
	COLOR.rgb = mix(shadow_color.rgb, highlight_color.rgb, toned);
}
