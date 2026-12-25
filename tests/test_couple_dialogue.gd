extends "res://tests/test_mouse_placement.gd"

const Dialogue := preload("res://features/greeting/couple_dialogue.gd")
const Fixture := preload("res://tests/work_fixture.gd")
const Save := preload("res://game/game_save.gd")
var panel: Control
var speaker: Label
var speech: RichTextLabel

func run() -> void:
	check_affinity()
	check_installation_gifts()
	check_waiting_stories()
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
	stand(game.grid.bed_rect.position + Vector2i.LEFT * 2)
	game.calendar.played_seconds = home.OUTING_START - 1.0
	game._process(2.0)
	check(home.facing == &"seated" and home.foot == home.origin + home.SEAT * home.pixel, "첫날 산책 시작 시각을 지나도 집 앞 평상에 머무름")
	var minute: float = game.calendar.HOUR_SECONDS / 60.0
	game.calendar.played_seconds = game.calendar.DINNER_INVITATION_START - minute
	game._process(0.0)
	check(not game._dinner_due() and home.foot == porch - Vector2.DOWN * 14 * home.pixel and not panel.visible, "14:59에는 평상에서 대기")
	game._process(minute)
	check(game.calendar.hour == 15.0 and game._dinner_due() and home.visit_progress() == 0.0, "15시부터 초대 방문 가능")
	game._process(20.0)
	check(home.visit_progress() == 0.0 and not panel.visible, "15시를 지나도 이동이나 작업 없이 초대 방문을 시작하지 않음")
	Fixture.finish_walk(game)
	game._process(3.0)
	check(is_equal_approx(home.visit_progress(), 3.0) and not player.interaction_blocked, "첫날 15시부터 부부가 걸어오고 필드 조작은 유지")
	game._process(20.0)
	check(home.at_farm_gate() and not home.at_village_bench() and not panel.visible, "멀리 있는 플레이어를 농장 입구에서 기다림")
	stand(game.grid.boundary.gate_cell() + Vector2i.LEFT)
	game._process(0.1)
	check(not panel.visible, "활동이 끊기면 입구에서 기다리는 부부도 대화를 열지 않음")
	var idle_foot: Vector2 = player.position
	Input.action_press("move_left")
	player._physics_process(0.06)
	game._process(0.06)
	Input.action_release("move_left")
	check(player.position != idle_foot and not panel.visible, "실제 이동 입력을 받되 걷는 동안 대화 보류")
	player._physics_process(0.01)
	var before_meal := player.position
	player.greeting_open = true
	game._process(0.1)
	check(not panel.visible, "다른 대화를 방해하지 않음")
	player.finish_dialogue()
	game._process(0.1)
	var couple = game.get_node("Farm/FarmView/FarmCouple")
	check(couple.animation == &"left" and couple.frame == 1 and not couple.is_playing(), "입구에서 주인공 쪽을 보고 발을 모음")
	if OS.get_cmdline_user_args().size() > 0:
		game._follow_player()
		await capture("intro")
	var close_button: Button = panel.get_node("Next")
	var speakers := [Dialogue.EUNJU, Dialogue.SEONGHO, Dialogue.EUNJU, Dialogue.SEONGHO, Dialogue.EUNJU]
	for index in speakers.size():
		if index > 0:
			key(KEY_SPACE)
		var expression := Dialogue.PLAYFUL_PORTRAIT if index == 4 else null
		check_story(Dialogue.STORIES[Dialogue.Topic.INTRO], index, "첫 만남 · %d번째 대사" % (index + 1), expression)
		if index == 1 and not OS.get_cmdline_user_args().is_empty():
			await capture("seongho")
		check(speaker.text == tr(speakers[index]), "첫 만남의 화자 · " + speakers[index])
		check(player.interaction_blocked and not game.get_node("HUD").visible, "첫 만남 동안 필드 조작 잠금")
		check(not game._couple_dialogue.met, "마지막 인사를 닫기 전에는 첫 만남 완료를 기록하지 않음")
		if index < speakers.size() - 1:
			check(close_button.visible and close_button.text == tr("다음"), "초대 전에는 다음으로 대사 진행")
		await process_frame
		check(speech.get_content_height() <= speech.size.y, "첫 만남 본문이 대화창에 맞음")
	var accept: Button = panel.get_node("%JoinDinner")
	var decline: Button = panel.get_node("%RestAlone")
	check(not close_button.visible and accept.has_focus() and decline.is_visible_in_tree() and panel.get_node("%HesitateDinner").is_visible_in_tree(), "마지막 대사에서 세 답변만 표시")
	click(Vector2(20, 20))
	check(not game.affinity.answered("couple_dinner") and not game._couple_dialogue.met, "빈 곳 클릭으로 초대를 넘기지 않음")
	click(accept.get_global_rect().get_center())
	check_story([Dialogue.EUNJU, Dialogue.DINNER_REPLIES.accept], 0, "흔쾌히 수락하면 은주가 다음 식사도 제안함", Dialogue.HAPPY_PORTRAIT)
	check(not accept.is_visible_in_tree() and not decline.is_visible_in_tree() and close_button.text == tr("다음"), "답변 후 선택지 숨김")
	check(game.affinity.score("eunju") == 2 and game.affinity.score("seongho") == 2, "식사 초대 수락으로 은주 +2, 성호 +2")
	check(game.get_node("AffinityFeedback").get_child_count() == 2, "수락하면 부부 모두 호감 표시")
	var pending := Save.new().read(game._save.path)
	check(pending.get("affinity", {}).get("answers", {}).get("couple_dinner") == "accept" and not pending.get("couple_met", false), "수락은 즉시 저장하고 대화 완료는 보류")
	key(KEY_SPACE)
	check_story([Dialogue.EUNJU, Dialogue.DINNER_REPLIES.accept], 1, "성호가 식사 준비 이야기를 이어감", Dialogue.HAPPY_PORTRAIT)
	check(close_button.visible and close_button.text == tr("다음"), "성호의 답변 뒤에 은주의 인사로 이어짐")
	await create_timer(0.9).timeout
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
	await check_meal(before_meal, false)
	game._process(5.0)
	check(home.facing == &"seated" and not home.at_farm_gate(), "식사 후 두 사람은 집에 복귀")
	player.position = porch
	player.facing = Vector2i.UP
	game._follow_player()
	check(Save.new().read(game._save.path).get("couple_met") == true, "첫 만남 완료를 디스크에 기록")
	var bubble: Control = game.get_node("HUD/CoupleAmbient")
	var ambient_label: Label = bubble.get_node("Line")
	game._update_couple_ambient(6.1)
	await process_frame
	check(bubble.visible and ambient_label.text == game.life.Lines["pair.2"], "평상 근처에서 은주의 혼잣말 말풍선을 표시")
	check(bubble.size.y < 80.0 and bubble.size.y >= ambient_label.get_line_height(), "말풍선의 높이가 글줄 수에 맞는다")
	var feet: PackedVector2Array = home.resident_feet()
	check_bubble_anchor(bubble, (farm.get_global_transform_with_canvas() * feet[1]).x, "은주")
	if not OS.get_cmdline_user_args().is_empty():
		await capture("평상")
	var eunju_x := bubble.position.x
	game._update_couple_ambient(5.1)
	check(bubble.visible and bubble.position.x < eunju_x and ambient_label.text == game.life.Lines["pair.2b"], "다음 말풍선은 왼쪽 성호 머리 위로 이동")
	check_bubble_anchor(bubble, (farm.get_global_transform_with_canvas() * feet[0]).x, "성호")
	if not OS.get_cmdline_user_args().is_empty():
		await capture("평상_성호")
	player.get_node("Tilling").clear_mouse_target()
	key(KEY_SPACE)
	check(not panel.has_node("GardenReplies") and not game.affinity.answered("couple_garden"), "첫 재방문은 평상 인사로 이어짐")
	check(game.affinity.score("seongho") == 3 and game.affinity.score("eunju") == 2, "첫 평소 인사는 화자인 성호만 +1")
	check_story(Dialogue.OUTDOOR_GREETING[0], 0, "재방문 Space에서 성호가 플레이어에게 말을 건다")
	check(not bubble.visible, "말을 걸면 머리 위 말풍선을 즉시 숨긴다")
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
		await finish_transition(iris)
		check(room.guest.position == room.entry_position and not room.get_node("TalkHint").is_visible_in_tree(), "현관에서 시작하면 창가가 아직 대화 범위 밖")
		walk(room, &"move_up", 46)
		check(room.get_node("TalkHint").is_visible_in_tree(), "창가 가까이에서 대화 안내")
		game._update_couple_ambient(0.0)
		game._update_couple_ambient(6.1)
		check(bubble.visible and ambient_label.text == Dialogue.STORIES[Dialogue.Topic.RAIN][1][0], "실내 창가에서도 두 사람의 이야기를 말풍선으로 표시")
		check_bubble_anchor(bubble, (room.couple.get_global_transform_with_canvas() * Vector2(12, -42)).x, "창가 은주")
		if not OS.get_cmdline_user_args().is_empty():
			await capture("창가")
		var target: Vector2 = room.couple.get_global_transform_with_canvas() * Vector2(0, -16)
		click(target)
		check_story(Dialogue.INDOOR_GREETING[1], 0, "창가 클릭으로 성호가 손님에게 이야기한다")
		check(not room.is_physics_processing() and not room.couple.is_playing(), "실내 대화 중 걷기와 찻잔 동작을 멈춤")
		key(KEY_SPACE)
		check(not panel.visible and room.visible and room.is_physics_processing(), "대화 닫으면 같은 방에서 이동 가능")
		key(KEY_SPACE)
		check_story(Dialogue.INDOOR_GREETING[0], 0, "창가 재방문은 은주가 손님에게 이야기한다")
		for locale in ["en", "zh_CN", "ja", "ko"]:
			TranslationServer.set_locale(locale)
			await process_frame
			check_story(Dialogue.INDOOR_GREETING[0], 0, locale + " 화자 이름과 본문")
			check(speech.get_content_height() <= speech.size.y, locale + " 본문 높이가 대화창에 맞음")
		key(KEY_SPACE)
		walk(room, &"move_down", 62)
		check(room.doorway.has_point(room.guest.position), "대화 후 창가에서 현관까지 걸어 돌아옴")
		key(KEY_SPACE)
		if iris.mask.visible:
			await finish_transition(iris)
		check(not room.visible and not player.interaction_blocked, "대화 후 현관을 통해 퇴장")

	var save_path: String = game._save.path
	var daily_scores: Dictionary = game.affinity.snapshot()
	check(game.affinity.score("eunju") == 3 and game.affinity.score("seongho") == 2 + game.affinity.days("seongho", "talk"), "창가에서 두 사람의 인사와 번역 전환을 구분")
	game._save_enabled = false
	game.queue_free()
	await process_frame
	var resumed = preload("res://game/main.tscn").instantiate()
	resumed.save_path = save_path
	resumed.legacy_calendar_path = save_path + ".legacy"
	change_scene_to_node(resumed)
	await scene_changed
	check(resumed._couple_dialogue.met, "농장을 다시 열어도 첫 만남을 반복하지 않음")
	check(resumed.affinity.snapshot() == daily_scores and not resumed.affinity.answered("couple_garden") and resumed.affinity.answer_for("couple_dinner") == "accept", "재접속 뒤 부부 호감도와 선택 기록 복원")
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
	await check_hesitant()
	await check_dinner_decline(save_path)
	await check_saved_gift(save_path)
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(save_path + suffix):
			DirAccess.remove_absolute(save_path + suffix)
	print("부부 대화 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func finish_transition(iris: Node) -> void:
	await iris.finished
	# 전환 직후 다음 입력이나 씬 해제가 이어져도 직전 문소리가 남지 않게 한다.
	var door: AudioStreamPlayer = iris.get_node("DoorSound")
	while door.playing:
		await process_frame

func check_meal(before_meal: Vector2, bring_chest: bool) -> void:
	var room = game.get_node("HUD/CoupleRoom")
	var iris = game.get_node("HouseEntry")
	var bag = game.get_node("HUD/Inventory")
	var home = game.grid.couple_home
	var inv = game.inventory
	check(speech.get_parsed_text() == tr(Dialogue.SEE_YOU), "초대 후 편하게 오라는 은주의 인사")
	check(panel.get_node("Portrait").texture == Dialogue.HAPPY_PORTRAIT, "두 수락 답변 모두 기쁜 표정으로 초대 인사 마무리")
	if not OS.get_cmdline_user_args().is_empty():
		await capture("couple")
	var profile: Texture2D = game.get_node("HUD/Stamina/%Face").texture
	key(KEY_SPACE)
	var thought := panel.get_node("Portrait").texture as AtlasTexture
	check(thought != null and thought.atlas == preload("res://assets/portraits/farmer_thought.png") and thought.region == Rect2(440 * 3, 0, 440, 440), "속마음 전용 생각 표정 표시")
	check(game.get_node("HUD/Stamina/%Face").texture == profile, "기력 프로필은 그대로 유지")
	check(speech.get_parsed_text() == tr(Dialogue.THOUGHT), "선물을 준비할지 고민하는 독백")
	await process_frame
	check(panel.get_node("%ThankHosts").has_focus() and panel.get_node("%PickGift").visible and not panel.get_node("Next").visible, "속마음 선택 두 개")
	check(speech.get_content_height() <= speech.size.y, "속마음 본문이 선택지 위에 들어감")
	if OS.get_cmdline_user_args().size() > 0:
		game._follow_player()
		await capture("thought")
	if bring_chest:
		var hover := InputEventMouseMotion.new()
		hover.position = panel.get_node("%ThankHosts").get_global_rect().get_center()
		root.push_input(hover, true)
		check(panel.get_node("Portrait").texture.region.position.x == 0, "선물을 챙기는 선택지에 마우스를 올리면 기대 표정")
		click(panel.get_node("%ThankHosts").get_global_rect().get_center())
	else:
		key(KEY_DOWN)
		check(panel.get_node("Portrait").texture.region.position.x == 440 * 2, "빈손으로 가는 선택지에 키보드로 이동하면 호기심 표정")
		key(KEY_ENTER)
	for request in game.request_panels:
		check(request.get_node("Content/Dinner").visible == bring_chest, "선물 준비를 선택한 경우만 의뢰에 표시")
	check(not panel.visible and not player.interaction_blocked and player.position == before_meal and not iris.mask.visible, "수락 후 방문 전 자유 플레이")
	check(home.expecting_guest and not game._dinner_in_progress, "부부의 집에 가기 전까지 식사는 시작하지 않음")
	check(game._visit_gap_remaining == 30.0, "부부 초대 종료 시 주민 방문 간격 시작")
	check(not game.grid.forage.values().has(inv.catalog.wildflower), "초대 수락으로 별도 야생화가 생기지 않음")
	if game._save_enabled:
		var saved := Save.new().read(game._save.path)
		check(saved.get("dinner_gift_planned", false) == bring_chest, "선물 의뢰 선택 저장")
		check(saved.get("dinner_pending") == true and saved.get("visit_gap_remaining") == 30.0, "식사 약속과 방문 간격 저장")
	if bring_chest:
		inv.add_item("wooden_chest", 2)
	stand(game.grid.bed_rect.position)
	game._process(21.0)
	game._process(5.0)
	check(home.indoors and not panel.visible, "부부가 집에 돌아가 기다림")
	player.position = home.door_foot() + Vector2.DOWN * 27
	player.facing = Vector2i.UP
	player.get_node("Tilling").clear_mouse_target()
	game._follow_player()
	var doorstep := player.position
	player.stamina.restore(45)
	if not bring_chest:
		game.calendar.played_seconds = game.calendar.EVENING_START - game.calendar.HOUR_SECONDS / 60.0
		key(KEY_SPACE)
		if iris.mask.visible:
			await finish_transition(iris)
		check(room.visible and not room.dining and room.is_physics_processing(), "17:59에 들어가도 식사 없이 집을 둘러봄")
		walk(room, &"move_up", 46)
		key(KEY_SPACE)
		check(speech.get_parsed_text() == tr(Dialogue.PREPARING_DINNER) and not room.dining, "실내에서 말을 걸면 저녁 시간 안내")
		key(KEY_SPACE)
		check(home.expecting_guest and not game.affinity.answered("couple_gift") and player.stamina.current == 45, "일찍 방문해도 약속 유지, 선물과 보상 보류")
		game._process(game.calendar.HOUR_SECONDS / 60.0)
		check(game.calendar.hour == 18.0 and not room.dining, "18시가 되어도 강제로 식사하지 않음")
	key(KEY_SPACE)
	check(iris.get_node("DoorSound").playing == bring_chest, "식사 시작 시 현관을 통과할 때만 문소리 재생")
	check(iris.mask.visible, "저녁에 현관 입장 또는 실내 대화로 식사에 참석")
	if not iris.mask.visible:
		return
	await finish_transition(iris)
	check(room.dining and room.is_visible_in_tree() and room.host.visible and not room.is_physics_processing(), "식탁에서 세 사람이 식사하며 이동 잠금")
	await process_frame
	check(panel.get_node("%ThankHosts").has_focus() and panel.get_node("%PickGift").is_visible_in_tree(), "감사 인사가 기본 선택")
	key(KEY_DOWN)
	key(KEY_ENTER)
	await process_frame
	check(bag.choosing_gift() and bag.panel.is_visible_in_tree(), "선물 고르기는 실제 가방을 열어 줌")
	key(KEY_ESCAPE)
	check(not bag.visible and panel.visible and not game.affinity.answered("couple_gift"), "가방을 닫으면 전달 없이 인사로 복귀")
	if bring_chest:
		await process_frame
		click(panel.get_node("%PickGift").get_global_rect().get_center())
		await process_frame
		check(bag._detail_id() == "wooden_chest" and inv.quantity("wooden_chest") == 2, "선물 선택 단계에서는 나무 상자 수량 유지")
		click(bag.get_node("%Assign").get_global_rect().get_center())
		check(inv.quantity("wooden_chest") == 1 and game.affinity.score("eunju") == 2 and game.affinity.score("seongho") == 2, "나무 상자 한 개 전달로 두 사람 각각 +2")
	else:
		key(KEY_ENTER)
		check(game.affinity.score("eunju") == 2 and game.affinity.score("seongho") == 2, "빈손으로 방문해도 두 사람의 호감도 유지")
	check(not game.active_request.get_node("Content/Dinner").visible, "선물 결정 후 의뢰 정리")
	check(not room.get_node("Layout/TableVase").visible, "새 식사에서는 기존 꽃병 없음")
	var answer := "installation" if bring_chest else "none"
	for i in Dialogue.GIFT_REPLIES[answer].size():
		check_story([Dialogue.EUNJU, Dialogue.GIFT_REPLIES[answer]], i, "선물에 맞는 인사")
		var face := panel.get_node("Portrait").texture as AtlasTexture
		var mood: int = Dialogue.EunjuMood.WELCOME
		if bring_chest:
			mood = Dialogue.EunjuMood.HAPPY if i == 0 else Dialogue.SeonghoMood.HAPPY
		check(face != null and face.region.position.x == face.region.size.x * mood, "상자를 받으면 둘 다 기뻐하고 빈손이면 반갑게 맞이함")
		key(KEY_SPACE)
	check_story([Dialogue.EUNJU, Dialogue.DINNER], 0, "은주가 쪽파전을 권함")
	key(KEY_SPACE)
	check_story([Dialogue.EUNJU, Dialogue.DINNER], 1, "성호가 한 장 더 부치자고 제안")
	key(KEY_SPACE)
	check(speech.get_parsed_text() == tr(Dialogue.PACK_LUNCH) and inv.quantity("lunchbox") == 0, "은주가 도시락을 준비함")
	key(KEY_SPACE)
	check(speech.get_parsed_text() == tr(Dialogue.TAKE_HOME) and inv.quantity("lunchbox") == 1 and player.stamina.current == 65, "성호의 인사와 함께 도시락 1개, 식사 체력 회복")
	game._give_lunch()
	check(inv.quantity("lunchbox") == 1 and player.stamina.current == 65, "식사와 답례 중복 방지")
	key(KEY_SPACE)
	if iris.mask.visible:
		await finish_transition(iris)
	check(not room.visible and not panel.visible and not player.interaction_blocked and player.position == doorstep, "식사 후 현관 앞에서 조작 복귀")
	key(KEY_TAB)
	bag.choose(bag.bag_slots[inv.bag_index("lunchbox")])
	await process_frame
	click(bag.get_node("%ConvertItem").get_global_rect().get_center())
	check(player.stamina.current == 95 and inv.quantity("lunchbox") == 0, "가방에서 도시락 먹기로 1개 소비 및 체력 30 회복")
	key(KEY_ESCAPE)

func check_hesitant() -> void:
	start_game()
	game.set_process(false)
	player.set_physics_process(false)
	panel = game.get_node("FirstGreeting/Dialogue")
	speaker = panel.get_node("Nameplate/Speaker")
	speech = panel.get_node("Speech")
	game.calendar.played_seconds = game.calendar.EVENING_START
	stand(game.grid.boundary.gate_cell() + Vector2i.RIGHT)
	var before_meal := player.position
	Fixture.finish_walk(game)
	game._process(game.VISIT_ACTIVITY_SECONDS - 0.1)
	check(game.grid.couple_home.waiting_for_player and panel.visible, "플레이어가 도착 지점에 서 있어도 한 걸음 앞에서 초대 시작")
	for i in Dialogue.STORIES[Dialogue.Topic.INTRO][1].size() - 1:
		key(KEY_SPACE)
	await process_frame
	key(KEY_DOWN)
	check(panel.get_node("%HesitateDinner").has_focus(), "두 번째 답변에 포커스")
	key(KEY_ENTER)
	check(game.affinity.answer_for("couple_dinner") == "hesitant" and game.affinity.score("eunju") == 0 and game.affinity.score("seongho") == 0, "조심스럽게 수락하면 둘 다 중립")
	check(game.get_node("AffinityFeedback").get_child_count() == 0, "중립은 호감 효과 없음")
	for i in 2:
		var expression := Dialogue.PORTRAIT if i == 0 else null
		check_story([Dialogue.EUNJU, Dialogue.DINNER_REPLIES.hesitant], i, "조심스러운 수락에 부담을 덜어 주는 반응", expression)
		key(KEY_SPACE)
	await check_meal(before_meal, true)
	game._process(20.0)
	check(game._couple_dialogue.met and not panel.visible, "식사 후 초대은 반복하지 않음")
	game.queue_free()
	await process_frame

func check_dinner_decline(save_path: String) -> void:
	start_game()
	game.set_process(false)
	game._save.path = save_path
	game._save_enabled = true
	var home = game.grid.couple_home
	player.position = home.foot + Vector2.DOWN * 14 * home.pixel
	player.facing = Vector2i.UP
	player.get_node("Tilling").clear_mouse_target()
	key(KEY_SPACE)
	check(game.get_node("FirstGreeting/Dialogue").visible, "낮에 먼저 말을 걸 수 있음")
	key(KEY_SPACE)
	check(not game._couple_dialogue.met and not game.affinity.answered("couple_dinner"), "낮에 인사해도 식사 초대가 남음")
	stand(game.grid.boundary.gate_cell() + Vector2i.LEFT)
	game.calendar.played_seconds = game.calendar.EVENING_START
	Fixture.finish_walk(game)
	game._process(game.VISIT_ACTIVITY_SECONDS - 0.1)
	for i in Dialogue.STORIES[Dialogue.Topic.INTRO][1].size() - 1:
		key(KEY_SPACE)
	await process_frame
	key(KEY_DOWN)
	key(KEY_DOWN)
	check(game.get_node("FirstGreeting").get_node("%RestAlone").has_focus(), "방향키로 식사 초대 거절 선택")
	key(KEY_ENTER)
	check(game.affinity.answer_for("couple_dinner") == "decline" and game.affinity.score("eunju") == -1 and game.affinity.score("seongho") == -1, "초대 거절로 은주 -1, 성호 -1")
	check(game.get_node("AffinityFeedback").get_child_count() == 2, "거절하면 부부 모두 아쉬움 표시")
	check(game.get_node("FirstGreeting/Dialogue/Portrait").texture == Dialogue.DISAPPOINTED_PORTRAIT, "거절 직후 장난스러운 표정에서 아쉬운 표정으로 전환")
	game._save_enabled = false
	game.queue_free()
	await process_frame
	# 답변을 고른 직후 게임을 껐다 켜도 재선택이나 호감도 중복 반영 없이 반응을 들려준다.
	game = preload("res://game/main.tscn").instantiate()
	game.save_path = save_path
	game.legacy_calendar_path = save_path + ".legacy"
	change_scene_to_node(game)
	await scene_changed
	panel = game.get_node("FirstGreeting/Dialogue")
	speaker = panel.get_node("Nameplate/Speaker")
	speech = panel.get_node("Speech")
	game._process(0.1)
	check(game.grid.couple_home.at_farm_gate(), "이어하기에서 부부가 농장 입구에 있음")
	check_story([Dialogue.EUNJU, Dialogue.DINNER_REPLIES.decline], 0, "이어하기에서 은주의 아쉬운 반응을 표시", Dialogue.DISAPPOINTED_PORTRAIT)
	check(not panel.get_node("%DinnerReplies").visible and game.get_node("AffinityFeedback").get_child_count() == 0, "거절 뒤 재접속하면 초대와 호감도 효과 생략")
	key(KEY_SPACE)
	check_story([Dialogue.EUNJU, Dialogue.DINNER_REPLIES.decline], 1, "거절하면 성호가 쉬라며 배려함", Dialogue.DISAPPOINTED_PORTRAIT)
	key(KEY_SPACE)
	check(game._couple_dialogue.met and game.affinity.score("eunju") == -1, "거절 분기도 호감도 중복 없이 첫 만남 완료")
	check(game._visit_gap_remaining == 30.0, "초대 거절 후에도 30초 대기")
	check(not game.get_node("HouseEntry").mask.visible and not game.get_node("Farm/Player").interaction_blocked and not panel.visible, "거절 시 식사 없이 즉시 조작 복귀")
	game._process(20.0)
	check(game.grid.couple_home.facing == &"seated", "거절 후 부부가 평상으로 귀가")
	var greeting = game.get_node("FirstGreeting")
	greeting.met_at_tent = true
	game.inventory.progression.learn_recipe(greeting.visits.BLOCK)
	game.inventory.progression.record_action("split", "wood")
	game.get_node("Farm/Player").position = game.grid.cell_center(game.grid.cabin_lot.position + Vector2i(1, 3))
	game._process(9.0)
	check(not greeting.visits.active(), "부부 초대 종료 29초에는 모닥불 전수 보류")
	game._process(1.0)
	check(greeting.visits.active() and greeting.visits._lines == greeting.visits.FIRE_LINES, "부부 초대 종료 30초에 우디 방문 가능")
	game._save_enabled = false
	unload_current_scene()
	await process_frame

func check_saved_gift(save_path: String) -> void:
	start_game()
	game.set_process(false)
	player.set_physics_process(false)
	game._save.path = save_path
	game._save_enabled = true
	var inv = game.inventory
	var dialogue = game._couple_dialogue
	inv.money = 5
	check(inv.purchase("snack") and inv.money == 0, "첫날 음식 탭의 간식은 5원에 구매 가능")
	check(not inv.eat("snack", player.stamina) and inv.quantity("snack") == 1, "체력이 가득 차면 음식 보존")
	for id in ["snack", "twig", "wildflower", "spinach_seed", "watering_can"]:
		if inv.quantity(id) == 0:
			inv.add_item(id)
		var before: int = inv.quantity(id)
		check(id not in dialogue.gift_items(inv) and dialogue.give(inv, id).is_empty() and inv.quantity(id) == before, "선물할 수 없는 품목은 보존 · " + id)
	inv.add_item("spinach")
	check(dialogue.give(inv, "spinach").is_empty() and inv.quantity("spinach") == 1, "직접 수확하지 않은 시금치는 전달 불가")
	inv.remove_item("spinach", 1)
	inv.add_item("cucumber", 1, "cucumber")
	check(dialogue.give(inv, "cucumber") == "crop" and inv.quantity("cucumber") == 0, "시금치 이외 일반 작물도 전달")
	check(inv.progression.history.count("deliver", "cucumber", "couple") == 1, "전달된 일반 작물 기록")
	inv.add_item("spinach", 1, "spinach")
	inv.add_item("red_spinach", 1, "spinach")
	var choices: PackedStringArray = dialogue.gift_items(inv)
	check("spinach" in choices and "red_spinach" in choices, "일반과 희귀 품질을 따로 선택 가능")
	game.affinity.choose("couple_dinner", "accept")
	dialogue.met = true
	game.grid.couple_home.expecting_guest = true
	game.get_node("FirstGreeting").dinner_gift_planned = true
	game.calendar.played_seconds = game.calendar.DAY_SECONDS
	check(game._save_game(), "선물 약속 저장")
	game._save_enabled = false
	game.queue_free()
	await process_frame
	game = preload("res://game/main.tscn").instantiate()
	game.save_path = save_path
	game.legacy_calendar_path = save_path + ".legacy"
	change_scene_to_node(game)
	await scene_changed
	game.set_process(false)
	player = game.get_node("Farm/Player")
	player.set_physics_process(false)
	inv = game.inventory
	check(game.active_request.get_node("Content/Dinner").visible, "이어하기에서 선물 의뢰 복원")
	check(not game._can_start_dinner() and game.grid.couple_home.expecting_guest, "22시가 지나면 다음 날 아침에도 약속만 유지")
	game.calendar.played_seconds += game.calendar.EVENING_START
	check(game._can_start_dinner(), "다음 날 18시부터 다시 식사 가능")
	player.position = game.grid.couple_home.door_foot() + Vector2.DOWN * 27
	player.facing = Vector2i.UP
	player.get_node("Tilling").clear_mouse_target()
	key(KEY_SPACE)
	var iris = game.get_node("HouseEntry")
	if iris.mask.visible:
		await finish_transition(iris)
	await process_frame
	key(KEY_DOWN)
	key(KEY_ENTER)
	await process_frame
	var bag = game.get_node("HUD/Inventory")
	var slot = bag.bag_slots[inv.bag_index("red_spinach")]
	click(slot.get_global_rect().get_center())
	key(KEY_ENTER)
	check(game.affinity.score("eunju") == 5 and game.affinity.score("seongho") == 5 and inv.quantity("red_spinach") == 0 and inv.quantity("spinach") == 1, "희귀 품질만 전달하고 두 사람 각각 +3")
	check(inv.progression.history.count("deliver", "red_spinach", "couple") == 1, "실제 전달한 희귀 품질 기록")
	game._save_enabled = false
	game.queue_free()
	await process_frame
	game = preload("res://game/main.tscn").instantiate()
	game.save_path = save_path
	game.legacy_calendar_path = save_path + ".legacy"
	change_scene_to_node(game)
	await scene_changed
	game.set_process(false)
	inv = game.inventory
	check(not game.active_request.get_node("Content/Dinner").visible, "전달 후 이어하기에서 선물 의뢰 종료 유지")
	check(game.grid.couple_home.expecting_guest and game.affinity.score("seongho") == 5 and inv.quantity("red_spinach") == 0, "선물 직후 다시 불러오면 호감도와 약속 및 수량이 함께 복원됨")
	player = game.get_node("Farm/Player")
	player.get_node("Tilling").clear_mouse_target()
	key(KEY_SPACE)
	iris = game.get_node("HouseEntry")
	if iris.mask.visible:
		await finish_transition(iris)
	await process_frame
	check(game.get_node("FirstGreeting/Dialogue/Speech").get_parsed_text() == tr(Dialogue.GIFT_REPLIES.rare_crop[0]), "재방문 시 선물을 또 요구하지 않고 반응부터 재개")
	check(game.affinity.score("seongho") == 5 and game.get_node("AffinityFeedback").get_child_count() == 0, "선물 효과는 다시 적용하지 않음")
	inv.add_item("hoe", inv.available("hoe"))
	for i in 5:
		key(KEY_SPACE)
	check(inv.snapshot().waiting_rewards.get("lunchbox") == 1 and inv.quantity("lunchbox") == 0, "가방이 가득 차면 답례 도시락 수령 대기")
	inv.remove_item("hoe", 1)
	check(inv.quantity("lunchbox") == 1 and not game.grid.couple_home.expecting_guest, "칸이 생기면 도시락을 한 번만 받음")
	game._save_enabled = false
	unload_current_scene()
	await process_frame

func walk(room: Node, action: StringName, frames: int) -> void:
	Input.action_press(action)
	for _frame in frames:
		room._physics_process(1.0 / 60.0)
	Input.action_release(action)

func capture(name_: String) -> void:
	await process_frame
	game._update_couple_ambient(0.0)
	await RenderingServer.frame_post_draw
	var directory := OS.get_cmdline_user_args()[0]
	check(root.get_texture().get_image().save_png(directory.path_join(name_ + ".png")) == OK, "부부 말풍선 캡처 " + name_)

func check_bubble_anchor(bubble: Control, head_x: float, who: String) -> void:
	var tail: TextureRect = bubble.get_node("Tail")
	var tip := tail.size.x - 3.0 if tail.flip_h else 3.0
	check(absf(bubble.position.x + bubble.size.x * 0.5 - head_x) <= 1.0, who + " 머리 위에 말풍선 가운데 정렬")
	check(absf(bubble.position.x + tail.position.x + tip - head_x) <= 1.0, who + " 머리를 말풍선 꼬리가 가리킴")

func check_waiting_stories() -> void:
	var dialogue := Dialogue.new()
	dialogue.after_rain = true
	var all_different := true
	var previous: Array = []
	for season: String in ["spring", "summer", "autumn", "winter"]:
		var topics := [Dialogue.Topic.WAITING, Dialogue.Topic.TEA, Dialogue.Topic.GARDEN]
		if season == "summer":
			topics.append(Dialogue.Topic.SUMMER)
		var allowed := topics.map(func(topic): return Dialogue.STORIES[topic])
		for attempt in 12:
			var story := dialogue.next_waiting_story(season)
			all_different = all_different and story in allowed and story != previous
			previous = story
	check(all_different, "길에서 계절에 맞는 이야기를 골라 연속 반복을 피함")
	check(dialogue.next_ambient_story(false, "spring") == Dialogue.STORIES[Dialogue.Topic.AFTER_RAIN], "길에서 나눈 대화 뒤에도 평상에서 비 갠 이야기를 들을 수 있음")

func check_story(story: Array, index: int, detail: String, expected: Texture2D = null) -> void:
	var first: String = story[0]
	var other := Dialogue.EUNJU if first == Dialogue.SEONGHO else Dialogue.SEONGHO
	var current := first if index % 2 == 0 else other
	check(panel.visible and speaker.text == tr(current) and speech.get_parsed_text() == tr(story[1][index]), detail)
	var portrait: TextureRect = panel.get_node("Portrait")
	if expected == null:
		var sheet := Dialogue.EUNJU_PORTRAIT if current == Dialogue.EUNJU else Dialogue.SEONGHO_PORTRAIT
		var face := portrait.texture as AtlasTexture
		check(face != null and face.atlas == sheet and face.region.size == Vector2(440, 440), detail + " · 화자의 단독 초상화 한 칸")
		if story[1][index] in [Dialogue.TEASE_EUNJU, Dialogue.TOO_MUCH_FOOD]:
			check(face != null and face.region.position.x == face.region.size.x * Dialogue.SeonghoMood.JOKING, "성호가 농담할 때 성호의 장난스러운 표정")
	else:
		check(portrait.texture == expected, detail + " · 대사에 맞는 부부 초상화")
	check(portrait.size.x == (110 if expected == null else 138), detail + " · 단독과 공동 초상화 폭 전환")
	check(portrait.get_global_rect().end.x <= speech.get_global_rect().position.x, detail + " · 초상화와 본문 분리")

func check_installation_gifts() -> void:
	var inv := preload("res://features/inventory/inventory.gd").new(preload("res://config/initial_inventory.tres"))
	var dialogue := Dialogue.new()
	for id: String in inv.catalog:
		if inv.catalog[id].placement == null:
			continue
		if inv.quantity(id) == 0:
			inv.add_item(id)
		if id == "workbench":
			check(id not in dialogue.gift_items(inv) and dialogue.give(inv, id).is_empty(), "마지막 제작대는 선물에서 제외")
			inv.add_item(id)
		var before := inv.quantity(id)
		check(id in dialogue.gift_items(inv) and dialogue.give(inv, id) == "installation", "설치물 선물 · " + id)
		check(inv.quantity(id) == before - 1, "설치물 한 개만 차감 · " + id)

func check_affinity() -> void:
	var model := preload("res://features/greeting/affinity.gd").new()
	check(model.restore({}) and model.score("woody") == 0, "이전 저장은 중립으로 시작")
	for old_gift in ["wildflower", "spinach", "snack", "twig"]:
		var previous := {"scores": {"seongho": 4, "eunju": 2}, "answers": {"couple_garden": "challenge", "couple_gift": old_gift}}
		check(model.restore(previous) and model.snapshot() == previous, "옛 선물과 기존 점수 유지 · " + old_gift)
	model.restore({})
	check(model.choose("couple_garden", "gradual").is_empty() and not model.answered("couple_garden"), "삭제한 상담은 새로 기록하지 않음")
	for retired in ["rare_crop", "feast", "bench_repair", "firewood_story", "campfire_story", "first_firewood", "warm_night"]:
		for answer in ["accept", "learn", "report"]:
			check(model.choose(retired, answer).is_empty() and not model.answered(retired), "종료된 이벤트는 호감도를 바꾸지 않음 · " + retired)
	var legacy := {"scores": {"woody": 7}, "answers": {"bench_repair": "accept", "firewood_story": "learn", "campfire_story": "learn", "warm_night": "report"}}
	var old_model := preload("res://features/greeting/affinity.gd").new()
	check(old_model.restore(legacy) and old_model.snapshot() == legacy, "종료된 이벤트의 기존 점수와 답변은 보존")
	model.choose("small_home", "kind")
	model.choose("first_order", "accept")
	check(model.score("woody") == 2 and model.score("shopkeeper") == 1, "텐트 선물에 대한 답변과 첫 납품 수락 반응")
	model.choose("kimjang", "decline")
	var data := model.snapshot()
	check(model.restore(data) and model.choose("kimjang", "accept").is_empty() and model.score("headman") == 0, "중립 답변도 한 번만 집계")
	model.choose("small_home", "small")
	check(model.snapshot() == data, "다른 답변으로 다시 선택해도 중복 반영 없음")
	check(not model.restore({"scores": {"woody": "오류"}}) and model.snapshot() == data, "잘못된 저장은 기존 상태 보존")
	for event in ["first_order", "kimjang"]:
		var resident := "shopkeeper" if event == "first_order" else "headman"
		for answer in ["accept", "hesitant", "decline"]:
			model.restore({})
			model.choose(event, answer)
			var expected := 1 if answer == "accept" else 0
			check(model.score(resident) == expected and model.choose(event, "accept").is_empty(), "최초 선택만 기록 · " + event + answer)
			check(model.complete_delivery(event) == {resident: 2} and model.score(resident) == expected + 2, "답변과 전달 점수 합산 · " + event + answer)
			check(old_model.restore(model.snapshot()) and old_model.complete_delivery(event).is_empty() and old_model.score(resident) == expected + 2, "저장 복원 후 중복 방지 · " + event)
	check(not model.restore({"deliveries": {"kimjang": 42}}) and not model.restore({"deliveries": {"unknown": true}}), "잘못된 전달 기록 거절")
	model.restore({})
	model.choose("block_reply", "praise")
	model.choose("fire_reply", "together")
	check(old_model.restore(model.snapshot()) and old_model.score("woody") == 4, "우디의 두 제작법 대화 점수 복원")
	for gift in ["crop", "rare_crop", "installation", "none"]:
		model.restore({})
		model.choose("couple_gift", gift)
		var points: int = {"crop": 2, "rare_crop": 3, "installation": 2, "none": 0}[gift]
		check(model.score("seongho") == points and model.score("eunju") == points, "선물별 호감도 · " + gift)
		check(model.restore(model.snapshot()) and model.choose("couple_gift", "rare_crop").is_empty(), "저장 후 선물 점수 중복 방지 · " + gift)
