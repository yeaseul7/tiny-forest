extends "res://tests/test_orchard.gd"

func run() -> void:
	var tmp := FileAccess.create_temp(FileAccess.READ_WRITE, "orchard-care")
	var path := tmp.get_path_absolute() + ".save"
	await open_game(path)
	player.set_physics_process(false)
	inv.progression.restore({"levels": {"farming": 9, "foraging": 8}})
	var bin := free_cell(true)
	put("large_composter", bin)
	hold("fallen_leaf", 2)
	tap()
	check(not field.sites[bin].has("compost") and inv.quantity("fallen_leaf") == 2, "낙엽 부족 시 보존")
	inv.add_item("fallen_leaf")
	inv.add_item("weed", 3)
	tap()
	check(field.sites[bin].get("leaf_mold", false) and inv.quantity("fallen_leaf") == 0 and inv.quantity("weed") == 3, "낙엽만 투입")
	tap(true)
	clock.played_seconds += 59
	tap()
	check(field.sites.has(bin) and inv.quantity("leaf_mold") == 0, "숙성 중 회수·수령 방지")
	check(game._save_game(), "부엽토 숙성 저장")
	await open_game(path)
	player.set_physics_process(false)
	Fixture.stand_by(player, bin)
	clock.played_seconds += 2
	var full: int = inv.available("wood")
	inv.add_item("wood", full)
	tap()
	check(field.sites[bin].get("compost") == 1 and inv.quantity("leaf_mold") == 0, "가방 부족 시 완성품 보존")
	inv.remove_item("wood", full)
	tap()
	check(inv.quantity("leaf_mold") == 1 and not field.sites[bin].has("leaf_mold"), "복원 후 한 번 수령")
	var bad: Dictionary = field.snapshot()
	bad.sites[bin].leaf_mold = true
	check(not field.restore(bad, grid, inv.catalog), "빈 통의 부엽토 표시 거절")
	var cell: Vector2i = grid.bed_rect.get_center()
	Fixture.stand_by(player, cell)
	hold("leaf_mold")
	var work = player.get_node("Tilling")
	check(grid.till(cell) and work.try_start() and work.active_action == "fertilize", "부엽토 사용")
	work.cancel()
	check(not grid.is_fertilized(cell) and inv.quantity("leaf_mold") == 1, "취소 시 보존")
	work.try_start()
	work.advance(2.0)
	check(grid.rare_chance_percent(cell) == 20 and inv.quantity("leaf_mold") == 0, "희귀 확률 20%")
	grid.weed_rules.chance_percent = 0
	grid.events.draw = func(): return 100
	grid.plant(cell, "spinach_seed")
	grid.water(cell)
	grid.advance_growth(grid.current_growth_seconds(cell) * 0.85 - 0.1)
	check(not grid.can_harvest(cell), "단축 시간 직전")
	grid.advance_growth(0.2)
	check(grid.can_harvest(cell), "성장 시간 15% 단축")
	advance_to(65)
	var tree := bin + Vector2i.RIGHT * 4
	var hive := tree + Vector2i.RIGHT * 3
	field.sites[tree] = field.Orchard.site_at("apple_sapling", 0)
	var box := {"id": "hive", "last": 65, "stock": [], "lit": false, "next": 0.0}
	field.sites[hive + Vector2i.DOWN] = box
	check(not field.hive_reaches(tree), "반경 밖 제외")
	field.sites[hive] = box
	check(field.hive_reaches(tree), "세 칸 경계 포함")
	var fine := 0
	for seed_value in 2000:
		if field.fruit_output(tree, seed_value) == "premium_apple":
			fine += 1
	check(fine > 500 and fine < 700 and field.PREMIUM_PERCENT == 30, "특품 30% 분포")
	for id in ["peach", "plum", "apple", "persimmon", "yuzu"]:
		field.sites[tree] = field.Orchard.site_at(id + "_sapling", 0)
		for planted in 50:
			field.sites[tree].planted = planted
			if field.fruit_output(tree, grid.world_seed) == "premium_" + id:
				break
		check(field.fruit_output(tree, grid.world_seed) == "premium_" + id, id + " 특품")
		check(inv.catalog["premium_" + id].sell_price == 45, id + " 판매가")
		if id == "apple":
			var second := tree + Vector2i.UP
			field.sites[second] = box
			check(field.fruit_output(tree, grid.world_seed) == "premium_apple", "벌통 중첩 시 동일 판정")
			field.sites.erase(second)
			var snapshot: Dictionary = field.snapshot()
			check(field.restore(snapshot, grid, inv.catalog) and field.fruit_output(tree, grid.world_seed) == "premium_apple", "저장 복원 후 동일 판정")
			Fixture.stand_by(player, tree)
			full = inv.available("wood")
			inv.add_item("wood", full)
			tap()
			check(field.sites[tree].last == -1 and field.fruit_output(tree, grid.world_seed) == "premium_apple", "수확 실패 시 같은 품질")
			inv.remove_item("wood", full)
			tap()
			check(inv.quantity("premium_apple") == 1 and inv.sale_quote({"premium_apple":1}) == 45, "특품 획득·판매 견적")
	field.sites[tree] = field.Orchard.site_at("mulberry", 0)
	check(not field.hive_reaches(tree) and field.fruit_output(tree, grid.world_seed) == "mulberry", "야생 오디 제외")
	for source in ["premium_apple", "premium_plum", "premium_persimmon"]:
		var device: String = {"premium_apple": "juice_press", "premium_plum": "plum_jar", "premium_persimmon": "persimmon_rack"}[source]
		var site := {"id": device}
		hold(source)
		field._process_food(site, inv)
		check(site.get("ingredient") == source and field.Preserves.valid(site, field.day), source + " 직접 선택한 특품 가공")
	var center := tree
	player.position = grid.cell_center(center)
	for step in [Vector2i.LEFT, Vector2i.RIGHT]:
		field.sites[center + step] = field.Orchard.site_at("apple_sapling", 0)
	# 오른쪽 사과만 벌통 범위에 있다.
	for planted in 50:
		field.sites[center + Vector2i.RIGHT].planted = planted
		if field.fruit_output(center + Vector2i.RIGHT, grid.world_seed) == "premium_apple":
			break
	hold("fruit_basket")
	tap()
	check(inv.quantity("premium_apple") == 1 and inv.quantity("apple") == 1, "바구니 일반·특품 동시 수확")
	var gold: int = inv.money
	check(inv.sell({"premium_apple": 1}) and inv.money == gold + 45, "특품 판매")
	await Fixture.finish_scene(game)
	DirAccess.remove_absolute(path)
	print("부엽토·벌통 품질 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
