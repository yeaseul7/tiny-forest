extends SceneTree

const RULES := preload("res://config/art/undergrowth_rules.tres")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, note: String) -> void:
	if not ok:
		failures += 1
		push_error(note)

func run() -> void:
	var game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.get_node("Farm/Player").set_physics_process(false)
	var view = game.get_node("Farm/FarmView")
	var stream = game.get_node("Farm/WorldStream")
	var grid = game.grid
	var counts := {}
	for season: String in ["spring", "summer", "autumn", "winter"]:
		var kinds := {}
		var visible_count := 0
		for y in 48:
			for x in 48:
				var pos := Vector2i(x, y)
				var patch: float = grid.woodland_noise.get_noise_2d(x * 1.8, y * 1.8)
				var index := RULES.choose(pos, 73, season, patch, x < 12, y < 12)
				if index >= 0:
					visible_count += 1
					kinds[index] = true
		counts[season] = visible_count
		check(visible_count < 48 * 48 and kinds.size() >= 25, season + "에 빈 곳과 다양한 원화가 모두 있다")
		check(not kinds.has(11), "뿌리는 실제 나무 밑에만 배치한다")
		check(season != "summer" or not kinds.has(19), "여름 물가 전용 수초를 일반 초지에서 제외한다")
	check(counts.summer > counts.spring and counts.spring > counts.autumn and counts.autumn > counts.winter, "같은 후보에서 여름은 무성하고 겨울은 성기다")
	print("2,304개 동일 후보에서 계절별 표시 수 ", counts)
	for chunk in stream.chunks.values():
		check(not chunk.details.collision_enabled and not chunk.details.navigation_enabled, "숲 장식은 이동·충돌 대상이 아니다")
	for tree in view._trees.values():
		check(tree.get_node("RootCover").texture == view.art.undergrowth, "뿌리는 실제 밑동의 계절 시트다")
	var candidate: Sprite2D
	for sprite: Sprite2D in view.ground_details.get_children():
		if sprite.visible:
			candidate = sprite
			break
	check(candidate != null, "검증할 농장 초지가 있다")
	if candidate != null:
		var site: Vector2i = grid.cell_at(candidate.position)
		var original := candidate.region_rect
		var forage = game.get_node("Farm/Forage")
		forage._place(site + Vector2i.RIGHT, game.inventory.catalog.twig)
		await process_frame
		await process_frame
		check(not candidate.visible, "인접 칸에 채집물이 생기면 장식 숨김")
		check(grid.gather(site + Vector2i.RIGHT, game.inventory), "장식 옆의 가지를 정상 채집한다")
		for i in 3:
			await process_frame
		check(candidate.visible and candidate.region_rect == original, "회수 후 동일한 장식이 제자리에 돌아온다")
		check(not grid.forage.has(site) and not grid.has_ground_object(site), "장식 자체는 모델 점유물이 아니다")
	game.free()
	print("계절 자연 장식 실패 ", failures)
	quit(int(failures > 0))
