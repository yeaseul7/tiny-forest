shader_type canvas_item;

uniform float seconds;
uniform float frame_height;
uniform vec4 eye_a;
uniform vec4 eye_b;
uniform bool pair;
uniform vec4 samples;
uniform bool speaking_left;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

// 작은 대화창에서도 선이 사라지지 않도록 원화에서 두 픽셀 두께로 눈을 감는다.
vec2 eyelid(vec2 p, vec4 area, float close) {
	vec2 pos = p - area.xy;
	if (close <= 0.0 || any(lessThan(pos, vec2(0.0))) || any(greaterThanEqual(pos, area.zw))) {
		return p;
	}
	float row = floor(area.w * 0.61);
	float edge = abs((pos.x + 0.5) / area.z - 0.5);
	float lash = row - step(0.34, edge);
	vec2 sample_point = p;
	if (close >= 0.7 && (pos.y == lash || pos.y == lash - 1.0)) {
		sample_point.xy = area.xy + floor(vec2(area.z * 0.55, 1.0));
		if (samples.x > 0.0) { sample_point = samples.xy; }
	} else if (close >= 0.7 || abs(pos.y - row) > area.w * 0.28) {
		sample_point = area.xy + vec2(floor(area.z * 0.5), -1.0);
		if (samples.z > 0.0) { sample_point = samples.zw; }
	}
	return sample_point;
}

void fragment() {
	vec2 pos = floor(UV / TEXTURE_PIXEL_SIZE);
	float delay = pair && ((pos.x < 84.0) != speaking_left) ? 0.55 : 0.0;
	float t = max(seconds - delay, 0.0);
	float nod = smoothstep(0.04, 0.26, t) - smoothstep(0.31, 0.56, t);
	float breath = 0.5 - 0.5 * cos(t * TAU / 2.8);
	float weight = 1.0 - smoothstep(0.47, 0.83, pos.y / frame_height);
	vec2 src = pos + vec2(0.0, round((breath - 2.0 * nod) * weight));
	float blink = min(abs(t - 1.04), abs(t - 4.32));
	float close = 1.0 - smoothstep(0.048, 0.106, blink);
	src = eyelid(eyelid(src, eye_a, close), eye_b, close);
	COLOR = texture(TEXTURE, UV + (src - pos) * TEXTURE_PIXEL_SIZE) * tint;
	if (src.y < 0.0) { COLOR.a = 0.0; }
}
