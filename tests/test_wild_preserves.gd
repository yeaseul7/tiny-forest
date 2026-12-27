extends "res://tests/test_camp_cooking.gd"

const RECIPES := {
	"raspberry_jam": ["wild_raspberry", 10, 20],
	"mulberry_jam": ["mulberry", 10, 20],
	"black_raspberry_syrup": ["black_raspberry", 12, 24],
	"wild_grape_syrup": ["wild_grape", 12, 24],
	"wild_berry_tea": ["rosehip", 6, 15],
}

func run() -> void:
	root.size = Vector2i(704, 448)
	capture = "--capture" in OS.get_cmdline_user_args()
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
	inv.progression.restore({"levels": {"foraging": 5}})
	for id in RECIPES:
		inv.add_item(RECIPES[id][0])
		check(not kitchen.start_cooking(cell, id, inv), id + " 해금 전 조리 차단")
	ui.open(cell, true)
	for id in RECIPES:
		check(not ui.slots[id].visible, id + " 해금 전 숨김")
	ui.close()
	inv.progression.restore({"levels": {"foraging": 6}})
	ui.open(cell, true)
	await process_frame
	await process_frame
	for id in RECIPES:
		check(ui.slots[id].is_visible_in_tree(), id + " 주방 표시")
	await press(ui.slots.black_raspberry_syrup)
	check(ui.selected.id == "black_raspberry_syrup", "복분자청 마우스 선택")
	await shot(game, "preserves")
	if "--languages" in OS.get_cmdline_user_args():
		await check_layout(game, ui)
	key(KEY_RIGHT)
	await process_frame
	await process_frame
	check(ui.slots.wild_grape_syrup.has_focus(), "키보드로 다음 조리법 이동")
	for id in RECIPES:
		check(inv.catalog[id] in inv.cooking_unlocks(6), id + " 숙련도 보상")
		check(ui.get_node("%Slots").get_global_rect().encloses(ui.slots[id].get_global_rect()), id + " 한 화면에 표시")
	ui.close()
	for id in RECIPES:
		var fruit: String = RECIPES[id][0]
		check(game.grid.start_cooking(cell, id, inv) and inv.quantity(fruit) == 0, id + " 모닥불 재료 사용")
		check(game.grid.take_meal(cell, inv, true) and inv.quantity(fruit) == 1, id + " 취소 반환")
		check(kitchen.start_cooking(cell, id, inv), id + " 주방 조리")
		kitchen.advance_campfires(1.0)
		var saved: Array = kitchen.meals[cell].snapshot()
		check(ui.Meal.valid(saved, inv.catalog), id + " 저장")
		kitchen.meals[cell] = ui.Meal.restore(saved, inv.catalog)
		kitchen.advance_campfires(RECIPES[id][1] - 1.0)
		check(kitchen.take_meal(cell, inv, false) and inv.quantity(id) == 1, id + " 완성")
		stamina.restore(0)
		check(inv.eat(id, stamina) and stamina.current == RECIPES[id][2], id + " 기력 회복")
		check(not kitchen.start_cooking(cell, id, inv), id + " 재료 부족")
	DirAccess.remove_absolute(path)
	print("산과일 가공 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
