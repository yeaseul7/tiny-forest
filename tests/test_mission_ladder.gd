extends SceneTree

const Progress := preload("res://features/progression/progression.gd")
var failed := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

func check_first_harvests() -> void:
	var progress := Progress.new()
	progress.record_action("till", "", "", 6)
	for cycle in [1, 2]:
		progress.record_action("plant", "spinach", "", 6)
		progress.record_action("water", "spinach", "planted", 6)
		progress.record_action("harvest", "spinach", "spinach", 6)
		progress.restore(progress.snapshot())
		check(progress.farming_xp == (48 if cycle == 1 else 90) and progress.level("farming") == 1 and progress.unread_levels.is_empty(), "초기 여섯 칸 %d회 재배 후에도 농사 Lv.1 유지" % cycle)
	progress.record_action("plant", "spinach", "", 3)
	check(progress.farming_xp == 96 and progress.level("farming") == 1, "기존 승급 기준을 지나도 농사 Lv.1 유지")

func check_starter_pace() -> void:
	# 한 작기는 파종·급수·수확이다. 첫 경작 이후 같은 밭을 재사용한다.
	for daily_gathers in [25, 30]:
		var progress := Progress.new()
		var plan := [[6, 6], [6, 6], [6, 6], [6, 6]] if daily_gathers == 25 else [[6, 9], [9, 9], [9]]
		var tilled := 0
		for day in plan.size():
			for plots: int in plan[day]:
				if plots > tilled:
					progress.record_action("till", "", "", plots - tilled)
					tilled = plots
				progress.record_action("plant", "spinach", "", plots)
				progress.record_action("water", "spinach", "planted", plots)
				progress.record_action("harvest", "spinach", "spinach", plots)
			progress.record_action("gather", "twig", "", daily_gathers)
			var rank := 2 if day + 1 == plan.size() else 1
			check(progress.level("farming") == rank and progress.level("foraging") == rank, "%d일 일정의 %d일차 농사·채집 레벨" % [plan.size(), day + 1])
			progress.restore(progress.snapshot())

func check_later_pace() -> void:
	# 하루 평균 획득량으로 계산한 목표일이다. 개간과 첫 경작은 구간별 한 번만 더한다.
	var progress := Progress.new()
	var crops := [preload("res://config/crops/spinach.tres"), preload("res://config/crops/lettuce.tres"), preload("res://config/crops/scallion.tres"), preload("res://config/crops/minari.tres")]
	var plots := [12, 12, 16, 24, 28, 30, 32, 34, 36]
	var fertilized := [0, 0, 0, 0, 8, 15, 31, 34, 30]
	var gather_daily := [28, 28, 30, 32, 34, 36, 40, 42, 44]
	var farm_days := [4, 10, 19, 29, 42, 56, 74, 94, 119]
	var gather_days := [4, 10, 18, 27, 39, 54, 72, 92, 117]
	for day in range(1, 120):
		var i := progress.level("farming") - 1
		if day == 1:
			progress.record_action("till", "", "", 6)
		elif i > 0 and day == farm_days[i - 1] + 1:
			progress.record_action("till", "", "", plots[i] - (6 if i == 1 else plots[i - 1]))
			progress.record_action("expand", "", "", plots[i] - (9 if i == 1 else plots[i - 1]))
		var crop: Resource = crops[mini(i, 3)]
		progress.record_action("plant", crop.id, "", plots[i])
		for cycle in crop.harvests_per_plant:
			if i < 3:
				progress.record_action("water", crop.id, "planted", plots[i])
			progress.record_action("harvest", crop.id, crop.id, plots[i])
		progress.record_action("fertilize", "", "", fertilized[i])
		if i == 7: # Lv.8의 목표 일수에는 향후 발효 작업 하루 한 회를 가정한다.
			progress.record_action("ferment")
		check(progress.level("farming") == i + (2 if day == farm_days[i] else 1), "농사 목표일 %d일차" % day)
		i = progress.level("foraging") - 1
		if i < gather_days.size():
			var mushrooms := maxi(0, i - 1)
			progress.record_action("gather", "twig", "", gather_daily[i] - 2 * mushrooms)
			progress.record_action("gather", "oyster", "", mushrooms)
			check(progress.level("foraging") == i + (2 if day == gather_days[i] else 1), "채집 목표일 %d일차" % day)

