shader_type canvas_item;

// 기존 문짝 원화를 왼쪽 경첩으로 접는다. 열린 부분에는 문틀의 짙은 그늘을 사용한다.
uniform float opened : hint_range(0.0, 1.0);
uniform float hinge_x;
uniform float door_width;
uniform vec2 shadow_pixel;
void fragment() {
	vec2 pixel = floor(UV / TEXTURE_PIXEL_SIZE);
	float width = max(1.0, round(door_width * (1.0 - opened)));
	float x = pixel.x - hinge_x;
	vec2 source = x < width ? vec2(hinge_x + floor(x * door_width / width), pixel.y) : shadow_pixel;
	COLOR = texture(TEXTURE, (source + 0.5) * TEXTURE_PIXEL_SIZE);
	if (x >= width) {
		COLOR.rgb *= 0.35;
	}
}
