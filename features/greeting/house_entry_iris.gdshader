shader_type canvas_item;
render_mode unshaded;

uniform float aperture : hint_range(0.0, 1.0) = 1.0;
uniform vec2 rect_size;
const float HALF_FEATHER = 7.0;

void fragment() {
	vec2 center = rect_size * 0.5;
	vec2 pixel = floor(UV * rect_size) + vec2(0.5);
	float radius = mix(-HALF_FEATHER, length(center) + HALF_FEATHER, aperture);
	float opacity = smoothstep(radius - HALF_FEATHER, radius + HALF_FEATHER, distance(pixel, center));
	COLOR = vec4(0.0, 0.0, 0.0, opacity);
}
