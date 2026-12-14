shader_type canvas_item;

uniform float tile_size = 32.0;
uniform sampler2D soil_atlas : source_color, filter_nearest;
uniform bool rim_overlay = false;
uniform bool shade_ground = true;
uniform bool landscape = false;
uniform vec2 garden;
uniform vec2 workyard;
uniform vec4 hall_yard;
uniform vec4 tent_yard;
varying vec2 ground_position;
varying vec4 tint;

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy / tile_size;
	tint = COLOR;
}

float yard_edge(vec2 point, vec4 yard, float corner) {
	if (yard.z <= 0.0 || yard.w <= 0.0) {
		return 1000.0;
	}
	vec2 extent = yard.zw * 0.5;
	vec2 inset = abs(point - (yard.xy + extent)) - (extent - vec2(corner));
	return length(max(inset, vec2(0.0))) + min(max(inset.x, inset.y), 0.0) - corner;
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
	if (hall_yard.z > 0.0 || tent_yard.z > 0.0) {
		float edge = min(yard_edge(p, hall_yard, 0.32), yard_edge(p, tent_yard, 0.48));
		edge += 0.045 * sin(p.x * 9.0 + p.y * 7.0) + 0.035 * sin(p.x * 17.0 - p.y * 19.0);
		if (edge < 0.0) {
			// 큰길과 같은 흙 원화를 같은 월드 좌표에서 읽어 마당 입구에 이음새를 남기지 않는다.
			vec2 soil_uv = vec2(fract(ground_position.x / 4.0), (1.0 + fract(ground_position.y)) / 3.0);
			vec3 dirt = texture(soil_atlas, soil_uv).rgb;
			vec3 matte = texture(soil_atlas, vec2(0.375, 0.5)).rgb;
			vec3 packed_soil = mix(matte, dirt, 0.58) * vec3(0.98, 1.03, 1.04);
			color = mix(color, packed_soil, edge < -0.09 ? 1.0 : 0.55);
		}
	}
	COLOR = vec4(shade_ground ? color : grass, rim_overlay ? surface.a : 1.0) * tint;
}