func check_gather_points() -> void:
	var progress := Progress.new()
	var groups := {
		1: ["twig", "vine", "pebble", "shepherds_purse", "wild_raspberry", "acorn", "silvergrass", "meadow_flower", "herb", "fallen_leaf", "pine_cone"],
		2: ["oyster", "shiitake", "mulberry", "black_raspberry", "wild_grape", "chestnut", "walnut", "pine_nut", "mushroom_log"],
		3: ["honey", "glow_mushroom", "evening_primrose", "deodeok", "balloon_flower_root", "solomons_seal"],
		5: ["reishi"],
	}
	for points: int in groups:
		for item: String in groups[points]:
			var before: int = progress.xp.foraging
			progress.record_action("gather", item, "", 2)
			check(progress.xp.foraging == before + 2 * points, item + " 채집물별 점수")
	progress.record_action("gather", "honey", "hive")
	progress.record_action("weed_pull", "weed")
	var data := progress.snapshot()
	data.erase("foraging_xp")
	var total: int = progress.xp.foraging
	progress.restore(data)
	check(progress.xp.foraging == total, "채집물별 점수와 출처가 행동 기록으로도 복원됨")
	data.xp_version = 3
	data.levels.foraging = 1
	data.history = {"gather/honey/": 5, "gather/oyster/": 3}
	progress.restore(data)
	check(progress.xp.foraging == 8, "이전 채집 점수에 가중치 소급 없음")

func check_old_saves(version: int) -> void:
	var progress := Progress.new()
	for id: String in progress.skills:
		var old: Array = Progress.OLD_XP[version][id]
		var current: PackedInt32Array = progress.skills[id].xp_thresholds
		for i in old.size():
			var data := {"xp_version": version, "levels": {id: i + 1}}
			var points: int = old[i]
			if i < old.size() - 1:
				points += floori((old[i + 1] - old[i]) * 0.5)
			data[id + "_xp"] = points
			check(progress.valid_records(data), "%s Lv.%d 이전 저장 허용" % [id, i + 1])
			progress.restore(data)
			check(progress.level(id) == i + 1 and progress.unread_levels.is_empty(), "기존 숙련도와 확인 상태 유지")
			if i < old.size() - 1:
				var ratio := inverse_lerp(old[i], old[i + 1], points)
				var expected := lerpf(current[i], current[i + 1], ratio)
				check(absf(progress.xp[id] - expected) <= 0.5, "이전 구간의 진행률을 반올림해 보존")
			else:
				check(progress.xp[id] == current[i], "기존 최고 레벨은 Lv.5 시작점 유지")
			var converted := progress.snapshot()
			progress.restore(converted)
			check(progress.snapshot() == converted, "이관된 점수는 재접속해도 동일")

# 이전 저장의 환산과 각 분야의 누적 경험치 경계를 검증한다.
func check_growth_rules() -> void:
	var progress := Progress.new()
	check(progress.skills.size() == 2 and progress.skills.has("farming") and progress.skills.has("foraging"), "농사·채집 두 분야만 승급")
	for action in ["chop", "split", "uproot", "place"]:
		progress.record_action(action, "wood")
		check(progress.history.count(action) == 1, action + " 행동 기록 보존")
	var delivery: Dictionary[String, int] = {"spinach": 3}
	progress.record_delivery(delivery, "shopkeeper")
	check(progress.xp == {"farming": 0, "foraging": 0}, "벌목·설치·납품 자체에는 경험치 없음")
	for id: String in ["farming", "foraging"]:
		var action := "till" if id == "farming" else "gather"
		var item := "" if id == "farming" else "twig"
		var cap := 52500 if id == "farming" else 4400
		progress.record_action(action, item, "", cap - 1)
		check(progress.level(id) == 9, id + " 최고 레벨 직전")
		progress.record_action(action, item)
		check(progress.level(id) == 10 and progress.xp[id] == cap, id + " 반복 행동으로 최고 레벨 도달")
		progress.record_action(action, item)
		check(progress.xp[id] == cap, id + " 최고 레벨에서 추가 적립 중지")

