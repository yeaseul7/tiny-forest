extends "res://tests/test_orchard.gd"

const Autumn := preload("res://features/progression/autumn_forage.gd")
var locations := {}

func visit(pos: Vector2i) -> void:
	player.position = grid.cell_center(pos)
	game._follow_player()
	var stream = game.get_node("Farm/WorldStream")
	stream.update_focus(player.position, Vector2.ZERO)
	while not stream._queue.is_empty():
		stream._build_rows(stream._queue.front(), stream.chunk_size)

func face(pos: Vector2i) -> void:
	visit(pos + Vector2i.LEFT)
	Fixture.stand_by(player, pos, Vector2i.RIGHT)
	player.position = grid.cell_center(pos + Vector2i.LEFT)
	player.refresh_visual()
	game.field_view._process(0.25)

func locate() -> void:
	var view = game.get_node("Farm/FarmView")
	view.set_season("autumn")
	for y in range(9, grid.size.y, 16):
		for x in range(9, grid.size.x, 16):
			visit(Vector2i(x,y))
			for cell: Vector2i in grid.tree_feet:
				var id := Autumn.species(grid, cell)
				if not id.is_empty() and not locations.has(id) and grid.can_move(cell + Vector2i.LEFT * 2, cell + Vector2i.LEFT):
					locations[id] = cell
			if not locations.has(Autumn.LEAF):
				for dx in range(-7, 8):
					var pos := Vector2i(x + dx, y)
					if Autumn.find(grid, pos, field.day) == Autumn.LEAF and grid.can_move(pos + Vector2i.LEFT, pos):
						locations[Autumn.LEAF] = pos
						break
			if locations.size() == 5:
				return

func run() -> void:
	var tmp := FileAccess.create_temp(FileAccess.READ_WRITE, "autumn-forage")
	var path := tmp.get_path_absolute() + ".save"
	await open_game(path)
	player.set_physics_process(false)
	advance_to(60)
	locate()
	check(locations.size() == 5, "실제 숲에 수종 4종과 낙엽 더미 출현")
	if failures:
		quit(1)
		return
	inv.progression.restore({"levels":{"foraging":7}})
	face(locations.chestnut)
	check(field.target(grid, inv, locations.chestnut) != "chestnut" and not inv.progression.learned.has("recipe_rake"), "8레벨 미만 잠금")
	inv.progression.restore({"levels":{"foraging":8}})
	for id in ["chestnut", "ginkgo", "pine_cone", "walnut", "fallen_leaf"]:
		var cell: Vector2i = locations[id]
		inv.select_slot(9)
		face(cell)
		check(field.target(grid, inv, cell) == id, id + " 대상")
		var xp: int = inv.progression.xp.foraging
		if id == "walnut":
			tap()
			check(field.shaken.has(cell) and inv.quantity(id)==0 and inv.progression.xp.foraging==xp, "흔들기만으로 미지급")
			check(game._save_game(), "흔든 나무 저장")
			await open_game(path)
			player.set_physics_process(false)
			face(cell)
			check(field.shaken.has(cell) and game.field_view.sprites.has(cell), "호두 낙하 복원")
			var free: int = inv.available("wood")
			check(inv.add_item("wood", free), "가방 채우기")
			tap()
			check(field.shaken.has(cell) and not field.picked.has(cell) and inv.quantity(id) == 0, "가방이 가득 차도 떨어진 호두 유지")
			inv.remove_item("wood", free)
		elif id == Autumn.LEAF:
			tap()
			check(inv.quantity(id)==0 and not field.picked.has(cell), "갈퀴 없이 수집 불가")
			for material in Life.ITEMS.rake.materials:
				inv.add_item(material, Life.ITEMS.rake.materials[material])
			check(inv.craft("recipe_rake", 1), "갈퀴 제작")
			hold("rake")
			player.refresh_visual()
			check(player.get_node("HeldItem").animation == &"carry", "갈퀴 휴대")
		else:
			var view = game.get_node("Farm/FarmView")
			check(view.forest_trees[cell].texture == view.AUTUMN_TREES[id], id + " 수관 연결")
		tap()
		if id == Autumn.LEAF:
			player.refresh_visual()
			check(player.get_node("HeldItem").animation == &"pick" and inv.quantity("rake")==1, "갈퀴 동작과 보존")
		tap()
		check(inv.quantity(id)==1 and field.picked.has(cell), id + " 하루 한 번")
		check(inv.progression.xp.foraging == xp + (2 if id in ["chestnut","walnut"] else 1), id + " 점수")
	var before: int = inv.progression.xp.foraging
	check(inv.craft("recipe_pine_nut",1) and inv.quantity("pine_nut")==1 and inv.quantity("pine_cone")==0, "솔방울 분리")
	check(not inv.craft("recipe_pine_nut",1) and inv.progression.xp.foraging == before+2, "재료 없을 때 잣 중복 방지")
	var walnut: Vector2i = locations.walnut
	face(walnut)
	advance_to(61)
	check(field.shaken.is_empty() and not field.picked.has(walnut) and field.target(grid,inv,walnut)=="walnut", "다음 날 초기화")
	advance_to(90)
	check(field.target(grid,inv,walnut)!="walnut", "겨울 비활성")
	await Fixture.finish_scene(game)
	DirAccess.remove_absolute(path)
	print("가을 채집 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
