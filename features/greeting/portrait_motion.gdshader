shader_type canvas_item;

uniform float seconds;
// 눈 영역과 동작 거리는 높이 100을 기준으로 정한다.
uniform vec4 eyes;
uniform bool pair;
uniform bool speaking_left;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 size = vec2(textureSize(TEXTURE, 0));
	vec2 pos = UV * size;
	vec2 span = fwidth(pos);
	float unit = size.y / 100.0;
	float delay = pair && ((UV.x < 0.5) != speaking_left) ? 0.55 : 0.0;
	float t = max(seconds - delay, 0.0);
	float nod = smoothstep(0.04, 0.26, t) - smoothstep(0.31, 0.56, t);
	float breath = 0.5 - 0.5 * cos(t * TAU / 2.8);
	float weight = 1.0 - smoothstep(0.47, 0.83, UV.y);
	pos.y += (breath - 2.0 * nod) * weight * unit;
	float blink = min(abs(t - 1.04), abs(t - 4.32));
	if (blink < 0.08 && all(greaterThanEqual(pos, eyes.xy * unit)) && all(lessThan(pos, eyes.zw * unit))) {
		pos.x += size.y;
	}

	// 한 화면 픽셀에 걸치는 원본 픽셀을 면적에 따라 합친다.
	// 투명 영역의 색이나 시트 옆 칸이 외곽선에 섞이지 않도록 한다.
	vec2 frame_size = pair ? size : size.yy;
	vec2 origin = vec2(floor(pos.x / frame_size.x) * frame_size.x, 0.0);
	vec2 lo = max(pos - span * 0.5, origin);
	vec2 hi = min(pos + span * 0.5, origin + frame_size);
	vec4 sum = vec4(0.0);
	for (float y = floor(lo.y); y < hi.y; y++) {
		float height = min(hi.y, y + 1.0) - max(lo.y, y);
		for (float x = floor(lo.x); x < hi.x; x++) {
			float width = min(hi.x, x + 1.0) - max(lo.x, x);
			vec4 pixel = texelFetch(TEXTURE, ivec2(int(x), int(y)), 0);
			sum += vec4(pixel.rgb, 1.0) * (pixel.a * width * height);
		}
	}
	COLOR = vec4(sum.rgb / max(sum.a, 0.00001), sum.a / (span.x * span.y)) * tint;
}
