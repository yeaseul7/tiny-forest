extends "res://tests/test_mouse_placement.gd"

const Dialogue := preload("res://features/greeting/couple_dialogue.gd")
const Save := preload("res://game/game_save.gd")
var panel: Control
var speaker: Label
var speech: RichTextLabel

func run() -> void:
	root.size = Vector2i(704, 448)
	start_game()
	game.set_process(false)
	player.set_physics_process(false)
	game._save.path = OS.get_temp_dir().path_join("tiny-forest-couple-chat-%d.save" % OS.get_process_id())
	game._save_enabled = true
	panel = game.get_node("FirstGreeting/Dialogue")
	speaker = panel.get_node("Nameplate/Speaker")
	speech = panel.get_node("Speech")
	var home = game.grid.couple_home
	var room = game.get_node("HUD/CoupleRoom")
	var porch: Vector2 = home.foot + Vector2.DOWN * 14 * home.pixel
	var door: Vector2 = home.door_foot()
	player.position = home.foot + Vector2.DOWN * (game.grid.tile_size * 3)
	game._follow_player()
	click(farm.get_global_transform_with_canvas() * (home.foot + Vector2.UP * 20))
	key(KEY_SPACE)
	check(not panel.visible, "멀리서는 클릭과 Space로 말을 걸 수 없음")
	player.position = porch
	player.facing = Vector2i.UP
	game._follow_player()
	click(farm.get_global_transform_with_canvas() * (home.foot + Vector2(-9, -20) * home.pixel))
	check_line(Dialogue.Topic.INTRO, 0, "평상 첫 만남은 성호가 시작")
	check(player.interaction_blocked and not game.get_node("HUD").visible, "첫 만남 동안 필드 조작 잠금")
	check(not game._couple_dialogue.met, "첫 만남을 끝까지 듣기 전에는 완료로 기록하지 않음")
	key(KEY_SPACE)
	check_line(Dialogue.Topic.INTRO, 1, "Space로 넘기면 은주가 인사")
	var close_button: Button = panel.get_node("Next")
	check(close_button.text == tr("닫기"), "마지막 줄에는 닫기 버튼 표시")
	await process_frame
	var button_center := close_button.get_global_rect().get_center()
	hover(button_center)
	for pressed in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = button_center
		mouse.global_position = button_center
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = pressed
		root.push_input(mouse, true)
	await process_frame
	check(not panel.visible and not player.interaction_blocked, "닫기 버튼을 누르면 평상 앞 조작 복귀")
	check(Save.new().read(game._save.path).get("couple_met") == true, "첫 만남 완료를 디스크에 기록")
	player.get_node("Tilling").clear_mouse_target()
	key(KEY_SPACE)
	check_line(Dialogue.Topic.TEA, 0, "재방문 Space는 은주의 평상 이야기")
	key(KEY_SPACE)
	check_line(Dialogue.Topic.TEA, 1, "평상 이야기에서 성호가 답함")
	game._process(900.0)
	check(home.sheltered and not home.indoors and home.facing == &"seated", "비가 와도 진행 중인 대화가 끝날 때까지 평상에 머묾")
	key(KEY_SPACE)
	player.position = door + Vector2.DOWN * 27.0
	player.facing = Vector2i.UP
	game._follow_player()
	game._process(4.0)
	check(home.indoors and room.host.visible, "대화를 마치면 비를 피해 창가로 이동")
	player.get_node("Tilling").clear_mouse_target()
	key(KEY_SPACE)
	var iris = game.get_node("HouseEntry")
	check(iris.mask.visible, "비 오는 날 현관 Space로 입장")
	if iris.mask.visible:
		await iris.finished
		check(room.guest.position == room.entry_position and not room.get_node("TalkHint").is_visible_in_tree(), "현관에서 시작하면 창가가 아직 대화 범위 밖")
		walk(room, &"move_up", 46)
		check(room.get_node("TalkHint").is_visible_in_tree(), "창가 가까이에서 대화 안내")
		var target: Vector2 = room.couple.get_global_transform_with_canvas() * Vector2(0, -16)
		click(target)
		check_line(Dialogue.Topic.RAIN, 0, "창가 클릭으로 은주의 비 이야기")
		check(not room.is_physics_processing() and not room.couple.is_playing(), "실내 대화 중 걷기와 찻잔 동작을 멈춤")
		key(KEY_SPACE)
		check_line(Dialogue.Topic.RAIN, 1, "성호가 이어서 대화")
		key(KEY_SPACE)
		check(not panel.visible and room.visible and room.is_physics_processing(), "대화 닫으면 같은 방에서 이동 가능")
		key(KEY_SPACE)
		check_line(Dialogue.Topic.WINDOW, 0, "창가 재방문은 다른 이야기")
		for locale in ["en", "zh_CN", "ja", "ko"]:
			TranslationServer.set_locale(locale)
			await process_frame
			check_line(Dialogue.Topic.WINDOW, 0, locale + " 화자 이름과 본문")
			check(speech.get_content_height() <= speech.size.y, locale + " 본문 높이가 대화창에 맞음")
		key(KEY_SPACE)
		key(KEY_SPACE)
		walk(room, &"move_down", 62)
		check(room.doorway.has_point(room.guest.position), "대화 후 창가에서 현관까지 걸어 돌아옴")
		key(KEY_SPACE)
		if iris.mask.visible:
			await iris.finished
		check(not room.visible and not player.interaction_blocked, "대화 후 현관을 통해 퇴장")

	var save_path: String = game._save.path
	game._save_enabled = false
	game.queue_free()
	await process_frame
	var resumed = preload("res://game/main.tscn").instantiate()
	resumed.save_path = save_path
	resumed.legacy_calendar_path = save_path + ".legacy"
	change_scene_to_node(resumed)
	await scene_changed
	check(resumed._couple_dialogue.met, "농장을 다시 열어도 첫 만남을 반복하지 않음")
	resumed.set_process(false)
	var village_grid = resumed.grid
	var village_home = village_grid.couple_home
	var village_player = resumed.get_node("Farm/Player")
	village_home.set_weather(false)
	village_home.advance(6.0, Vector2.INF)
	village_home.advance(30.0, Vector2.INF, village_grid, true)
	village_player.position = village_grid.cell_center(village_grid.village_bench_cell + Vector2i.DOWN)
	village_player.facing = Vector2i.UP
	village_player.get_node("Tilling").clear_mouse_target()
	resumed.get_node("Farm/FarmView").show_couple()
	check(village_player.placement.can_talk_to_couple() and not village_player.can_sit_on_bench(), "부부가 앉은 광장 벤치에서는 대화가 우선")
	key(KEY_SPACE)
	check(resumed.get_node("FirstGreeting/Dialogue").visible, "광장 벤치 근처에서 Space로 부부와 대화")
	resumed._save_enabled = false
	unload_current_scene()
	await process_frame
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(save_path + suffix):
			DirAccess.remove_absolute(save_path + suffix)
	print("부부 대화 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func walk(room: Node, action: StringName, frames: int) -> void:
	Input.action_press(action)
	for _frame in frames:
		room._physics_process(1.0 / 60.0)
	Input.action_release(action)

func check_line(topic: int, index: int, detail: String) -> void:
	var story: Array = Dialogue.STORIES[topic]
	var first: String = story[0]
	var other := Dialogue.EUNJU if first == Dialogue.SEONGHO else Dialogue.SEONGHO
	check(panel.visible and speaker.text == tr(first if index % 2 == 0 else other) and speech.get_parsed_text() == tr(story[1][index]), detail)
	var portrait: TextureRect = panel.get_node("Portrait")
	check(portrait.texture.resource_path == "res://assets/portraits/farm_couple.png", detail + " · 부부 초상화 유지")
	check(portrait.get_global_rect().end.x <= speech.get_global_rect().position.x, detail + " · 초상화와 본문 분리")
