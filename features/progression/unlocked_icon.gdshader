shader_type canvas_item;

uniform vec4 olive : source_color = vec4(0.49, 0.54, 0.29, 1.0);

void fragment() {
	if (COLOR.a == 0.0) {
		vec2 step_x = vec2(TEXTURE_PIXEL_SIZE.x, 0.0);
		vec2 step_y = vec2(0.0, TEXTURE_PIXEL_SIZE.y);
		float neighbor = max(texture(TEXTURE, UV - step_x).a, texture(TEXTURE, UV + step_x).a);
		neighbor = max(neighbor, max(texture(TEXTURE, UV - step_y).a, texture(TEXTURE, UV + step_y).a));
		COLOR = vec4(olive.rgb, neighbor * olive.a);
	}
}
