shader_type canvas_item;

uniform sampler2D terrain : source_color, filter_nearest;
uniform vec4 earth_tint : source_color = vec4(1.0);
uniform float tile_size = 32.0;
varying vec2 ground;
varying vec4 tint;

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy / tile_size;
	tint = COLOR;
}

void fragment() {
	// 갈림길에서 여러 길이 만나도 같은 땅의 흙 알갱이와 명암을 쓴다.
	vec2 block = floor(ground * 16.0);
	float grain = fract(sin(dot(block, vec2(12.9898, 78.233))) * 4375.5453);
	vec3 dirt = texture(terrain, vec2(fract(ground.x / 4.0), (1.0 + fract(ground.y)) / 3.0)).rgb;
	float edge = abs(UV.y * 2.0 - 1.0);
	float mask = step(edge, 0.92 + 0.08 * grain);
	COLOR = vec4(dirt * (grain > 0.96 ? 0.93 : 1.0), mask) * tint * earth_tint;
}
