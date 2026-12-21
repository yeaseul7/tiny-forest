shader_type canvas_item;

#include "res://config/art/object_light.gdshaderinc"
uniform bool align_front;

// 정면 시트의 두 눈 중심은 발 기준점보다 오른쪽으로 원본 0.5px에 있다.
// 화면에서 그 중심을 픽셀 경계에 맞춰 양쪽 눈이 같은 너비로 샘플링되게 한다.
void vertex() {
	frame_position = (VERTEX - frame_bounds.xy) / frame_bounds.zw;
	if (align_front) {
		mat4 to_screen = CANVAS_MATRIX * MODEL_MATRIX;
		float center = to_screen[3].x + 0.5 * to_screen[0].x;
		VERTEX.x += (round(center) - center) / to_screen[0].x;
	}
}

void fragment() {
	COLOR.rgb = object_light(COLOR, texture(TEXTURE, UV - sun_neighbor(TEXTURE_PIXEL_SIZE)).a, 0.65);
}
