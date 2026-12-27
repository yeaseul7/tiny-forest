extends "res://tests/test_orchard.gd"

const Care := preload("res://features/progression/forest_care.gd")

func run() -> void:
	var tmp := FileAccess.create_temp(FileAccess.READ_WRITE, "forest-care")
	var path := tmp.get_path_absolute() + ".save"
	await open_game(path)
	player.set_physics_process(false)
	var pos := free_cell(true)
	hold("oak_sapling")
	Fixture.stand_by(player, pos)
	tap()
	check(not field.sites.has(pos) and inv.quantity("oak_sapling") == 1, "해금 전 식재 차단")
	inv.progression.restore({"levels": {"foraging": 10}})
	var year := 0
	for id in Care.NUTS:
		advance_to(year + 118)
		put(id, pos)
		check(Care.state(field, grid, pos) == "sprout", "발아")
		advance_to(year + 120)
		check(Care.state(field, grid, pos) == "young", "해를 넘긴 유목")
		advance_to(year + 123)
		check(Care.state(field, grid, pos) == "spring", "성목")
		advance_to(year + 180)
		tap()
		tap()
		check(inv.quantity(Care.NUTS[id]) == 1, id + " 가을 하루 한 번")
		advance_to(year + 181)
		tap()
		check(inv.quantity(Care.NUTS[id]) == 2, "다음 날 재결실")
		tap(true)
		year += 120
	advance_to(480)
	put("berry_grove", pos)
	for season in 4:
		advance_to(481 + season * 30)
		tap()
		check(inv.quantity(field.Orchard.BUSHES[season]) == 1, "제철 산과일")
	game._save_game()
	await open_game(path)
	player.set_physics_process(false)
	check(field.sites.has(pos) and Care.state(field, grid, pos) == "picked", "채집한 군락 복원")
	Fixture.stand_by(player, pos)
	tap(true)
	advance_to(630)
	put("eco_pond", pos)
	check(field.blocks(pos), "연못 이동 제한")
	tap()
	check(game.field_view.observing == "dragonfly", "여름 잠자리")
	game.field_view.release()
	tap(true)
	put("nectar_garden", pos)
	tap()
	check(game.field_view.observing == "butterfly", "나비 관찰")
	game.field_view.release()
	check(field.nearest_flowers(pos + Vector2i.RIGHT) == pos, "벌통 밀원")
	tap(true)
	put("mushroom_patch", pos)
	advance_to(633)
	grid.raining = false
	field.wet_day = -2
	# 군락 주위만 통제해 흙의 습도와 그늘을 독립적으로 검증한다.
	var tree := pos + Vector2i.RIGHT
	var pond := pos + Vector2i.DOWN
	field.sites[tree] = {"id": "oak_sapling", "planted": 620}
	check(Care.state(field, grid, pos) == "dry", "습도 부족")
	field.sites[pond] = {"id": "eco_pond"}
	check(Care.state(field, grid, pos) == "ready", "연못과 그늘")
	tap()
	check(inv.quantity("shiitake") == 1, "표고 채취")
	advance_to(634)
	check(Care.state(field, grid, pos) == "buds", "버섯 어린 상태")
	advance_to(635)
	check(Care.state(field, grid, pos) == "ready", "이틀 뒤 재발생")
	field.sites.erase(tree)
	field.sites.erase(pond)
	var saved: Dictionary = field.snapshot()
	saved.sites[pos].planted = 999
	check(not field.restore(saved, grid, inv.catalog), "미래 식재일 거절")
	await Fixture.finish_scene(game)
	DirAccess.remove_absolute(path)
	print("숲 가꾸기 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
