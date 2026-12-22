extends SceneTree

const Progress := preload("res://features/progression/progression.gd")
var failed := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

# 이전 저장의 환산과 각 분야의 누적 경험치 경계를 검증한다.
func _initialize() -> void:
	var old := Progress.new()
	old.restore({"levels": {"farming": 1}, "history": {"harvest/spinach/red_spinach": 7, "harvest_tool/spinach/hoe": 7, "deliver/red_spinach/headman": 7}})
	check(old.level("farming") == 2 and old.farming_xp == 28 and old.unread_levels.is_empty(), "이전 수확 기록을 한 번만 환산하고 조용히 복원")
	old.restore(old.snapshot())
	check(old.farming_xp == 28 and old.unread_levels.is_empty(), "새 저장을 다시 읽어도 경험치 중복 없음")
	old.restore({"levels": {"farming": 3}, "history": {"plant/spinach/": 1}})
	check(old.farming_xp == 96, "기록이 적은 기존 농장도 달성 레벨 보존")
	old.restore({"levels": {"farming": 1}, "history": {"water//": 50, "water/spinach/planted": 2}})
	check(old.farming_xp == 2, "경험치 없는 저장은 작물이 확인되는 급수만 환산")
	old.restore({"levels": {"farming": 2}, "farming_xp": 50, "history": {"water//": 50}})
	check(old.farming_xp == 50, "이미 지급해 저장한 경험치 보존")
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
	check(old.xp == {"farming": 24, "logging": 15, "foraging": 9, "installation": 24}, "옛 기록의 환산과 기존 레벨 하한")
	check(old.learned.has("recipe_felling_axe") and old.unread_levels.is_empty() and events.is_empty(), "기존 농장의 해금 복원은 알림 없이 처리")
	var migrated := old.snapshot()
	check(not migrated.has("completed") and not migrated.has("unread_missions"), "이전 기본 미션 표식 정리")
	old.restore(migrated)
	check(old.snapshot() == migrated and events.is_empty(), "재접속 시 환산과 승급 중복 없음")
	legacy.levels.installation = 1
	old.restore(legacy)
	check(old.xp.installation == 8, "울타리는 기존 최고 기록만 반영하고 설치 작업 기록은 중복 제외")
	check(old.skills.logging.xp_thresholds == PackedInt32Array([0, 12, 40, 120, 300]), "벌목 누적 승급 기준")
	check(old.skills.foraging.xp_thresholds == PackedInt32Array([0, 10, 30, 100, 250]), "채집 누적 승급 기준")
	check(old.skills.logging.action_xp.split == 1, "장작 쪼개기는 한 번에 1점")
	var actions := {"farming": "till", "logging": "split", "foraging": "gather", "installation": "expand_fence"}
	for id: String in actions:
		var progress := Progress.new()
		var skill: Resource = progress.skills[id]
		var thresholds: PackedInt32Array = skill.xp_thresholds
		check(skill.level_cap == 5 and thresholds.size() == 5 and thresholds[0] == 0, "%s 레벨 범위" % id)
		var step: int = skill.action_xp[actions[id]]
		var notices := []
		progress.level_up.connect(func(category, rank): notices.append([category, rank]))
		for rank in range(2, 6):
			var remaining: int = thresholds[rank - 1] - progress.xp[id]
			progress.record_action(actions[id], "", "", int(remaining / step) - 1)
			check(progress.level(id) == rank - 1 and progress.xp[id] == thresholds[rank - 1] - step, "%s 승급 직전" % id)
			progress.record_action(actions[id])
			check(progress.level(id) == rank and notices.size() == rank - 1 and notices.back() == [id, rank], "%s Lv.%d 도달과 알림 한 번" % [id, rank])
			var saved := progress.snapshot()
			progress.restore(saved)
			check(progress.snapshot() == saved and notices.size() == rank - 1, "%s 승급 복원" % id)
		progress.record_action(actions[id])
		check(progress.xp[id] == thresholds[-1] and notices.size() == 4, "%s 최고 레벨 상한" % id)
		for invalid in [-1, thresholds[-1] + 1, 2.5, "3"]:
			var broken := progress.snapshot()
			broken[id + "_xp"] = invalid
			check(not progress.valid_records(broken), "%s 손상된 경험치 거절" % id)
	var logging := Progress.new()
	logging.record_action("chop", "young_tree", "axe", 3)
	check(logging.xp.logging == 12 and logging.level("logging") == 2 and logging.learned.has("recipe_felling_axe"), "나무 세 그루만 베도 승급하고 도끼 제작법 해금")
	var bag := preload("res://features/inventory/inventory.gd").new(preload("res://config/initial_inventory.tres"))
	var data := bag.snapshot()
	data.progression.erase("foraging_xp")
	data.progression.history["gather/twig/"] = 106
	check(bag.restore_snapshot(data) and bag.bag_size() == 36 and bag.progression.level("foraging") == 4, "이전 채집 기록으로 여러 단계 오르면 가방도 함께 확장")
	check(bag.restore_snapshot(bag.snapshot()) and bag.bag_size() == 36 and bag.progression.xp.foraging == 106, "확장된 가방과 잔여 경험치 유지")
	var previous := bag.snapshot()
	previous.progression.levels.logging = 2
	previous.progression.logging_xp = 10
	previous.progression.foraging_xp = 60
	check(bag.restore_snapshot(previous) and bag.progression.xp.logging == 12 and bag.progression.xp.foraging == 100, "조정 전 벌목 Lv.2와 채집 Lv.4의 새 최소 점수 보장")
	check(bag.bag_size() == 36 and bag.progression.learned.has("recipe_felling_axe") and bag.progression.unread_levels.is_empty(), "기존 가방과 도끼 제작법을 재알림 없이 유지")
	print("분야별 경험치 검증 %d개, 실패 %d개" % [checks, failed])
	quit(1 if failed else 0)
