extends SceneTree

const Icons := preload("res://features/ui/harvest_tool_icons.gd")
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
	var stock := preload("res://features/inventory/inventory.gd").new(preload("res://config/initial_inventory.tres"))
	check(stock.remove_item("hoe", 1), "미보유 아이콘 검증 전 기본 호미 제거")
	var crop: Resource = stock.catalog.spinach_seed.crop.duplicate()
	var icons := Icons.new()
	icons.theme = preload("res://assets/ui/farm_theme.tres")
	root.add_child(icons)
	var red := icons.get_theme_color("font_color", &"UnmetRequirement")
	for grade in 3:
		crop.min_harvest_grade = grade
		icons.set_crop(crop, stock)
		var expected: Array = [["hands"], ["hoe", "mattock"], ["mattock"]][grade]
		check(icons.get_child_count() == expected.size(), "수확 등급별 필요한 도구 수")
		for id: String in expected:
			check(icons.has_node(id), "필요한 수확 도구 · " + id)
			var icon: TextureRect = icons.get_node(NodePath(id))
			check(icon.texture == (Icons.HANDS if id == "hands" else stock.catalog[id].icon), "실제 PNG 에셋 연결 · " + id)
			check(icon.self_modulate == (Color.WHITE if id == "hands" else red), "미보유 도구만 붉은색 · " + id)
	crop.min_harvest_grade = 1
	stock.add_item("mattock")
	icons.set_crop(crop, stock)
	check(icons.get_node("hoe").self_modulate == red and icons.get_node("mattock").self_modulate == Color.WHITE, "대안 도구를 얻으면 그 도구의 색상만 복원")
	stock.add_item("hoe")
	icons.set_crop(crop, stock)
	check(icons.get_node("hoe").self_modulate == Color.WHITE, "호미 획득 후 아이콘 갱신")
	var before := stock.snapshot()
	icons.set_crop(crop, stock)
	check(stock.snapshot() == before, "아이콘 표시로 수량이나 선택 장비를 바꾸지 않는다")
	var tip := preload("res://features/inventory/item_tooltip.gd").new("시험 씨앗", stock.catalog.spinach_seed)
	var hands = tip.find_child("HarvestTools", true, false)
	check(hands != null and hands.has_node("hands"), "씨앗 툴팁도 맨손 PNG 사용")
	for label: Label in tip.find_children("*", "Label", true, false):
		check(label.text != "맨손 가능", "수확 도구 이름을 중복 텍스트로 표시하지 않는다")
	tip.free()
	icons.free()
	print("수확 도구 아이콘 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
