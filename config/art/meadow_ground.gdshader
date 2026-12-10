shader_type canvas_item;

uniform float tile_size = 32.0;
uniform sampler2D soil_atlas : source_color, filter_nearest;
uniform bool landscape = false;
uniform vec2 origin;
uniform vec2 pond_center;
uniform vec2 pond_radii = vec2(1.0);
uniform vec2 garden;
uniform vec2 workyard;
varying vec2 ground_position;
varying vec4 tint;

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy / tile_size;
	tint = COLOR;
}

void fragment() {
	vec2 p = floor(ground_position * 16.0) / 16.0;
	float patch = sin(p.x * 0.83 + sin(p.y * 0.57)) + sin(p.y * 1.07 - p.x * 0.38)
		+ 0.40 * sin(dot(p, vec2(2.6, 1.7))) + 0.15 * sin(dot(p, vec2(6.1, -3.7)));
	vec3 grass = texture(TEXTURE, UV).rgb;
	float band = floor(clamp(patch * 1.6, -3.0, 3.0));
	vec3 color = grass * (1.0 + band * 0.035);
	if (patch > 1.90) {
		vec3 earth = texture(soil_atlas, vec2(fract(ground_position.x / 4.0), (1.0 + fract(ground_position.y)) / 3.0)).rgb;
		color = mix(color, earth, patch > 2.15 ? 0.67 : 0.32);
	}
	if (landscape) {
		vec2 local = p - origin;
		float broad = sin(p.x * 0.62 + sin(p.y * 0.49)) + 0.7 * sin(p.y * 0.81 - p.x * 0.28);
		float clearing = smoothstep(-0.6, 0.85, broad);
		vec3 base = texture(soil_atlas, vec2(0.12, 0.18)).rgb;
		color = mix(base, grass, 0.16 + 0.70 * clearing) * (0.96 + 0.022 * floor(broad * 2.0));
		vec3 earth = texture(soil_atlas, vec2(fract(p.x / 4.0), (1.0 + fract(p.y)) / 3.0)).rgb;

		// 북쪽의 낮은 둔덕은 양끝에서 평지로 낮아진다.
		float bank = local.y + 5.85 + 0.85 * sin(local.x * 0.49) + 0.23 * sin(local.x * 1.73) + 0.055 * sin(local.x * 6.5);
		float rise = smoothstep(-13.0, -7.0, local.x) * (1.0 - smoothstep(4.5, 10.0, local.x));
		if (bank < 0.0) {
			color *= 1.0 + rise * 0.065;
		} else if (bank < (0.15 + 0.075 * sin(local.x * 1.13)) * rise) {
			color = mix(color, earth * 0.74, 0.83);
		} else if (bank < (0.28 + 0.08 * sin(local.x * 1.13)) * rise) {
			color *= 0.78;
		}

		float yard = min(length((p - workyard) / vec2(2.0, 1.05)), length((p - garden) / vec2(2.25, 0.92)));
		float grain = 0.055 * sin(p.x * 4.5 + p.y * 2.3) + 0.03 * sin(p.y * 8.9);
		if (yard + grain < 1.0) {
			color = mix(color, earth, yard + grain < 0.83 ? 0.80 : 0.42);
		}

		vec2 q = (p - pond_center) / pond_radii;
		if (length(q) < 1.45) {
			float sector = 6.2831853 / 16.0;
			float angle = atan(q.y, q.x);
			float a = floor(angle / sector) * sector;
			float b = a + sector;
			float ra = 1.0 + 0.12 * sin(2.0 * a + 0.5) + 0.06 * cos(3.0 * a);
			float rb = 1.0 + 0.12 * sin(2.0 * b + 0.5) + 0.06 * cos(3.0 * b);
			float shore = length(q) * (sin(b - angle) / ra + sin(angle - a) / rb) / sin(sector);
			if (shore < 1.16) {
				if (shore > 1.06) {
					color = mix(color, earth, 0.53);
				} else if (shore >= 1.0) {
					color = earth * vec3(0.72, 0.81, 0.68);
				} else {
					vec3 water = shore > 0.83 ? vec3(0.40, 0.66, 0.58) : vec3(0.26, 0.52, 0.53);
					if (length((q + vec2(0.12, 0.24)) * vec2(0.94, 1.25)) + 0.09 * sin(q.x * 6.1) < 0.64) {
						water = vec3(0.22, 0.46, 0.49);
					}
					float ripple = sin(p.y * 39.0 + sin(p.x * 2.2)) + 0.7 * sin(p.x * 4.8 + p.y);
					color = water + (ripple > 1.47 ? vec3(0.13, 0.16, 0.12) : vec3(0.0));
				}
			}
		}
	}
	COLOR = vec4(color, 1.0) * tint;
}
