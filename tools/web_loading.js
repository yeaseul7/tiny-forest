// Godot이 내려오는 동안 title_farm.tscn과 같은 원화, 좌표, 12초 주기를 사용한다.
(() => {
	const status = document.getElementById("status");
	const canvas = document.createElement("canvas");
	const ctx = canvas.getContext("2d");
	if (!ctx) return;
	canvas.id = "loading-farm";
	canvas.setAttribute("aria-hidden", "true");
	status.prepend(canvas);

	const tint = [[1, 1, 1], [0.88, 0.93, 1], [0.72, 0.82, 0.94], [1, 0.97, 0.91]];
	const rain = [0, 0, 0.88, 0.45];
	const {sin, PI, round, max, min, random} = Math;
	const duration = () => 12 + 8 * random();
	const state = {time: 0, sky: 0, previous: 0, weatherTime: 0, duration: duration()};
	let garden, lap, head, sparrow, streak;
	let frame, fallback, last;
	let rainTime = 0;
	let zoom, x, y, logoBottom;

	function fit() {
		const scale = max(1, Math.floor(min(status.clientWidth / 704, status.clientHeight / 448)));
		canvas.width = Math.ceil(status.clientWidth / scale);
		canvas.height = Math.ceil(status.clientHeight / scale);
		ctx.imageSmoothingEnabled = false;
		zoom = max(canvas.width / 1571, canvas.height / 1001);
		x = round((canvas.width - 1571 * zoom) * 0.5);
		y = round((canvas.height - 1001 * zoom) * 0.75);
		const logoScale = min(canvas.width / 704, canvas.height / 448);
		logoBottom = (round(40 * logoScale) + 79 * logoScale - y) / zoom;
	}

	function smooth(start, end, t) {
		const u = min(1, max(0, (t - start) / (end - start)));
		return u * u * (3 - 2 * u);
	}

	function boot(t, side) {
		const lift = smooth(0, 0.36, t) - smooth(0.39, 0.59, t);
		const bounce = smooth(0.59, 0.66, t) - smooth(0.66, 0.77, t);
		const tilt = smooth(0.06, 0.41, t) - smooth(0.41, 0.65, t);
		ctx.save();
		ctx.translate(side === 1 ? 507 : 549, 379 - round(12 * lift + 3 * bounce));
		ctx.rotate(side * round(2 + 12 * tilt) * PI / 180);
		ctx.drawImage(lap, side === 1 ? 274 : 320, 0, 46, 46, side === 1 ? -24 : -20, 0, 46, 46);
		ctx.restore();
	}

	function farmer(t) {
		const beat = t % 4;
		const phase = beat < 3.2 ? beat % 1.6 : 0;
		ctx.save();
		// 장화는 벤치 앞판 뒤에서만 움직인다.
		ctx.beginPath();
		ctx.rect(1040, 725, 130, 60);
		ctx.clip();
		ctx.translate(775.3, 478);
		ctx.scale(0.62, 0.62);
		boot(phase, 1);
		boot(phase - 0.8, -1);
		ctx.restore();

		ctx.save();
		ctx.translate(775.3, 478);
		ctx.scale(0.62, 0.62);
		ctx.drawImage(lap, 0, 0, 102, 95, 484, 235, 102, 95);
		ctx.drawImage(lap, 0, 78, 102, 46, 484, 313, 102, 46);
		ctx.translate(535, 334);
		ctx.drawImage(lap, 152, 0, 68, 116, 19, -88, 68, 116);
		ctx.scale(-1, 1);
		ctx.drawImage(lap, 152, 0, 68, 116, 19, -88, 68, 116);
		ctx.scale(-1, 1);
		ctx.drawImage(lap, 104, 0, 45, 122, -17, -102, 45, 122);
		ctx.drawImage(head, -64, -215);
		ctx.restore();
	}

	function bird(t, perch, departure) {
		if (t >= departure + 3.2) return;
		let bx = perch, by = 663, pose = Number(t > 3.18);
		if (t < 3 || t >= departure) {
			const u = t < 3 ? t / 3 : 1 - (t - departure) / 3.2;
			const edge = -x / zoom - 40;
			const height = max(365, logoBottom + 80);
			const arc = (t < 3 ? 0.35 : 0.23) * (663 - height);
			bx = edge + (perch - edge) * u;
			by = height + (663 - height) * u - sin(PI * u) * arc - sin(6 * PI * u) * 4;
			pose = 6 + Math.floor(t * 8) % 2;
		}
		ctx.save();
		ctx.translate(round(bx), round(by));
		ctx.scale(t >= departure - 0.5 ? -2.1 : 2.1, 2.1);
		ctx.drawImage(sparrow, pose * 32, 0, 32, 32, -16, -29, 32, 32);
		ctx.restore();
	}

	const drops = Array.from({length: 108}, () => ({
		start: random() * 1.35, x: random() * 1.3 - 0.15,
		speed: 800 + random() * 120, size: 8 * (2.6 + random() * 1.4),
	}));
	function weather() {
		const {previous, sky, weatherTime} = state;
		if (!previous && !sky) return;
		const blend = smooth(0, 2.5, weatherTime);
		const mix = values => values[previous] * (1 - blend) + values[sky] * blend;
		const rgb = tint[previous].map((v, i) => round(255 * (v + (tint[sky][i] - v) * blend)));
		ctx.save();
		ctx.globalCompositeOperation = "multiply";
		ctx.fillStyle = 'rgb(' + rgb.join(',') + ')';
		ctx.fillRect(0, 0, canvas.width, canvas.height);
		ctx.globalCompositeOperation = "source-over";
		ctx.globalAlpha = mix(rain);
		if (ctx.globalAlpha > 0) {
			for (const drop of drops) {
				const fall = (rainTime + drop.start) % 1.35 * drop.speed * zoom;
				const size = drop.size * zoom;
				ctx.drawImage(streak, drop.x * canvas.width - 0.18 * fall, fall - 14 * zoom, size, size);
			}
		}
		ctx.restore();
	}

	function tick(now) {
		if (!status.isConnected || document.getElementById("status-notice").style.display === "block") return;
		const dt = last === undefined ? 0 : max(0, min((now - last) / 1000, 0.1));
		last = now;
		rainTime = (rainTime + dt) % 1.35;
		state.time = (state.time + dt) % 12;
		state.weatherTime += dt;
		if (state.weatherTime >= state.duration) {
			state.weatherTime -= state.duration;
			state.previous = state.sky;
			state.sky = (state.sky + 1 + Math.floor(random() * 3)) % 4;
			state.duration = duration();
		}
		ctx.save();
		ctx.translate(x, y);
		ctx.scale(zoom, zoom);
		ctx.drawImage(garden, 0, 0, 1571, 1001);
		farmer(state.time);
		bird((state.time + 1.9) % 12, 433, 6);
		bird((state.time + 1.2) % 12, 323, 4.6);
		ctx.restore();
		weather();
		frame = requestAnimationFrame(tick);
	}

	function finish() {
		clearTimeout(fallback);
		cancelAnimationFrame(frame);
		window.removeEventListener("resize", fit);
		delete window.tinyForestLoading;
		status.classList.add("revealed");
		setTimeout(() => status.remove(), 180);
	}

	// 원화 로드가 실패해도 기본 로더와 게임 시작은 그대로 동작한다.
	Promise.all(["garden.png", "bench_lap.png", "bench_head.png", "sparrow.png", "rain_streak.png"]
		.map(async name => {
			const image = new Image();
			image.src = name;
			await image.decode();
			return image;
		})).then(images => {
			if (!status.isConnected) return;
			[garden, lap, head, sparrow, streak] = images;
			fit();
			tick(performance.now());
			window.addEventListener("resize", fit);
			window.tinyForestLoading = {
				state,
				started() { fallback = setTimeout(finish, 5000); },
				finish,
			};
		}).catch(err => console.warn(err));
})();
