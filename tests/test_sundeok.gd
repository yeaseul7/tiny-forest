extends "res://tests/test_first_greeting.gd"

func run() -> void:
	root.size = Vector2i(704,448)
	path = OS.get_temp_dir().path_join("sundeok-%d.save" % OS.get_process_id())
	var game = await open_farm()
	game.set_process(false)
	var grandma = game.get_node("Farm/Sundeok")
	var intro = game.get_node("FirstGreeting")
	var hall = game.grid.village_hall
	var platform: Vector2 = hall.door + (hall.FEET[&"platform"] + Vector2.DOWN * 6) * game.grid.tile_size / 32.0
	check(grandma.position == platform and grandma.animation == &"greens" and grandma.get_node("Shoes").visible, "새 게임 첫 장면부터 평상에서 나물 손질")
	var seated_offset: Vector2 = grandma.offset
	check(is_equal_approx((-seated_offset.y - 32) * grandma.scale.y, 18.0 * game.grid.tile_size / 32.0), "확대 후에도 돗자리 아래쪽을 평상에 고정")
	var first_frame: int = grandma.frame
	game._process(0.7)
	check(grandma.frame != first_frame and grandma.offset == seated_offset, "이장님이 다가오는 동안 앉은 자세로 손만 움직임")
	await shot(game, "opening")
	game._process(grandma.SEATED_SECONDS)
	check(grandma.position == platform and grandma.activity == grandma.Activity.GREENS, "첫인사가 길어져도 평상에서 대기")
	Fixture.finish_first_greeting(game)
	game._process(grandma.SEATED_SECONDS)
	var player = game.get_node("Farm/Player")
	player.position = grandma.position + Vector2(-32, 11)
	game._follow_player()
	check(grandma.visible and game.grid.village_hall.yard.has_point(grandma.position), "회관 마당 배치")
	check(grandma.animation == &"front" and grandma.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "정면 대기와 최근접 필터")
	var front: Texture2D = grandma.sprite_frames.get_frame_texture(&"front", 0)
	check(front.get_size() == Vector2(38, 72) and front.get_image().get_used_rect() == Rect2i(0, 0, 38, 72), "순덕 정면은 승인 원화 비율로 좌우 여백 없이 정렬")
	check(game.get_node("HUD/GrandmotherRoom/Layout/Actors/Host").offset == Vector2(-front.get_width() * 0.5, -front.get_height()), "실내에서도 정면 발 중심 유지")
	check(is_equal_approx(grandma.scale.y * 72, 43.2 * game.grid.tile_size / 32.0), "필드에서 순덕 할머니의 키는 주인공보다 약간 작다")
	check(player.residents.blocking_feet(player).has(grandma.position), "주민 충돌 등록")
	game._process(0.0)
	await shot(game,"front")
	for locale in ["ko", "ja", "en", "zh_CN"]:
		TranslationServer.set_locale(locale)
		preload("res://features/ui/locale_fonts.gd").apply(locale)
		intro.ui_scale = 1.25 if locale == "ja" else 1.0
		if locale != "ko": root.size = Vector2i(576,384)
		for i in 3: await process_frame
		game._update_resident_ambient(2.6)
		var ambient = game.get_node("HUD/ResidentAmbient")
		check(ambient.visible and ambient.get_node("Line").text in grandma.YARD_LINES, "회관 말풍선 " + locale)
		await shot(game, "yard-" + locale)
		if locale == "ja":
			game._follow_player()
			game.get_node("Farm/Camera2D").force_update_scroll()
			click(grandma.get_global_transform_with_canvas() * Vector2(0, -32))
		else:
			key(KEY_SPACE)
		check(intro.visible and player.interaction_blocked, "대화 시작 " + locale)
		check(grandma.animation == &"side" and grandma.flip_h, "왼쪽 주인공 바라보기")
		check(intro.get_node("Dialogue/Nameplate/Speaker").text == tr(grandma.SPEAKER), "이름 번역 " + locale)
		var speaker: Label = intro.get_node("Dialogue/Nameplate/Speaker")
		check(speaker.get_minimum_size().x <= speaker.get_parent().size.x - 8, "명패 너비 " + locale)
		for i in 2:
			var speech = intro.get_node("Dialogue/Speech")
			var face := intro.get_node("Dialogue/Portrait").texture as AtlasTexture
			var frame := 1 if i == 0 else 3
			check(face != null and face.atlas == grandma.PORTRAIT and face.region == Rect2(440 * frame, 0, 440, 440), "반가움에서 회상으로 전환 " + locale)
			await shot(game,locale+str(i))
			check(speech.get_parsed_text() == tr(grandma.LINES[i]), "인사 문구 " + locale)
			check(speech.get_content_height() <= speech.size.y, "대사 높이 " + locale)
			if i == 0: key(KEY_SPACE)
			else: click(intro.get_node("%Next").get_global_rect().get_center())
		check(not intro.visible and not player.interaction_blocked and game.get_node("HUD").visible, "대화 종료 " + locale)
		check(grandma.animation == &"front" and not grandma.flip_h, "정면 복귀")
	TranslationServer.set_locale("ko")
	preload("res://features/ui/locale_fonts.gd").apply("ko")
	root.size = Vector2i(704,448)
	player.position = hall.door + Vector2(4, 72)
	var bubble = game.get_node("HUD/ResidentAmbient")
	var line: Label = bubble.get_node("Line")
	game._clear_resident_ambient()
	game._update_resident_ambient(2.4)
	check(not bubble.visible, "잠시 지나칠 때는 말풍선 숨김")
	game._clear_resident_ambient()
	var farthest := 0.0
	var poses := {}
	var stayed := true
	var slow := true
	var left := false
	var right := false
	for i in 350:
		var last: Vector2 = grandma.position
		game._process(0.1)
		farthest = maxf(farthest, grandma.position.distance_to(platform))
		if grandma.animation == &"walk":
			poses[grandma.frame] = true
			left = left or grandma.flip_h
			right = right or not grandma.flip_h
		if i == 42:
			check(bubble.visible and line.text in grandma.YARD_LINES and not player.interaction_blocked, "산책 중 마을 이야기")
			await shot(game, "walking")
			var first: String = line.text
			game._update_resident_ambient(6.0)
			check(not bubble.visible, "말풍선이 저절로 닫힘")
			game._update_resident_ambient(14.0)
			check(bubble.visible and line.text != first and line.text in grandma.YARD_LINES, "산책 대사 연속 중복 방지")
		stayed = stayed and hall.yard.has_point(grandma.position)
		slow = slow and last.distance_to(grandma.position) <= 1.31
		if grandma.activity == grandma.Activity.GREENS: break
	check(left and right and poses.size() == 4, "양방향 천천히 네 박자 걷기")
	check(stayed and slow, "회관 마당 안에서 일정한 보폭 유지")
	check(grandma.activity == grandma.Activity.GREENS and grandma.get_node("Shoes").visible, "평상 도착 및 고무신")
	check(farthest > 30 and grandma.position == platform, "산책 후 처음 앉았던 평상까지 직접 이동")
	player.position = grandma.position + Vector2(-34, 11)
	check(not bubble.visible, "평상에 앉으면 산책 대사 정리")
	var seat: Vector2 = grandma.position
	for i in 3:
		grandma.advance(0.45 if i == 0 else 0.62)
		check(grandma.frame == i and grandma.position == seat, "제자리에서 나물 손질 %d" % i)
		await shot(game, "greens%d" % i)
	game._update_resident_ambient(2.6)
	check(bubble.visible and line.text in grandma.GREENS_LINES and not player.interaction_blocked, "평상에서는 나물 이야기")
	await shot(game, "greens-bubble")
	check(bubble.position.y + bubble.size.y <= grandma.get_node("SpeechAnchor").get_global_transform_with_canvas().origin.y, "나물 손질 중 얼굴 위에 표시")
	var first_greens: String = line.text
	key(KEY_SPACE)
	check(not bubble.visible, "직접 대화 시 즉시 말풍선 숨김")
	check(intro.visible and grandma.animation == &"greens" and grandma.frame == 1, "앉은 채로 대화")
	await shot(game, "seated-talk")
	grandma.advance(30.0)
	check(grandma.frame == 1 and grandma.position == seat, "대화 중 손질 중지")
	key(KEY_SPACE)
	key(KEY_SPACE)
	check(grandma.frame == 2 and not intro.visible, "대화 종료 후 손질 재개")
	game._update_resident_ambient(2.6)
	check(bubble.visible and line.text in grandma.GREENS_LINES and line.text != first_greens, "대화 후 나물 이야기 연속 중복 방지")
	for i in 240: grandma.advance(0.1)
	game._update_resident_ambient(0.1)
	check(not bubble.visible, "산책을 다시 시작하면 나물 이야기 정리")
	check(grandma.animation == &"walk" and not grandma.get_node("Shoes").visible, "고무신을 신고 산책 재개")
	player.position = grandma.position + Vector2.LEFT * 20
	var crossed := false
	for i in 50:
		grandma.advance(0.1)
		crossed = crossed or game.grid.overlaps_actor(grandma.position, PackedVector2Array([player.position]))
	check(not crossed and grandma.position.x > player.position.x, "길을 막은 농부와 겹치지 않음")
	player.position = grandma.position + Vector2.DOWN * game.grid.tile_size * 3
	check(not player.placement.can_talk_to_sundeok(), "먼 곳에서 대화 차단")
	game._update_resident_ambient(2.6)
	check(bubble.visible and line.text in grandma.YARD_LINES, "산책 대사 재개")
	player.position = grandma.position + Vector2.LEFT * game.grid.tile_size * 4
	game._update_resident_ambient(0.1)
	check(not bubble.visible, "마당에서 멀어지면 말풍선 숨김")
	check(game._save_game(), "회관 방문 후 저장")
	game = await open_farm()
	check(game.get_node("Farm/Sundeok").visible and game.grid.village_hall.yard.has_point(game.get_node("Farm/Sundeok").position), "저장 복원 후 회관 배치")
	check(game.get_node("Farm/Sundeok").animation == &"greens", "맑은 날 재접속 시 평상에서 나물 손질")
	unload_current_scene()
	for frame in 3: await process_frame
	for suffix in ["", ".bak", ".tmp"]: DirAccess.remove_absolute(path + suffix)
	print("순덕 할머니 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func shot(game: Node, tag: String) -> void:
	if not "--capture" in OS.get_cmdline_user_args(): return
	for frame in 5: await process_frame
	game._follow_player()
	game.get_node("Farm/Camera2D").force_update_scroll()
	RenderingServer.force_draw(false)
	var im := root.get_texture().get_image()
	im.save_png("res://.godot/sundeok-" + tag + ".png")
