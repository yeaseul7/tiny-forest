extends "res://tests/test_life_field.gd"

func advance(days: int) -> void:
	clock.played_seconds += days * clock.DAY_SECONDS
	field.refresh_day(grid, clock.elapsed_days, inv)
	game.field_view._process(0.25)

func run() -> void:
	var tmp := FileAccess.create_temp(FileAccess.READ_WRITE, "preserves")
	var path := tmp.get_path_absolute() + ".save"
	await open_game(path)
	player.set_physics_process(false)
	inv.progression.restore({"levels":{"farming":8}})
	var spot := free_cell(true)
	for recipe in [
		["kimchi_stand", "young_radish", "young_radish_kimchi", 2, 6],
		["kimchi_stand", "autumn_radish", "kkakdugi", 2, 6],
		["pickle_tub", "cucumber", "pickled_cucumber", 2, 4],
		["juice_press", "apple", "apple_juice", 1, 4],
		["juice_press", "grape", "grape_juice", 1, 4],
		["persimmon_rack", "persimmon", "dried_persimmon", 3, 4],
		["plum_jar", "plum", "plum_syrup", 3, 6],
	]:
		var id: String = recipe[0]
		var source: String = recipe[1]
		var output: String = recipe[2]
		put(id, spot)
		hold("twig")
		tap()
		check(not field.sites[spot].has("ingredient") and inv.quantity("twig") == 1, "다른 재료 거절")
		var before: int = inv.progression.xp.farming
		hold(source, 2)
		tap()
		tap()
		tap(true)
		check(inv.quantity(source) == 1 and field.sites[spot].get("ingredient") == source, id + " 한 번 투입, 회수 차단")
		check_art(spot, id + "_full")
		if source == "young_radish":
			check(game._save_game(), "가공 중 저장")
			await open_game(path)
			player.set_physics_process(false)
			Fixture.stand_by(player, spot)
			check(field.sites[spot].ingredient == source, "재료 복원")
		advance(recipe[3] - 1)
		check(not field.sites[spot].finished and inv.progression.xp.farming == before, "완성 전 보상 없음")
		advance(1)
		check_art(spot, id + "_ready")
		check(field.sites[spot].finished and inv.progression.xp.farming == before + recipe[4], output + " 완성 점수")
		if source == "young_radish":
			check(game._save_game(), "완성 후 저장")
			await open_game(path)
			player.set_physics_process(false)
			Fixture.stand_by(player, spot)
			var amount: int = inv.available("wood")
			check(inv.add_item("wood", amount), "가방 채우기")
			tap()
			check(field.sites[spot].finished and inv.quantity(output) == 0, "가방이 가득 차도 보존")
			inv.remove_item("wood", amount)
		advance(1)
		tap(true)
		check(field.sites.has(spot) and inv.progression.xp.farming == before + recipe[4], "수령 전 회수와 점수 중복 방지")
		inv.select_slot(9)
		tap()
		tap()
		check(inv.quantity(output) == 1 and not field.sites[spot].has("ingredient"), output + " 한 번 수령")
		check(inv.sale_quote({output:1}) >= inv.catalog[source].sell_price + 15 * recipe[3] and inv.sell({output:1}), output + " 판매")
		tap(true)
		check(not field.sites.has(spot) and inv.quantity(id) == 1, "빈 시설 회수")
	await Fixture.finish_scene(game)
	DirAccess.remove_absolute(path)
	print("저장·발효 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
