shader_type canvas_item;
#include "res://config/art/object_light.gdshaderinc"

void vertex() {
	frame_position = (VERTEX - frame_bounds.xy) / frame_bounds.zw;
}

void fragment() {
	COLOR.rgb = object_light(COLOR, texture(TEXTURE, UV - sun_neighbor(TEXTURE_PIXEL_SIZE)).a, 1.0);
}
