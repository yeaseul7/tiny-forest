shader_type canvas_item;

// SpeechMotion.Kind 순서. 좌표는 각 원화의 왼쪽 위를 기준으로 한다.
uniform int kind;
uniform bool looking_ahead;
uniform sampler2D blink_sheet : source_color, filter_nearest, repeat_disable;
uniform float phase = 0.0;
uniform vec2 origin;
uniform bool raised = false;
varying vec2 pixel;
varying vec4 tint;

void vertex() {
	pixel = VERTEX - origin;
	tint = COLOR;
}

float pulse(float time, float start, float end) {
	return smoothstep(start, mix(start,end,0.42), time) - smoothstep(mix(start,end,0.57), end, time);
}

void fragment() {
	vec2 p = floor(pixel);
	float h = -(origin.y + p.y);
	float breath = 0.5 - 0.5 * cos(phase * TAU * 2.0);
	float nod = pulse(phase, 0.02, 0.18);
	vec2 shift = vec2(0.0, breath * smoothstep(20.0, 36.0, h) - 2.0 * nod * smoothstep(35.0, 50.0, h));
	if (kind == 1) {
		float chuckle = (0.5 - 0.5 * cos(phase * TAU * 16.0)) * (1.0 - smoothstep(0.16,0.19,phase));
		shift.y = (breath + 2.0 * chuckle) * smoothstep(27.0, 56.0, h);
		shift.x = -chuckle * pulse(h, 27.0, 62.0);
	} else if (kind == 2 || kind == 3) {
		shift.y = (breath - nod) * smoothstep(23.0, 43.0, h);
		shift.x = kind == 3 ? -1.0 * pulse(phase, 0.02, 0.34) * smoothstep(46.0, 60.0, h) : 0.0;
	} else if (kind == 4) {
		// 순덕은 손에 든 나물과 바구니를 그대로 두고 얼굴을 든다.
		shift.y = (breath + 2.0 * pulse(phase, 0.0, 0.28) - nod) * (1.0 - smoothstep(21.0, 37.0, p.y));
	} else if (kind == 5 || kind == 6) {
		bool left = p.x < 24.0;
		bool speaking = left == (kind == 5);
		float answer = pulse(phase, 0.15, 0.29);
		float laugh = pulse(phase, 0.01, 0.085) + pulse(phase, 0.09, 0.165);
		float gesture = speaking ? (left ? -1.5 * nod : 1.5 * laugh) : -1.5 * answer;
		shift.y = (gesture + (speaking ? breath : 0.0)) * (1.0 - smoothstep(17.0, 29.0, p.y));
	}
	vec2 src = p + round(shift);
	// 들어 올린 소매가 있던 곳은 같은 앞치마의 바로 아래 천으로 잇는다.
	if (raised && kind == 2 && p.x >= 24.0 && p.y >= 38.0 && p.y < 46.0) {
		if (p.x > 35.0) { discard; }
		src.y = p.y + 8.0;
	}
	if (raised && kind == 3 && p.x >= 33.0 && p.y >= 36.0 && p.y < 65.0) {
		if (p.x > 33.0) { discard; }
		src.x = 32.0;
	}
	if (src.y < 0.0) { discard; }
	COLOR = texture(TEXTURE, UV + (src - p) * TEXTURE_PIXEL_SIZE) * tint;
	// 평상과 창가에서는 발선을 기준으로 정면 대기의 눈 위치를 맞춘다.
	if (looking_ahead) {
		bool left = src.x < 24.0;
		float eye_y = src.y + origin.y + 41.0;
		float when = left ? 0.31 : 0.19;
		if (abs(phase - when) < 0.016 && eye_y >= 11.0 && eye_y <= 16.0) {
			vec2 point = vec2(src.x + (left ? 48.0 : 144.0), eye_y);
			COLOR = texture(blink_sheet, (point + 0.5) / vec2(192.0, 41.0)) * tint;
		}
	}
}
