shader_type canvas_item;

uniform float phase = 0.0;
varying float height_from_feet;
varying vec4 tint;

void vertex() {
	// 정면과 뒷모습은 시트의 크기가 달라도 발이 같은 원점에 놓인다.
	height_from_feet = -VERTEX.y;
	tint = COLOR;
}

void fragment() {
	// 두 번 숨을 쉬는 동안 한 번 짧게 끄덕인다. 앞치마 아래와 발은 고정한다.
	float breath = 0.5 - 0.5 * cos(phase * TAU * 2.0);
	float nod = smoothstep(0.05, 0.10, phase) - smoothstep(0.12, 0.19, phase);
	float lift = round(breath * smoothstep(24.0, 32.0, height_from_feet));
	float dip = round(2.0 * nod * smoothstep(39.0, 47.0, height_from_feet));
	vec2 sample_uv = UV + vec2(0.0, lift - dip) * TEXTURE_PIXEL_SIZE;
	COLOR = texture(TEXTURE, sample_uv) * tint;
}
