shader_type canvas_item;

uniform float tile_size = 32.0;
uniform sampler2D soil_atlas : source_color, filter_nearest;
uniform bool rim_overlay = false;
uniform bool shade_ground = true;
uniform bool landscape = false;
uniform vec2 garden;
uniform vec2 workyard;
varying vec2 ground_position;
varying vec4 tint;

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy / tile_size;
	tint = COLOR;
}

void fragment() {
	vec4 surface = texture(TEXTURE, UV);
	vec3 grass = surface.rgb;
	if (rim_overlay) {
		// 오래된 테두리의 색 대신 같은 월드 위치의 계절 잔디를 쓴다.
		vec2 cell = floor(ground_position);
		float variant = mod(cell.x * 3.0 + cell.y, 4.0);
		vec2 local = fract(ground_position);
		grass = texture(soil_atlas, vec2((variant + local.x) / 4.0, local.y / 3.0)).rgb;
	}
	vec2 p = floor(ground_position * 16.0) / 16.0;
	float patch = sin(p.x * 0.83 + sin(p.y * 0.57)) + sin(p.y * 1.07 - p.x * 0.38)
		+ 0.40 * sin(dot(p, vec2(2.6, 1.7))) + 0.15 * sin(dot(p, vec2(6.1, -3.7)));
	float band = floor(clamp(patch * 1.6, -3.0, 3.0));
	vec3 color = grass * (1.0 + band * 0.035);
	if (patch > 1.90) {
		vec3 earth = texture(soil_atlas, vec2(fract(ground_position.x / 4.0), (1.0 + fract(ground_position.y)) / 3.0)).rgb;
		color = mix(color, earth, patch > 2.15 ? 0.67 : 0.32);
	}
	if (landscape) {
		float broad = sin(p.x * 0.62 + sin(p.y * 0.49)) + 0.7 * sin(p.y * 0.81 - p.x * 0.28);
		float clearing = smoothstep(-0.6, 0.85, broad);
		vec3 base = texture(soil_atlas, vec2(0.12, 0.18)).rgb;
		color = mix(base, grass, 0.16 + 0.70 * clearing) * (0.96 + 0.022 * floor(broad * 2.0));
		vec3 earth = texture(soil_atlas, vec2(fract(p.x / 4.0), (1.0 + fract(p.y)) / 3.0)).rgb;

		float yard = min(length((p - workyard) / vec2(2.0, 1.05)), length((p - garden) / vec2(2.25, 0.92)));
		float grain = 0.055 * sin(p.x * 4.5 + p.y * 2.3) + 0.03 * sin(p.y * 8.9);
		if (yard + grain < 1.0) {
			color = mix(color, earth, yard + grain < 0.83 ? 0.80 : 0.42);
		}
	}
	COLOR = vec4(shade_ground ? color : grass, rim_overlay ? surface.a : 1.0) * tint;
}
