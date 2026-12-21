shader_type canvas_item;
render_mode unshaded;

// 지면 기준 높이를 해의 반대쪽으로 투영한다. 뿌리와 발은 원점에 고정된다.
global uniform vec4 forest_sun;

void vertex() {
	float height = max(0.0, -VERTEX.y);
	VERTEX = vec2(VERTEX.x, 0.0) + height * forest_sun.xy;
}

void fragment() {
	float mask = step(0.45, texture(TEXTURE, UV).a);
	COLOR = vec4(0.055, 0.065, 0.105, mask * COLOR.a * forest_sun.z);
}
