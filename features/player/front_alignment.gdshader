shader_type canvas_item;

#include "res://config/art/object_light.gdshaderinc"
uniform vec2 face_anchor;

// 발이 고정된 시트에서도 얼굴은 자세에 따라 이동한다. 눈높이를 화면의 정수
// 픽셀로 맞춰 비정수 배율에서 같은 얼굴이 매번 같은 픽셀로 표시되게 한다.
void vertex() {
	frame_position = (VERTEX - frame_bounds.xy) / frame_bounds.zw;
	mat4 to_screen = CANVAS_MATRIX * MODEL_MATRIX;
	mat2 basis = mat2(to_screen[0].xy, to_screen[1].xy);
	if (abs(determinant(basis)) > 0.0001) {
		// 세로는 정면 대기 눈높이를 원점으로 둬 대기 시의 발선과 표본을 유지한다.
		vec2 eye = to_screen[3].xy + basis * (face_anchor + vec2(0.0, 40.0));
		VERTEX += inverse(basis) * (round(eye) - eye);
	}
}

void fragment() {
	COLOR.rgb = object_light(COLOR, texture(TEXTURE, UV - sun_neighbor(TEXTURE_PIXEL_SIZE)).a, 0.65);
}
