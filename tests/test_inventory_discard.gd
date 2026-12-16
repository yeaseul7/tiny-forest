extends SceneTree

var checks := 0
var failures := 0
var game: Node
var ui: Control
var menu: Control
var inv: RefCounted

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)

func point(pos: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	root.push_input(motion, true)

func click(pos: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	point(pos)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = pos
		event.global_position = pos
		event.pressed = pressed
		root.push_input(event, true)

func key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		root.push_input(event, true)

func capture(label: String) -> void:
	if OS.get_cmdline_user_args().is_empty():
		return
	await process_frame
	await process_frame
	RenderingServer.force_draw(false)
	var target := OS.get_cmdline_user_args()[0].path_join(label + ".png")
	check(root.get_texture().get_image().save_png(target) == OK, "실행 화면 기록")

func run() -> void:
	root.size = Vector2i(704, 448)
	game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	inv = game.inventory
	ui = game.get_node("HUD/Inventory")
	menu = ui.get_node("DiscardMenu")
	inv.add_item("twig", 50)
	inv.assign_slot(5, "twig")
	for pair in [["wood", 8], ["vine", 4], ["twig", 12], ["pebble", 1], ["axe", 1]]:
		inv.add_item(pair[0], pair[1])
	key(KEY_I)
	await process_frame
	var index: int = inv.bag_index("twig")
	var slot := ui.bag_slots[index] as Control
	var at := slot.get_global_rect().get_center()
	var book: Dictionary = inv.progression.levels.duplicate()
	click(at, MOUSE_BUTTON_RIGHT)
	check(menu.visible and menu.get_node("%Stack").is_visible_in_tree() and inv.quantity("twig") == 62, "보조 클릭은 가방 묶음 메뉴만 연다")
	point(menu.get_node("%Stack").get_global_rect().get_center())
	await capture("menu")
	click(menu.get_node("%Stack").get_global_rect().get_center())
	check(menu.get_node("Confirm").is_visible_in_tree() and menu.get_node("%Item").text == "나뭇가지 12개", "선택한 묶음의 이름과 수량으로 확인")
	await capture("confirm")
	key(KEY_ESCAPE)
	check(not menu.visible and ui.panel.visible and inv.quantity("twig") == 62, "Esc는 폐기를 취소하고 가방으로 복귀")
	click(at, MOUSE_BUTTON_RIGHT)
	click(Vector2(8, 8))
	check(not menu.visible and ui.panel.visible and inv.quantity("twig") == 62, "메뉴 밖 클릭은 취소")
	click(at, MOUSE_BUTTON_RIGHT)
	click(menu.get_node("%One").get_global_rect().get_center())
	check(not menu.visible and inv.store.count_at(inv.SLOT_COUNT + index) == 11 and inv.store.count_at(5) == 50, "한 개 폐기 시 같은 품목의 퀵슬롯 수량 보존")
	click(at, MOUSE_BUTTON_RIGHT)
	click(menu.get_node("%Stack").get_global_rect().get_center())
	inv.add_item("twig", 1)
	check(not menu.visible and inv.quantity("twig") == 62, "확인 도중 선택한 스택이 바뀌면 확인 해제")
	click(at, MOUSE_BUTTON_RIGHT)
	click(menu.get_node("%Stack").get_global_rect().get_center())
	click(menu.get_node("%Discard").get_global_rect().get_center())
	check(not menu.visible and inv.bag_item(index).is_empty() and inv.quantity("twig") == 50 and inv.slot_item(5) == "twig", "선택한 스택만 전부 폐기")
	click(at, MOUSE_BUTTON_RIGHT)
	check(not menu.visible, "빈칸은 메뉴 없음")
	var stone: Control = ui.bag_slots[inv.bag_index("pebble")]
	click(stone.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	check(not menu.get_node("%Stack").is_visible_in_tree(), "한 개짜리 스택은 단일 폐기만 표시")
	click(menu.get_node("%One").get_global_rect().get_center())
	check(inv.quantity("pebble") == 0 and not menu.visible, "한 개짜리 재료 즉시 폐기")
	var axe: Control = ui.bag_slots[inv.bag_index("axe")]
	click(axe.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	click(menu.get_node("%One").get_global_rect().get_center())
	check(menu.get_node("Confirm").is_visible_in_tree() and inv.quantity("axe") == 1, "도구는 한 개도 확인")
	click(menu.get_node("%Cancel").get_global_rect().get_center())
	check(inv.quantity("axe") == 1 and not menu.visible, "취소 버튼은 도구 보존")
	click(axe.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	click(menu.get_node("%One").get_global_rect().get_center())
	click(menu.get_node("%Discard").get_global_rect().get_center())
	check(inv.quantity("axe") == 0 and inv.money == 0 and inv.progression.levels == book, "도구 폐기 후 수량과 보상 확인")
	click(ui.quick_slots[5].get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	check(not menu.visible and inv.slot_item(5).is_empty() and inv.quantity("twig") == 50, "퀵슬롯 우클릭은 등록 해제")
	var copy: RefCounted = inv.get_script().new(game.settings.inventory_settings)
	check(copy.restore_snapshot(inv.snapshot()) and copy.store.slots == inv.store.slots, "폐기 상태 저장·복원")
	check(not inv.discard_from_bag(-1, "twig", 1) and not inv.discard_from_bag(inv.bag_index("twig"), "twig", 51), "잘못된 칸과 초과 수량 거절")
	copy.progression.record_action("harvest", "spinach", "spinach")
	copy.add_item("spinach")
	check(copy.discard_from_bag(copy.bag_index("spinach"), "spinach", 1), "직접 수확한 작물 폐기")
	copy.add_item("spinach")
	check(copy.sell({"spinach": 1}) and copy.progression.history.count("sell", "spinach", "harvested") == 0, "폐기한 작물은 나중에 얻은 같은 품목의 수확물 판매 실적으로 이월되지 않는다")
	await preload("res://tests/work_fixture.gd").finish_scene(game)
	print("가방 폐기 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
