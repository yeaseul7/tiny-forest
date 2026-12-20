extends SceneTree

const Progress := preload("res://features/progression/progression.gd")
var failed := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

# 모든 분야가 Lv.5까지 이어지고, 각 미션을 기록된 행동만으로 달성해 순서대로 승급하는지 확인한다.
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
	var progress := Progress.new()
	for id: String in progress.skills:
		var skill: Resource = progress.skills[id]
		check(skill.level_cap == 5, "%s 상한 Lv.5" % id)
		if id == "farming":
			check(skill.missions.is_empty(), "농사 기본 미션 없음")
			for rank in range(2, 6):
				var remaining: int = skill.xp_thresholds[rank - 1] - progress.farming_xp
				progress.record_action("water", "spinach", "planted", remaining - 1)
				check(progress.level(id) == rank - 1, "다음 농사 레벨 직전")
				progress.record_action("till")
				check(progress.level(id) == rank, "농사 경험치로 Lv.%d 도달" % rank)
			progress.record_action("harvest")
			check(progress.farming_xp == skill.xp_thresholds[-1], "최고 레벨에서 경험치 상한 유지")
			continue
		for level in range(2, 6):
			var list: Array = skill.missions.get(level, [])
			check(list.size() == 5 if id == "logging" and level == 2 else (not list.is_empty() and list.size() <= 3), "%s Lv.%d 미션 수" % [id, level])
			for mission: Dictionary in list:
				check(mission.has("action") and mission.has("label") and mission.has("id"), "%s 필수 항목" % mission.get("id", "?"))
		for level in range(2, 6):
			for mission: Dictionary in skill.missions[level]:
				_perform(progress, mission)
			check(progress.level(id) >= level, "%s Lv.%d 달성" % [id, level])
	print("미션 사다리 검증 %d개, 실패 %d개" % [checks, failed])
	quit(1 if failed else 0)

func _perform(progress: RefCounted, mission: Dictionary) -> void:
	if mission.has("required_recipe"):
		progress.learn_recipe(mission.required_recipe)
	var items: Array = mission.get("items", [])
	if mission.get("requires_craft", false):
		progress.record_action("craft", items[0])
	var goal: int = mission.get("goal", 1)
	var detail: String = mission.get("detail", "")
	if mission.get("distinct", false):
		for i in goal:
			progress.record_action(mission.action, items[i] if i < items.size() else "crop_%d" % i, detail)
		return
	var item: String = items[0] if not items.is_empty() else ""
	if mission.action == "craft":
		var materials := {}
		if detail == "gathered":
			progress.record_action("gather", "twig", "", goal)
			materials = {"twig": 1}
		progress.record_action("craft", item, "", goal, materials, goal)
	else:
		if mission.action == "sell" and detail == "gathered":
			item = "twig"
			progress.record_action("gather", item, "", goal)
		progress.record_action(mission.action, item, detail, goal)
