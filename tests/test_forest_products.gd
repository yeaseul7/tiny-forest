extends "res://tests/test_life_field.gd"

const PRODUCTS := {
	"solomons_seal_tea": 20, "balloon_flower_syrup": 25,
	"grilled_deodeok": 30, "mushroom_hotpot": 40, "mountain_herb_pack": 0,
}

func run() -> void:
	var tmp := FileAccess.create_temp(FileAccess.READ_WRITE, "herb-products")
	var path := tmp.get_path_absolute() + ".save"
	await open_game(path)
	player.set_physics_process(false)
	inv.progression.restore({"levels": {"foraging": 8}})
	for id in PRODUCTS:
		check(not inv.progression.learned.has("recipe_" + id), id + " 8단계 잠금")
	inv.progression.restore({"levels": {"foraging": 9}})
	for id in PRODUCTS:
		var recipe: String = "recipe_" + id
		var inputs: Dictionary = Life.ITEMS[id].materials
		check(inv.progression.learned.has(recipe) and inv.mastery_reward_ids("foraging", 9).count(id) == 1, id + " 해금")
		for material in inputs:
			check(inv.add_item(material, inputs[material]), material + " 준비")
		check(not inv.craft(recipe, 2) and inv.quantity(id) == 0, id + " 수량 부족")
		for material in inputs:
			check(inv.quantity(material) == inputs[material], material + " 실패 시 보존")
		check(inv.craft(recipe, 1) and inv.quantity(id) == 1, id + " 제작")
		for material in inputs:
			check(inv.quantity(material) == 0, material + " 정량 소비")
	check(game._save_game(), "채집 가공품 저장")
	await open_game(path)
	player.set_physics_process(false)
	for id in PRODUCTS:
		check(inv.quantity(id) == 1 and inv.progression.learned.has("recipe_" + id), id + " 복원")
		player.stamina.restore()
		check(not inv.eat(id, player.stamina) and inv.quantity(id) == 1, id + " 최대 기력 보존")
		player.stamina.restore(20)
		if PRODUCTS[id] > 0:
			check(inv.eat(id, player.stamina) and player.stamina.current == 20 + PRODUCTS[id] and inv.quantity(id) == 0, id + " 회복")
		else:
			var money: int = inv.money
			check(not inv.eat(id, player.stamina), "꾸러미 섭취 금지")
			check(inv.sell({id: 1}) and inv.money == money + 55 and inv.quantity(id) == 0, "꾸러미 판매")
	await Fixture.finish_scene(game)
	DirAccess.remove_absolute(path)
	print("숲 가공품 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
