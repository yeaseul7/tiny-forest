extends "res://tests/test_orchard.gd"

func bushes() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for cell: Vector2i in field.sites:
		if field.sites[cell].id in field.Orchard.BUSHES:
			result.append(cell)
	return result

func run() -> void:
	var temp := FileAccess.create_temp(FileAccess.READ_WRITE, "tiny-forest-berries")
	var path := temp.get_path_absolute() + ".save"
	await open_game(path)
	inv.progression.restore({"levels": {"foraging": 5}})
	advance_to(0)
	field.update_orchard(grid, inv, player.occupied_cell())
	check(bushes().is_empty() and not inv.progression.learned.has("recipe_forage_basket"), "채집 6레벨 전")
	inv.progression.restore({"levels": {"foraging": 6}})
	inv.add_item("twig", 4)
	inv.add_item("vine", 2)
	check(inv.craft("recipe_forage_basket", 1) and inv.quantity("forage_basket") == 1, "채집 바구니 제작")
	var ids := ["wild_cherry", "black_raspberry", "wild_grape", "rosehip"]
	for i in 4:
		advance_to(i * 30)
		field.update_orchard(grid, inv, player.occupied_cell())
		var cells := bushes()
		check(cells.size() == 2, "자연 발생 " + ids[i])
		for cell in cells:
			check(field.target(grid, inv, cell) == ids[i], "제철 열매 " + ids[i])
			check(not grid.is_farmland(cell), "밭 침범 방지")
		if cells.is_empty():
			continue
		Fixture.stand_by(player, cells[0])
		player.stamina.current = 100
		tap(true)
		check(field.sites.has(cells[0]), "야생 덤불 회수 방지")
		tap()
		tap()
		check(inv.quantity(ids[i]) == 1, "하루 한 번 " + ids[i])
		var data: Dictionary = field.snapshot()
		check(field.restore(data, grid, inv.catalog), "저장 복원")
		field.update_orchard(grid, inv, player.occupied_cell())
		check(field.target(grid, inv, cells[0]).is_empty() and bushes().size() == 2, "재접속 중복 방지")
		advance_to(i * 30 + 1)
		check(field.target(grid, inv, cells[0]) == ids[i], "다음 날 재생")
		check(inv.sell({ids[i]: 1}), "판매 " + ids[i])
	advance_to(155)
	var c: Vector2i = grid.bed_rect.get_center()
	player.position = grid.cell_center(c)
	player.facing = Vector2i.RIGHT
	field.sites.clear()
	field.sites[c + Vector2i.LEFT] = field.Orchard.site_at("mulberry", 120)
	field.sites[c + Vector2i.RIGHT] = field.Orchard.site_at("black_raspberry", 150)
	field.sites[c + Vector2i.UP] = field.Orchard.site_at("peach_sapling", 120)
	field.sites[c + Vector2i.ONE] = field.Orchard.site_at("black_raspberry", 150)
	hold("forage_basket")
	game.field_view._process(0.25)
	check(game.field_view.prompt.text.contains("2"), "오디와 복분자만 안내")
	player.stamina.current = 3
	tap()
	check(inv.quantity("mulberry") == 0 and inv.quantity("black_raspberry") == 0, "기력 부족 시 보존")
	player.stamina.current = 100
	var fill: int = inv.store.room("wood")
	inv.add_item("wood", fill)
	tap()
	check(player.stamina.current == 100 and field.sites[c + Vector2i.LEFT].last == -1, "가방 부족 시 보존")
	inv.remove_item("wood", fill)
	var xp: int = inv.progression.xp.foraging
	tap()
	check(inv.quantity("mulberry") == 1 and inv.quantity("black_raspberry") == 1, "산과일 동시 채집")
	check(inv.progression.xp.foraging == xp + 4, "품목별 기존 채집 경험치")
	check(field.sites[c + Vector2i.UP].last == -1 and field.sites[c + Vector2i.ONE].last == -1, "재배 과수와 대각선 제외")
	check(player.get_node("HeldItem").visible, "바구니 휴대")
	DirAccess.remove_absolute(path)
	print("산과일 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
