shader_type canvas_item;
render_mode unshaded;

// 원본 수관의 픽셀만 옆으로 흔든다. 줄기와 절단면은 고정한다.
uniform vec4 source_pixels;
uniform float phase = 0.0;
uniform float sway = 0.0;
varying vec4 tree_tint;

void vertex() {
	tree_tint = COLOR;
}

void fragment() {
	vec2 source = UV / TEXTURE_PIXEL_SIZE;
	vec2 local = (source - source_pixels.xy) / source_pixels.zw;
	float canopy = 1.0 - smoothstep(0.35, 0.79, local.y);
	float ripple = sin(phase - 4.0 * local.y + 2.4 * local.x);
	float shift = round(sway * canopy * ripple * source_pixels.z / 96.0);
	source.x -= shift;
	vec4 ink = texture(TEXTURE, source * TEXTURE_PIXEL_SIZE);
	if (source.x < source_pixels.x || source.x >= source_pixels.x + source_pixels.z) {
		ink.a = 0.0;
	}
	COLOR = ink * tree_tint;
}
