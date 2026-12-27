extends "res://tests/test_night_forage.gd"

func run() -> void:
	var tmp := FileAccess.create_temp(FileAccess.READ_WRITE, "night-crafts")
	var path := tmp.get_path_absolute() + ".save"
	await open_game(path)
	player.set_physics_process(false)
	inv.progression.restore({"levels":{"foraging":7}})
	at_seconds(clock.EVENING_START - 1)
	var placed := {}
	for id in ["mushroom_lamp", "primrose_tea", "dew_vase", "observation_jar"]:
		var materials: Dictionary = Life.ITEMS[id].materials
		for ingredient in materials:
			check(inv.add_item(ingredient, materials[ingredient]), ingredient + " 준비")
		check(inv.craft("recipe_" + id, 1) and inv.quantity(id) == 1, id + " 제작")
		if id == "primrose_tea":
			player.stamina.restore()
			check(not inv.eat(id, player.stamina) and inv.quantity(id) == 1, "기력 최대일 때 보존")
			player.stamina.restore(60)
			check(inv.eat(id, player.stamina) and player.stamina.current == 75 and inv.quantity(id) == 0, "차 한 잔으로 15 회복")
			continue
		var pos := free_cell(true)
		placed[id] = pos
		put(id, pos)
	var view = game.field_view
	var lamp = view.sprites[placed.mushroom_lamp].get_node("Glow")
	var jar: Vector2i = placed.observation_jar
	var fly := Vector3i(jar.x, jar.y, 8)
	check(not lamp.visible and not view.sprites.has(fly), "낮에는 소등하고 관찰병이 비어 있음")
	at_seconds(clock.EVENING_START)
	check(lamp.visible and not view.sprites.has(fly), "저녁 점등")
	at_seconds(clock.NIGHT_START)
	check(view.sprites.has(fly) and view._insect(jar) == "firefly", "여름밤 관찰병에 반딧불이 방문")
	tap()
	view._process(0.25)
	check(view.observing == "firefly" and not view.sprites.has(fly), "관찰 중 중복 표시 방지")
	tap()
	check(view.observing.is_empty() and inv.progression.history.count("observe", "firefly") == 1, "방생과 도감 기록")
	check(game._save_game(), "설치 저장")
	await open_game(path)
	player.set_physics_process(false)
	clock.played_seconds = 60 * clock.DAY_SECONDS + clock.NIGHT_START
	game.field_view._process(0.25)
	check(not game.field_view.sprites.has(fly) and game.field_view._insect(jar).is_empty(), "가을에는 방문하지 않음")
	for id in placed:
		var pos: Vector2i = placed[id]
		check(field.sites.get(pos, {}).get("id") == id, id + " 복원")
		Fixture.stand_by(player, pos)
		tap(true)
		check(not field.sites.has(pos) and inv.quantity(id) == 1, id + " 회수")
	await Fixture.finish_scene(game)
	DirAccess.remove_absolute(path)
	print("야간 가공 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
