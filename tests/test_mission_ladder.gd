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
	var progress := Progress.new()
	for id: String in progress.skills:
		var skill: Resource = progress.skills[id]
		check(skill.level_cap == 5, "%s 상한 Lv.5" % id)
		for level in range(2, 6):
			var list: Array = skill.missions.get(level, [])
			check(not list.is_empty() and list.size() <= 3, "%s Lv.%d 미션 1~3개" % [id, level])
			for mission: Dictionary in list:
				check(mission.has("action") and mission.has("label") and mission.has("id"), "%s 필수 항목" % mission.get("id", "?"))
		for level in range(2, 6):
			for mission: Dictionary in skill.missions[level]:
				_perform(progress, mission)
			check(progress.level(id) >= level, "%s Lv.%d 달성" % [id, level])
	print("미션 사다리 검증 %d개, 실패 %d개" % [checks, failed])
	quit(1 if failed else 0)

func _perform(progress: RefCounted, mission: Dictionary) -> void:
	var items: Array = mission.get("items", [])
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
