extends SceneTree

const Icons := preload("res://features/ui/season_icons.gd")
const Seasons := preload("res://config/season_catalog.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func run() -> void:
	var game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	# 계절 경계를 넘길 때 방문 연출로 시계가 멈추지 않도록 울타리 의뢰 진행 중으로 둔다.
	game.poppy.stage = game.poppy.Stage.FENCE
	var calendar = game.get_node("HUD/Calendar")
	var date: Label = calendar.get_node("%Date")
	var time: Label = calendar.get_node("%Time")
	var icon: TextureRect = calendar.get_node("%SeasonIcon")
	var season_seconds: int = game.calendar.DAY_SECONDS * game.calendar.DAYS_PER_SEASON
	for index in Seasons.SEASONS.size():
		var id: String = Seasons.id_at(index)
		if index > 0:
			game.calendar.played_seconds = index * season_seconds - 1
			game._process(1)
		check(icon.texture == Icons.TEXTURES[id], "달력 계절 전환 · " + id)
		check(date.text == Seasons.label_for(id) + " 1일차" and calendar.accessibility_name == date.text, "계절 첫날과 접근성 이름 · " + id)
	var detail = game.get_node("HUD/SeedShop").detail_view
	for item: Resource in game.inventory.catalog.values():
		if item.crop == null:
			continue
		detail.show_item(item, game.inventory, item.icon, item.id)
		var row = detail.get_node("%PlantingSeasons")
		check(row.visible and row.get_child_count() == item.crop.seasons.size(), item.id + "의 실제 파종 계절 수")
		for season: String in item.crop.seasons:
			check(row.has_node(season) and row.get_node(NodePath(season)).texture == Icons.TEXTURES[season], item.id + "의 계절 PNG · " + season)
	var seed = game.inventory.catalog.spinach_seed
	var tip = preload("res://features/inventory/item_tooltip.gd").new(seed.display_name, seed)
	var icons = tip.find_child("Seasons", true, false)
	check(icons.get_child_count() == 4 and icons.get_child(0).name == "spring" and icons.get_child(3).name == "winter", "사계절 툴팁은 봄부터 겨울까지 네 아이콘")
	tip.free()
	detail.show_item(game.inventory.catalog.hoe, game.inventory, game.inventory.catalog.hoe.icon, "hoe")
	check(not detail.get_node("%HarvestSeasonFact").visible, "씨앗에서 도구로 전환하면 수확 도구와 계절 행 숨김")
	var reward = preload("res://features/progression/skill_reward.tscn").instantiate()
	root.add_child(reward)
	var rich: RichTextLabel = reward._make_custom_tooltip("제철 씨앗\n봄 · 봄동 2회\n여름 · 오이 1회\n가을 · 가을무 1회\n겨울 · 겨울당근 1회")
	for season: Dictionary in Seasons.SEASONS:
		check(rich.text.contains("res://assets/ui/seasons/%s.png" % season.id), "숙련도 툴팁의 계절 PNG · " + season.id)
	check(rich.text.contains("봄동") and rich.text.contains("겨울당근"), "계절이 들어간 작물 이름 보존")
	rich.free()
	reward.free()
	game.calendar.played_seconds = season_seconds * 4 - game.calendar.DAY_SECONDS - 1
	game._process(1)
	var expected := {"ko": "겨울 30일차", "en": "Winter, Day 30", "zh_CN": "冬第30天", "ja": "冬30日"}
	var morning := {"ko": "아침", "en": "Morning", "zh_CN": "早晨", "ja": "朝"}
	var paper: Control = calendar.get_node("Paper")
	var help: Control = game.get_node("HUD/Controls/HelpButton")
	for locale: String in expected:
		TranslationServer.set_locale(locale)
		for frame in 3:
			await process_frame
		check(date.text == expected[locale] and icon.texture == Icons.TEXTURES.winter, locale + "의 겨울 마지막 날")
		check(time.text == morning[locale] and calendar.accessibility_description == "06:00" and paper.get_global_rect().encloses(time.get_global_rect()) and not time.get_global_rect().intersects(date.get_global_rect()), locale + " 시간대와 날짜의 배치 및 정확한 시각 접근성")
		check(paper.get_global_rect().encloses(date.get_global_rect()) and date.size.x >= date.get_minimum_size().x and paper.get_global_rect().end.x <= help.get_global_rect().position.x - 6, locale + " 긴 날짜의 여백과 도움말 간격")
	var controls = game.get_node("HUD/Controls")
	for index in controls.UiScale.OPTIONS.size():
		controls._scale_index = index
		controls._apply_scale()
		check(paper.get_global_rect().end.x <= help.get_global_rect().position.x - 6, "화면 배율 %d에서 시계와 도움말 간격" % index)
	TranslationServer.set_locale("ko")
	game._process(game.calendar.DAY_SECONDS)
	check(game.calendar.year == 2 and date.text == "봄 1일차" and icon.texture == Icons.TEXTURES.spring, "새해 첫날 봄 아이콘과 연차 없는 날짜")
	# 내보낸 팩에서도 단독 실행하므로 tests 폴더의 공통 도우미를 불러오지 않는다.
	var jingle: AudioStreamPlayer = game.get_node("NewDayJingle")
	if jingle.playing:
		await jingle.finished
	game.queue_free()
	await process_frame
	print("계절 아이콘 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
