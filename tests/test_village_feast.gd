extends SceneTree

const MAIN := preload("res://game/main.tscn")
const SAVE := preload("res://game/game_save.gd")
const GREETING := preload("res://features/greeting/first_greeting.gd")
const FORECAST := preload("res://config/weather/forecast.tres")
const RAIN := preload("res://config/weather/rain.tres")
const THUNDER := preload("res://config/weather/thunderstorm.tres")
const TYPHOON := preload("res://config/weather/typhoon.tres")
var path := OS.get_temp_dir().path_join("village-feast-%d.save" % OS.get_process_id())
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func new_game() -> Node:
	var game := MAIN.instantiate()
	game.save_path = path
	game.legacy_calendar_path = path + ".legacy"
	change_scene_to_node(game)
	await scene_changed
	return game

func key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		root.push_input(event, true)

func finish_dialogue(greeting: Node) -> void:
	for _i in 12:
		if not greeting.get_node("Dialogue").is_visible_in_tree():
			return
		key(KEY_SPACE)
		await process_frame

func run() -> void:
	root.size = Vector2i(704, 448)
	var game = await new_game()
	var greeting = game.get_node("FirstGreeting")
	var feast = game.village_feast
	var player = game.get_node("Farm/Player")
	var inv = game.inventory
	greeting.player_name = "나리"
	greeting.phase = GREETING.Phase.DONE
	greeting.set_process_input(false)
	greeting.hide()
	greeting.feast = GREETING.Feast.DELIVERED
	greeting.lesson = GREETING.Lesson.ASSIGNED
	greeting.shop_intro = GREETING.ShopIntro.DONE
	greeting.shop_order.accepted = true
	greeting.shop_order.season = "spring"
	greeting.shop_order.hoe_delivered = true
	greeting.shop_order.hoe_harvests = 1
	inv.progression.learn_recipe(GREETING.FERTILIZER_RECIPE)
	inv.credit_request_rewards({GREETING.ShopOrder.RECEIPT: 145} as Dictionary[String, int])
	check(not greeting.festival_ready(inv), "상점 수리 사례까지 받아야 잔치 예고를 들을 수 있다")
	inv.credit_request_rewards({GREETING.ShopOrder.WOOD_MISSION: 75} as Dictionary[String, int])
	check(greeting.festival_ready(inv) and not greeting.festival_announced(), "의뢰 네 건 이후 예고 가능")
	var order_crop: Resource = inv.catalog.young_radish_seed.crop
	inv.progression.history.record("feast_order", order_crop.rare_id, "", 2)
	greeting.get_node("../Farm/Headman/Visit").wait_at_home()
	game.get_node("HUD").show()
	game._update_farm_hud()
	player.position = feast.flag_foot() + Vector2.DOWN * 4 * game.grid.tile_size
	game.weather = RAIN
	game._open_headman_conversation(false)
	check(greeting.get_node("Dialogue/Speech").get_parsed_text().contains("준비가 다 됐구먼"), "다시 말을 걸었을 때 잔치 예고")
	key(KEY_SPACE)
	check(greeting.get_node("Dialogue/Speech").get_parsed_text().contains("날이 개면"), "비 오는 날에는 이장님이 날이 개면 연다고 안내")
	await finish_dialogue(greeting)
	check(greeting.festival_announced() and not feast.active, "대화를 다 듣고 나서 예고 상태만 저장")
	var start: Vector2 = feast.flag_foot() + Vector2.DOWN * game.grid.tile_size * 0.6
	player.position = start
	for wet: Resource in [RAIN, THUNDER, TYPHOON]:
		game.weather = wet
		game._process(0.0)
		check(not feast.active, "%s에는 마당에서도 잔치가 열리지 않는다" % wet.id)
	player.position = start + Vector2.DOWN * game.grid.tile_size * 3.0
	game.weather = FORECAST.weather_on(0, "spring")
	game._process(0.0)
	check(not feast.active, "날씨가 개어도 떨어져 있으면 대기")
	player.position = start
	game._process(0.0)
	check(feast.active, "깃발에 가까워지면 잔치 시작")
	if not feast.active:
		print("잔치 첫 진입 실패")
		quit(1)
		return
	await game.get_node("HouseEntry").finished
	check(feast._guests.size() == 4 and game.grid.feast_feet.size() == 6 and feast.get_child_count() == 6, "주민 네 팀과 좌판·평상만 배치하며 가운데 식탁은 없음")
	var art := preload("res://config/art/default_character_art.tres")
	for i in feast._guests.size():
		var guest: Sprite2D = feast._guests[i]
		var feet: Array = [Vector2(-12, 0), Vector2(14, 0)] if i == 3 else [Vector2.ZERO]
		var shadows := guest.get_children().filter(func(child): return child is Sprite2D and child.texture == art.shadow)
		check(shadows.size() == feet.size(), "잔치 주민의 그림자 수가 발 위치에 맞는다")
		for j in shadows.size():
			var shadow: Sprite2D = shadows[j]
			var anchor := shadow.to_global(shadow.get_rect().position + art.shadow_foot)
			check(anchor.is_equal_approx(guest.to_global(feet[j])), "그림자 기준점이 주민 발밑에 있다")
	var aisle: Vector2 = feast._guests[0].position + Vector2.RIGHT * game.grid.tile_size
	var approach: Vector2 = aisle + Vector2.DOWN * game.grid.tile_size * 0.65
	check(game.grid.walk_to(approach, aisle).is_equal_approx(aisle), "식탁이 있던 가운데 칸은 이동 가능")
	var woody = feast._guests[2]
	check(woody._pose.texture == woody.pose_frames.get_frame_texture(&"idle", 0) and not woody._boots.visible, "잔치에서도 우디의 평소 정면 원화 한 장을 표시한다")
	check(feast.get_child(4).get_child(1).texture == inv.catalog[order_crop.rare_id].icon, "좌판에 희귀 납품 그림 반영")
	await finish_dialogue(greeting)
	key(KEY_TAB)
	key(KEY_K)
	check(not game.get_node("HUD/Inventory").panel.visible and not game.get_node("HUD/Inventory").skills_panel.visible, "잔치 중 가방과 숙련도 입력 잠금")
	var before: Vector2 = player.position
	Input.action_press("move_down")
	player._physics_process(0.08)
	Input.action_release("move_down")
	player._physics_process(0.0)
	check(player.position.y > before.y, "잔치 중 이동 가능")
	player.position = feast._guests[0].position + Vector2.DOWN * game.grid.tile_size
	key(KEY_SPACE)
	await finish_dialogue(greeting)
	check(feast._heard[0] and not feast._markers[0].visible and not greeting.feast_held, "한 팀과 이야기하면 느낌표만 사라짐")
	check(game._save_game(), "잔치 도중 저장")
	var state := SAVE.new().read(path)
	check(not state.get("feast_held", false) and state.position == start, "진행 중 저장은 마당 진입 위치와 예고만 기록")
	game = await new_game()
	greeting = game.get_node("FirstGreeting")
	feast = game.village_feast
	player = game.get_node("Farm/Player")
	inv = game.inventory
	game.weather = FORECAST.weather_on(0, "spring")
	game._process(0.0)
	check(greeting.festival_announced() and not feast.active, "다시 열면 마당에서 예고 상태로 돌아옴")
	player.position = start + Vector2.DOWN * game.grid.tile_size * 3.0
	game._process(0.0)
	player.position = start
	game._process(0.0)
	check(feast.active, "다시 접근하면 잔치를 처음부터 경험")
	if not feast.active:
		quit(1)
		return
	await game.get_node("HouseEntry").finished
	await finish_dialogue(greeting)
	check(not feast._heard.has(true), "대화 체크는 중간 저장에 남기지 않음")
	var reward: String = feast.next_seed()
	var previous: int = inv.quantity(reward)
	var money: int = inv.money
	check(inv.add_item("twig", inv.available("twig")) and inv.available(reward) == 0, "답례를 위한 가방 수령 대기 조건")
	for i in feast._guests.size():
		player.position = feast._guests[i].position + Vector2.DOWN * game.grid.tile_size
		if i == 3:
			var click := InputEventMouseButton.new()
			click.pressed = true
			click.button_index = MOUSE_BUTTON_LEFT
			var guest: Sprite2D = feast._guests[i]
			click.position = guest.get_global_transform_with_canvas() * guest.get_rect().get_center()
			root.push_input(click, true)
		else:
			key(KEY_SPACE)
		check(greeting.get_node("Dialogue").is_visible_in_tree(), "잔치 주민과 대화 · %d" % i)
		if i == 2:
			check(feast._guests[i]._talk_motion != null, "잔치 우디에게 말을 걸면 기존 대화 모션을 재생")
			var face := greeting.get_node("Dialogue/Portrait").texture as AtlasTexture
			check(face != null and face.atlas == GREETING.WOODY_PORTRAITS and face.region == Rect2(128, 0, 128, 133), "잔치에서 우디가 웃는 표정으로 인사한다")
		await finish_dialogue(greeting)
		if i == 2:
			check(feast._guests[i]._talk_motion == null, "잔치 대화를 마치면 우디 정면 자세로 복귀")
	check(feast._heard.all(func(heard): return heard), "부부를 포함한 네 팀 대화로 마무리")
	if game.get_node("HouseEntry/Mask").visible:
		await game.get_node("HouseEntry").finished
	check(greeting.feast_held and not feast.active and feast.get_child_count() == 0 and game.grid.feast_feet.is_empty(), "건배 후 임시 배치 전부 제거")
	check(player.position == start and inv.quantity(reward) == previous and inv._waiting_rewards.get(reward) == 3 and inv.money == money, "마당 복귀와 다음 계절 씨앗 세 봉 수령 대기")
	check(SAVE.new().read(path).get("feast_held", false), "종료 저장에 잔치 완료를 기록")
	game = await new_game()
	inv = game.inventory
	check(game.get_node("FirstGreeting").feast_held and not game.village_feast.active and inv._waiting_rewards.get(reward) == 3, "재접속 후 완료와 수령 대기 보존")
	var slot: int = inv.bag_index("twig")
	var twig_count: int = inv.store.count_at(inv.SLOT_COUNT + slot)
	check(inv.discard_from_bag(slot, "twig", twig_count) and inv.quantity(reward) == previous + 3 and not inv._waiting_rewards.has(reward), "가방을 비우면 답례를 한 번만 수령")
	unload_current_scene()
	await process_frame
	for suffix in ["", ".bak", ".tmp", ".legacy"]:
		DirAccess.remove_absolute(path + suffix)
	print("마을 잔치 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
