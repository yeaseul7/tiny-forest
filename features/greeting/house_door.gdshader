shader_type canvas_item;

// 기존 문짝 원화를 왼쪽 경첩으로 접는다. 열린 부분에는 문틀의 짙은 그늘을 사용한다.
uniform float opened : hint_range(0.0, 1.0);
void fragment() {
	vec2 pixel = floor(UV / TEXTURE_PIXEL_SIZE);
	float width = max(1.0, round(20.0 * (1.0 - opened)));
	float x = pixel.x - 39.0;
	vec2 source = x < width ? vec2(39.0 + floor(x * 20.0 / width), pixel.y) : vec2(36.0, 51.0);
	COLOR = texture(TEXTURE, (source + 0.5) * TEXTURE_PIXEL_SIZE);
	if (x >= width) {
		COLOR.rgb *= 0.35;
	}
}