func _initialize() -> void:
	check_growth_rules()
	check_first_harvests()
	check_starter_pace()
	check_later_pace()
	check_gather_points()
	check_old_saves(2)
	check_old_saves(3)
	var old := Progress.new()
	old.restore({"levels": {"farming": 1, "foraging": 1}, "farming_xp": 95, "foraging_xp": 29})
	check(old.xp == {"farming": 95, "foraging": 29}, "승급 전 저장의 기존 누적 점수 보존")
	old.restore({"levels": {"farming": 3, "foraging": 2}, "farming_xp": 227, "foraging_xp": 55})
	check(old.xp == {"farming": 1849, "foraging": 182} and old.unread_levels.is_empty(), "기존 농사·채집의 레벨 내 진행도 유지")
	var converted := old.snapshot()
	old.restore(converted)
	check(old.snapshot() == converted, "다시 불러올 때 누적 경험치 보정 중복 방지")
	converted.xp_version = "2"
	check(not old.valid_records(converted), "잘못된 경험치 버전 거절")
	old.restore({"levels": {"farming": 2, "foraging": 2}, "farming_xp": 24, "foraging_xp": 10})
	check(old.levels == {"farming": 2, "foraging": 2} and old.xp == {"farming": 288, "foraging": 90} and old.unread_levels.is_empty(), "이전 승급 기준으로 달성한 두 분야의 Lv.2를 알림 없이 유지")
	old.restore({"levels": {"farming": 1}, "history": {"harvest/spinach/red_spinach": 7, "harvest_tool/spinach/hoe": 7, "deliver/red_spinach/headman": 7}})
	check(old.level("farming") == 1 and old.farming_xp == 28 and old.unread_levels.is_empty(), "이전 수확 기록을 한 번만 환산하고 조용히 복원")
	old.restore(old.snapshot())
	check(old.farming_xp == 28 and old.unread_levels.is_empty(), "새 저장을 다시 읽어도 경험치 중복 없음")
	old.restore({"levels": {"farming": 3}, "history": {"plant/spinach/": 1}})
	check(old.farming_xp == 1128, "기록이 적은 기존 농장도 달성 레벨 보존")
	old.restore({"levels": {"farming": 1}, "history": {"water//": 50, "water/spinach/planted": 2}})
	check(old.farming_xp == 2, "경험치 없는 저장은 작물이 확인되는 급수만 환산")
	old.restore({"levels": {"farming": 2}, "farming_xp": 110, "history": {"water//": 50}})
	check(old.farming_xp == 411, "버전 표기 전 농사 Lv.2의 구간 진행률 보존")
	var legacy := {
		"levels": {"farming": 2, "installation": 3},
		"completed": ["shop_wood_order"], "unread_missions": ["logging_make_hatchet"],
		"history": {"chop/young_tree/axe": 3, "acquire/wood/": 9, "uproot//": 1, "split/wood/axe": 1,
			"gather/twig/": 7, "weed_pull/weed/": 2, "place/workbench/": 1, "expand_fence/wooden_fence/": 6, "place_fence//": 7}
	}
	var events := []
	old.level_up.connect(func(id, rank): events.append([id, rank]))
	old.xp_gained.connect(func(id, gain): events.append([id, gain]))
	old.level_recipe_learned.connect(func(recipe): events.append(recipe.id))
	old.restore(legacy)
	check(old.xp == {"farming": 288, "foraging": 9}, "옛 기록의 환산과 기존 레벨 하한")
	check(not old.learned.has("recipe_felling_axe") and old.unread_levels.is_empty() and events.is_empty(), "벌목 이력만으로 새 제작법을 지급하지 않음")
	var migrated := old.snapshot()
	check(not migrated.has("completed") and not migrated.has("unread_missions"), "이전 기본 미션 표식 정리")
	old.restore(migrated)
	check(old.snapshot() == migrated and events.is_empty(), "재접속 시 환산과 승급 중복 없음")
	legacy.levels.installation = 1
	old.restore(legacy)
	check(not old.xp.has("installation") and not migrated.has("installation_xp"), "과거 설치 기록을 환산하지 않음")
	check(not old.skills.has("logging"), "벌목 숙련도 폐지")
	check(old.skills.farming.xp_thresholds == PackedInt32Array([0, 288, 1128, 3600, 7000, 12000, 18500, 27500, 38500, 52500]), "농사 누적 승급 기준")
	check(old.skills.foraging.xp_thresholds == PackedInt32Array([0, 90, 255, 510, 800, 1200, 1740, 2460, 3300, 4400]), "채집 누적 승급 기준")
	var actions := {"farming": "till", "foraging": "gather"}
	for id: String in actions:
		var progress := Progress.new()
		var skill: Resource = progress.skills[id]
		var thresholds: PackedInt32Array = skill.xp_thresholds
		check(skill.level_cap == 10 and thresholds.size() == 10 and thresholds[0] == 0, "%s 레벨 범위" % id)
		var step: int = skill.action_xp[actions[id]]
		var notices := []
		progress.level_up.connect(func(category, rank): notices.append([category, rank]))
		for rank in range(2, 11):
			var remaining: int = thresholds[rank - 1] - progress.xp[id]
			progress.record_action(actions[id], "", "", int(remaining / step) - 1)
			check(progress.level(id) == rank - 1 and progress.xp[id] == thresholds[rank - 1] - step, "%s 승급 직전" % id)
			progress.record_action(actions[id])
			check(progress.level(id) == rank and notices.size() == rank - 1 and notices.back() == [id, rank], "%s Lv.%d 도달과 알림 한 번" % [id, rank])
			var saved := progress.snapshot()
			progress.restore(saved)
			check(progress.snapshot() == saved and notices.size() == rank - 1, "%s 승급 복원" % id)
		progress.record_action(actions[id])
		check(progress.xp[id] == thresholds[-1] and notices.size() == 9, "%s 최고 레벨 상한" % id)
		for invalid in [-1, thresholds[-1] + 1, 2.5, "3"]:
			var broken := progress.snapshot()
			broken[id + "_xp"] = invalid
			check(not progress.valid_records(broken), "%s 손상된 경험치 거절" % id)
	var logging := Progress.new()
	logging.record_action("chop", "young_tree", "axe", 3)
	check(not logging.xp.has("logging") and not logging.learned.has("recipe_felling_axe"), "벌목만으로 도끼 제작법을 배우지 않음")
	var bag := preload("res://features/inventory/inventory.gd").new(preload("res://config/initial_inventory.tres"))
	var data := bag.snapshot()
	data.progression.xp_version = 2
	data.progression.erase("foraging_xp")
	data.progression.history["gather/twig/"] = 216
	check(bag.restore_snapshot(data) and bag.bag_size() == 36 and bag.progression.level("foraging") == 4, "이전 채집 기록으로 여러 단계 오르면 가방도 함께 확장")
	check(bag.restore_snapshot(bag.snapshot()) and bag.bag_size() == 36 and bag.progression.xp.foraging == 527, "확장된 가방과 잔여 경험치 유지")
	var previous := bag.snapshot()
	previous.progression.levels.logging = 2
	previous.progression.logging_xp = 10
	previous.progression.foraging_xp = 60
	check(bag.restore_snapshot(previous) and not bag.progression.xp.has("logging") and bag.progression.xp.foraging == 510, "벌목 경험치 제거와 채집 Lv.4 하한 보존")
	check(bag.bag_size() == 36 and bag.progression.learned.has("recipe_felling_axe") and bag.progression.unread_levels.is_empty(), "기존 가방과 도끼 제작법을 재알림 없이 유지")
	var last := bag.snapshot()
	last.progression.xp_version = 3
	last.progression.levels = {"farming": 4, "foraging": 4}
	last.progression.farming_xp = 10907
	last.progression.foraging_xp = 1019
	last.progression.unread_levels = {"farming": 4}
	check(bag.restore_snapshot(last) and bag.progression.xp == {"farming": 6999, "foraging": 799}, "v3 승급 직전 반올림으로 승급하지 않음")
	check(bag.progression.unread_levels == {"farming": 4}, "읽지 않은 기존 승급만 유지")
	last.progression.levels.foraging = 6
	check(not bag.restore_snapshot(last), "기존 저장의 잘못된 최고 레벨 거절")
	var sizes := [18, 24, 30, 36, 42, 42, 48, 48, 54, 60]
	var expanded := preload("res://features/inventory/inventory.gd").new(preload("res://config/initial_inventory.tres"))
	for i in sizes.size():
		var target: int = expanded.progression.skills.foraging.xp_thresholds[i]
		expanded.progression.record_action("gather", "twig", "", target - expanded.progression.xp.foraging)
		check(expanded.bag_size() == sizes[i] and bag.restore_snapshot(expanded.snapshot()) and bag.bag_size() == sizes[i], "채집 Lv.%d 소지품과 저장 복원" % (i + 1))
	print("분야별 경험치 검증 %d개, 실패 %d개" % [checks, failed])
	quit(1 if failed else 0)
