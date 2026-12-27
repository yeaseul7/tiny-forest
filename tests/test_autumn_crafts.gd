extends "res://tests/test_life_field.gd"

func run() -> void:
	var tmp := FileAccess.create_temp(FileAccess.READ_WRITE, "autumn-crafts")
	var path := tmp.get_path_absolute() + ".save"
	await open_game(path)
	player.set_physics_process(false)
	inv.progression.restore({"levels": {"foraging": 8}})
	var placed := {}
	var cell: Vector2i = grid.bed_rect.get_center()
	for id in ["roasted_chestnut", "walnut_pastry", "pine_nut_porridge", "leaf_compost", "pine_cone_ornament", "autumn_leaf_pile"]:
		var entry: Dictionary = Life.ITEMS[id]
		for ingredient in entry.materials:
			check(inv.add_item(ingredient, entry.materials[ingredient]), ingredient + " 준비")
		check(inv.craft("recipe_" + id, 1) and inv.quantity(id) == 1, id + " 제작")
		check(not inv.craft("recipe_" + id, 1), id + " 재료 중복 소비 방지")
		match entry.kind:
			"food":
				player.stamina.restore()
				check(not inv.eat(id, player.stamina) and inv.quantity(id) == 1, id + " 최대 기력에서 보존")
				player.stamina.restore(30)
				check(inv.eat(id, player.stamina) and player.stamina.current == 30 + entry.stamina and inv.quantity(id) == 0, id + " 섭취")
			"fertilizer":
				Fixture.stand_by(player, cell)
				hold(id)
				var work = player.get_node("Tilling")
				check(grid.till(cell) and work.try_start() and work.active_action == "fertilize", "퇴비 사용")
				work.cancel()
				check(not grid.is_fertilized(cell) and inv.quantity(id) == 1, "퇴비 취소")
				check(work.try_start(), "퇴비 다시 사용")
				work.advance(2.0)
				check(grid.rare_chance_percent(cell) == 15 and inv.quantity(id) == 0, "하급 퇴비 적용")
			"field":
				var pos := free_cell(true)
				placed[id] = pos
				put(id, pos)
				check(field.blocks(pos) == (id == "pine_cone_ornament"), id + " 통행 여부")
	check(game._save_game(), "가공품 저장")
	await open_game(path)
	player.set_physics_process(false)
	check(grid.is_fertilized(cell) and grid.rare_chance_percent(cell) == 15, "퇴비 복원")
	for id in placed:
		var pos: Vector2i = placed[id]
		check(field.sites.get(pos, {}).get("id") == id, id + " 복원")
		Fixture.stand_by(player, pos)
		tap(true)
		check(not field.sites.has(pos) and inv.quantity(id) == 1, id + " 회수")
	await Fixture.finish_scene(game)
	DirAccess.remove_absolute(path)
	print("가을 가공 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
