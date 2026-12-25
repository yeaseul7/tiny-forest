extends "res://tests/test_orchard.gd"

func run() -> void:
	var temp := FileAccess.create_temp(FileAccess.READ_WRITE, "tiny-forest-tools")
	var path := temp.get_path_absolute() + ".save"
	await open_game(path)
	inv.progression.restore({"levels": {"farming": 5}})
	for id in ["fruit_basket", "fruit_pole"]:
		check(not inv.progression.learned.has("recipe_" + id), id + " 잠금")
	inv.progression.restore({"levels": {"farming": 6}})
	inv.add_item("twig", 4)
	inv.add_item("vine", 3)
	inv.add_item("wood", 2)
	for id in ["fruit_basket", "fruit_pole"]:
		check(inv.craft("recipe_" + id, 1), id + " 제작")
		check(inv.quantity(id) == 1 and inv.catalog[id].max_stack(50) == 1, id + " 한 칸 한 개")
	var center: Vector2i = grid.bed_rect.get_center()
	player.position = grid.cell_center(center)
	player.facing = Vector2i.RIGHT
	advance_to(65)
	var directions := [Vector2i.UP, Vector2i.LEFT, Vector2i.DOWN, Vector2i.RIGHT]
	for direction: Vector2i in directions:
		field.sites[center + direction] = field.Orchard.site_at("apple_sapling" if direction.x else "persimmon_sapling", 0)
	field.sites[center + Vector2i.ONE] = field.Orchard.site_at("apple_sapling", 0)
	var far := center + Vector2i.RIGHT * 2
	field.sites[far] = field.Orchard.site_at("persimmon_sapling", 0)
	hold("fruit_basket")
	game.field_view._process(0.3)
	check(game.field_view.prompt.text.contains("4"), "네 그루 안내")
	var start: int = inv.progression.xp.farming
	player.stamina.current = 2
	tap()
	check(inv.quantity("apple") == 0 and inv.quantity("persimmon") == 0 and player.stamina.current == 2, "기력 부족 시 전체 보존")
	player.stamina.current = 100
	var fill: int = inv.store.room("wood")
	check(inv.add_item("wood", fill), "가방 채우기")
	tap()
	check(player.stamina.current == 100 and field.sites[center + Vector2i.UP].last == -1, "가방 부족 시 보존")
	inv.remove_item("wood", fill)
	var cost: float = player.stamina.work_cost("harvest", null, 1)
	tap()
	check(inv.quantity("apple") == 2 and inv.quantity("persimmon") == 2, "네 방향 혼합 수확")
	check(is_equal_approx(player.stamina.current, 100 - cost * 4) and inv.progression.xp.farming == start + 28, "나무별 기력과 경험치")
	check(field.sites[far].last == -1 and field.sites[center + Vector2i.ONE].last == -1, "원거리와 대각선 제외")
	hold("fruit_pole")
	advance_to(70)
	tap()
	check(inv.quantity("apple") == 3 and field.sites[far].last == -1, "가까운 과수 우선")
	tap()
	check(inv.quantity("persimmon") == 3 and field.sites[far].last == 70, "정면 두 칸")
	var third := far + Vector2i.RIGHT
	field.sites[third] = field.Orchard.site_at("apple_sapling", 0)
	tap()
	check(field.sites[third].last == -1, "세 칸 제외")
	for id in ["fruit_basket", "fruit_pole"]:
		hold(id)
		for direction: Vector2i in directions:
			player.facing = direction
			player.refresh_visual()
			var held := player.get_node("HeldItem") as AnimatedSprite2D
			check(held.visible and held.sprite_frames == inv.catalog[id].sprite_frames, id + " 방향별 휴대")
	DirAccess.remove_absolute(path)
	print("과수 도구 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
