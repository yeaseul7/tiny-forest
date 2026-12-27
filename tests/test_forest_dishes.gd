extends "res://tests/test_camp_cooking.gd"

const DISHES := {
	"honey_strawberry_dessert": ["strawberry", "honey", 2, 4],
	"mixed_fruit_syrup": ["grape", "wild_grape", 7, 6],
	"chestnut_roast": ["sweet_potato", "chestnut", 2, 8],
	"mushroom_jeon": ["scallion", "shiitake", 3, 3],
	"honey_yuzu_tea": ["yuzu", "honey", 6, 4],
}

func run() -> void:
	root.size = Vector2i(704, 448)
	var game = await open_farm()
	game.set_process(false)
	Fixture.finish_first_greeting(game)
	var inv = game.inventory
	var ui = game.get_node("HUD/Cooking")
	var stamina = game.get_node("Farm/Player").stamina
	var cell := Vector2i(2, 3)
	var kitchen = game.grid.house.kitchen
	kitchen.campfires[cell] = 300.0
	game.grid.campfires[cell] = 300.0
	for id in DISHES:
		var spec: Array = DISHES[id]
		var food = inv.catalog[id]
		var primary: String = spec[0]
		var side: String = spec[1]
		check(food.materials() == {primary: 1, side: 1}, id + " 재료 구성")
		for levels in [[spec[2]-1, spec[3]], [spec[2], spec[3]-1]]:
			inv.progression.restore({"levels": {"farming": levels[0], "foraging": levels[1]}})
			check(not food.unlocked(inv), id + " 개별 숙련도 제한")
		inv.progression.restore({"levels": {"farming": spec[2], "foraging": spec[3]}})
		check(inv.add_item(primary), id + " 주재료")
		check(not kitchen.start_cooking(cell, id, inv) and inv.quantity(primary) == 1, id + " 부재료 부족 시 보존")
		check(inv.add_item(side) and game.grid.start_cooking(cell, id, inv), id + " 모닥불 조리")
		check(inv.quantity(primary) == 0 and inv.quantity(side) == 0, id + " 동시 소비")
		check(game.grid.take_meal(cell, inv, true) and inv.quantity(primary) == 1 and inv.quantity(side) == 1, id + " 취소 시 전량 반환")
		check(kitchen.start_cooking(cell, id, inv), id + " 주방 조리")
		kitchen.advance_campfires(1.0)
		var saved: Array = kitchen.meals[cell].snapshot()
		check(ui.Meal.valid(saved, inv.catalog), id + " 진행 중 저장")
		kitchen.meals[cell] = ui.Meal.restore(saved, inv.catalog)
		kitchen.advance_campfires(food.cook_seconds - 1.0)
		check(kitchen.take_meal(cell, inv, false) and inv.quantity(id) == 1, id + " 복원 후 완성")
		stamina.restore(0)
		check(inv.eat(id, stamina) and stamina.current == food.stamina_gain, id + " 섭취")
	inv.progression.restore({"levels": {"farming": 10, "foraging": 10}})
	inv.add_item("strawberry", 1, "strawberry")
	ui.open(cell, true)
	await press(ui.slots.honey_strawberry_dessert)
	check(ui.get_node("%Start").disabled and ui.get_node("%SideCount").text == "0 / 1", "부족한 들꿀 표시")
	ui.close()
	inv.add_item("honey")
	ui.open(cell, true)
	await press(ui.slots.honey_strawberry_dessert)
	await check_layout(game, ui)
	await press(ui.get_node("%Start"))
	check(kitchen.meals.has(cell) and inv.harvested_quantity("strawberry") == 0, "직접 수확 기록 보관")
	ui.open(cell, true)
	check(ui.get_node("%SideInput").visible, "조리 중 부재료 아이콘")
	inv.add_item("wood", inv.available("wood"))
	inv.remove_item("wood", 50)
	check(not kitchen.take_meal(cell, inv, true) and kitchen.meals.has(cell) and inv.quantity("honey") == 0 and inv.quantity("strawberry") == 0, "한 칸만 비어 있을 때 부분 반환 방지")
	inv.remove_item("wood", 50)
	check(kitchen.take_meal(cell, inv, true) and inv.harvested_quantity("strawberry") == 1 and inv.quantity("honey") == 1, "두 칸 확보 후 재료와 수확 기록 복원")
	ui.close()
	await Fixture.finish_scene(game)
	DirAccess.remove_absolute(path)
	print("연계 요리 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
