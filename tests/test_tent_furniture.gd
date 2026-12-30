extends "res://tests/test_first_greeting.gd"

const Tent = preload("res://features/cabin/tent_furniture.gd")

func shot(label: String) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		for i in 4:
			await process_frame
		RenderingServer.force_draw(false)
		root.get_texture().get_image().save_png("res://.godot/tent-" + label + ".png")

func run() -> void:
	root.size = Vector2i(704, 448)
	var game = await open_farm()
	var intro = game.get_node("FirstGreeting")
	intro.phase = GREETING.Phase.DONE
	intro.player_name = "나리"
	intro.hide()
	intro.set_process_input(false)
	intro.set_process(false)
	game.get_node("HUD").show()
	game.set_process(false)
	var player = game.get_node("Farm/Player")
	player.greeting_open = true
	var room = game.get_node("HUD/CabinRoom")
	var inv = game.inventory
	var tent = game.tent
	check(tent.items.is_empty() and inv.quantity(Tent.BED) + inv.quantity(Tent.BOX) == 0, "첫 텐트는 빈 바닥")
	inv.money = 149
	check(not inv.purchase(Tent.BED) and inv.money == 149, "잔액 부족")
	inv.money = 150
	var shop = game.get_node("HUD/SeedShop")
	shop.show()
	shop.page = shop.Page.TALK
	shop._open_trade(shop.Page.BUY)
	shop.categories.select("설치물")
	check(shop.slots.has(Tent.BED), "설치물 탭에 침대 표시")
	shop._select(Tent.BED)
	await shot("shop")
	shop._submit()
	check(inv.quantity(Tent.BED) == 1 and inv.money == 0, "침대 구매")
	shop.page = shop.Page.CLOSED
	shop.hide()
	inv.add_item("wood", 7)
	inv.add_item("vine", 2)
	check(inv.craft("recipe_wooden_chest", 1) and inv.quantity("wood") == 1, "상자 제작")
	room.enter()
	room.explore()
	await process_frame
	var edit = room.get_node("Furnish/Edit")
	click(edit.get_global_rect().get_center())
	check(room.editing, "마우스 배치 버튼")
	if not room.editing:
		key(KEY_E)
	key(KEY_1)
	var screen: Transform2D = room.layout.get_global_transform_with_canvas()
	click(screen * Vector2(144, 152))
	check(tent.items.is_empty() and inv.quantity(Tent.BED) == 1, "입구 배치 거절")
	key(KEY_ESCAPE)
	check(room.selected.is_empty() and inv.quantity(Tent.BED) == 1, "선택 취소")
	await process_frame
	click(room.get_node("Furnish/Bed").get_global_rect().get_center())
	check(room.selected == Tent.BED, "침대 버튼 선택")
	click(screen * Vector2(48, 88))
	check(tent.anchor(Vector2i(0, 1)) == Vector2i.ZERO and inv.quantity(Tent.BED) == 0, "두 칸 침대 설치")
	key(KEY_2)
	click(screen * Vector2(48, 120))
	check(inv.quantity(Tent.BOX) == 1 and not inv.progression.xp.has("installation"), "침대와 겹치면 추가 경험치 없음")
	click(screen * Vector2(240, 88))
	check(inv.quantity(Tent.BOX) == 0 and tent.items.size() == 2, "상자 배치")
	await shot("edit")
	key(KEY_E)
	await shot("placed")
	room.guest.position = Vector2(48, 141)
	player.stamina.restore(50)
	key(KEY_SPACE)
	check(not room.is_resting(), "눕기 전에는 회복 대기")
	room._physics_process(3.0)
	check(room.is_resting(), "눕기 완료")
	game._process(1.0)
	check(player.stamina.current == 58, "침대에서 1초에 8 회복")
	await shot("rest")
	key(KEY_SPACE)
	room._physics_process(3.0)
	game._process(1.0)
	check(not room.is_resting() and player.stamina.current == 58, "일어나면 회복 중지")
	room.guest.position = Vector2(240, 112)
	key(KEY_SPACE)
	var storage = game.get_node("HUD/Storage")
	check(storage.visible and not room.is_physics_processing(), "상자 열기")
	if storage.visible:
		check(inv.transfer(storage.chest.store, true, inv.store.find("wood"), 1), "목재 보관")
		await shot("storage")
		inv.add_item("chest_upgrade", 1)
		key(KEY_E)
		key(KEY_ESCAPE)
		var reinforced := preload("res://assets/structures/chest_expanded_closed.png")
		check(room.sprites[Vector2i(6, 0)].texture == reinforced, "실내 확장 상자 철띠")
		check(not storage.visible and room.is_physics_processing(), "상자를 닫으면 텐트 탐색 재개")
		key(KEY_E)
		click(screen * Vector2(240, 88))
		check(room.preview.texture == reinforced, "실내 이동 미리보기 철띠 유지")
		var original: Sprite2D = room.sprites[Vector2i(6, 0)]
		check(original.visible and is_equal_approx(original.modulate.a, 0.35) and not room.preview.visible, "원래 자리에 반투명 상자만 표시")
		key(KEY_ESCAPE)
		check(original.modulate.a == 1.0 and not room.preview.visible, "실내 이동 취소로 원본 복원")
		click(screen * Vector2(240, 88))
		key(KEY_R)
		check(tent.boxes.size() == 1, "내용물이 있는 상자 회수 거절")
		click(screen * Vector2(208, 88))
		key(KEY_E)
		check(tent.boxes.has(Vector2i(5, 0)) and not inv.progression.xp.has("installation"), "상자 이동으로 경험치 중복 없음")
		await shot("expanded")
		check(game._save_game(), "저장")
		await preload("res://tests/work_fixture.gd").finish_scene(game)
		game = await open_farm()
		var loaded = game.tent
		var cell := Vector2i(5, 0)
		check(loaded.boxes[cell].is_expanded() and game.get_node("HUD/CabinRoom").sprites[cell].texture == reinforced, "이동 후 확장 상자 원화 복원")
		check(loaded.items.size() == 2 and loaded.boxes.has(cell) and loaded.boxes[cell].store.total("wood") == 1, "배치 및 내용물 복원")
		check(loaded.take_back(game.inventory, Vector2i.ZERO).is_empty() and game.inventory.quantity(Tent.BED) == 1, "침대 회수")
		check(loaded.place(game.inventory, Vector2i.ZERO, Tent.BED, Tent.NONE, Vector2.ZERO) and not game.inventory.progression.xp.has("installation"), "저장 후 회수한 침대 재설치로 경험치 중복 없음")
		check(not loaded.restore([{"item": Tent.BED, "cell": Tent.ENTRY}], game.inventory, 12), "잘못된 배치 저장 거절")
	await preload("res://tests/work_fixture.gd").finish_scene(game)
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(path + suffix)
	print("텐트 가구 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
