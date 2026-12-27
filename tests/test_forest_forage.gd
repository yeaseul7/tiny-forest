extends "res://tests/test_autumn_forage.gd"

const Forest := preload("res://features/progression/forest_forage.gd")
const POINTS := {"deodeok": 3, "balloon_flower_root": 3, "solomons_seal": 3, "kudzu_root": 1, "reishi": 5, "wood_ear": 1}

func locate_forest() -> void:
	for y in range(10, grid.size.y, 16):
		for x in range(10, grid.size.x, 16):
			visit(Vector2i(x, y))
			for dx in range(-7, 8):
				for dy in range(-7, 8):
					var pos := Vector2i(x + dx, y + dy)
					var id: String = field.wild_at(grid, pos, 9, true)
					if id not in POINTS or not grid.can_move(pos + Vector2i.LEFT, pos):
						continue
					var key := id if Forest.mature(id, pos, field.day) else id + "_bud"
					if not locations.has(key):
						locations[key] = pos
					if locations.size() == 8:
						return

func run() -> void:
	var tmp := FileAccess.create_temp(FileAccess.READ_WRITE, "forest-forage")
	var path := tmp.get_path_absolute() + ".save"
	await open_game(path)
	player.set_physics_process(false)
	advance_to(2)
	locate_forest()
	check(locations.size() == 8, "숲에서 채집물 여섯 종과 어린 버섯 두 종 확인")
	if failures:
		quit(1)
		return
	inv.select_slot(9)
	inv.progression.restore({"levels":{"foraging":8}})
	for id in POINTS:
		face(locations[id])
		check(field.target(grid, inv, locations[id]) != id and not game.field_view.sprites.has(locations[id]), id + " 8단계 숨김")
	inv.progression.restore({"levels":{"foraging":9}})
	for id in Forest.FUNGI:
		var bud: Vector2i = locations[id + "_bud"]
		face(bud)
		tap()
		check(game.field_view.sprites[bud].texture == Forest.BUDS[id] and not field.picked.has(bud), id + " 발생 단계 보호")
	for id in POINTS:
		var cell: Vector2i = locations[id]
		face(cell)
		check(field.target(grid, inv, cell) == id and game.field_view.sprites[cell].texture == Forest.PLANTS[id], id + " 성숙 대상과 표시 일치")
		var xp: int = inv.progression.xp.foraging
		inv.select_slot(9)
		if id in Forest.ROOTS:
			tap()
			check(not field.picked.has(cell) and inv.progression.xp.foraging == xp, id + " 맨손 채집 차단")
			hold(Forest.SPADE)
			player.refresh_visual()
			check(player.get_node("HeldItem").animation == &"carry", "삽 휴대")
		if id == "deodeok":
			var free: int = inv.available("wood")
			inv.add_item("wood", free)
			tap()
			check(not field.picked.has(cell) and inv.progression.xp.foraging == xp, "빈칸 부족 시 채집 보류")
			inv.remove_item("wood", free)
		tap()
		if id in Forest.ROOTS:
			player.refresh_visual()
			check(player.get_node("HeldItem").animation == &"pick" and inv.quantity(Forest.SPADE) == 1, "삽 작업 후 보존")
		tap()
		game.field_view._process(0.25)
		check(inv.quantity(id) == 1 and inv.progression.xp.foraging == xp + POINTS[id], id + " 한 번만 획득")
		check(game.field_view.sprites[cell].texture == (Forest.DUG if id in Forest.ROOTS else Forest.CUT), id + " 채집 흔적")
	check(game._save_game(), "채집 상태 저장")
	await open_game(path)
	player.set_physics_process(false)
	for id in POINTS:
		face(locations[id])
		check(inv.quantity(id) == 1 and field.picked.has(locations[id]) and field.target(grid, inv, locations[id]).is_empty(), id + " 재접속 중복 방지")
	advance_to(3)
	for id in Forest.FUNGI:
		var bud: Vector2i = locations[id + "_bud"]
		face(bud)
		check(field.target(grid, inv, bud) == id, id + " 다음 날 성숙")
	await Fixture.finish_scene(game)
	DirAccess.remove_absolute(path)
	print("숲 약초와 버섯 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
