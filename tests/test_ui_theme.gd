extends SceneTree

const THEME := preload("res://assets/ui/farm_theme.tres")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func click(button: Button) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_rect().get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)

func tap(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = down
		root.push_input(event, true)

func check_help(game: Node) -> void:
	var button: Button = game.get_node("HUD/Controls/HelpButton")
	var popup: Control = game.get_node("HUD/Controls/Popup")
	var camera: Camera2D = game.get_node("Farm/Camera2D")
	var zoom := camera.zoom
	var center := camera.position
	var bounds := button.get_global_rect()
	camera.zoom *= 2
	camera.position += Vector2(48, 32)
	camera.force_update_scroll()
	var on_screen := button.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, button.size)
	check(on_screen == bounds and bounds.size == Vector2(28, 28), "카메라 이동·확대 중 도움말 버튼 위치와 크기")
	camera.zoom = zoom
	camera.position = center
	camera.force_update_scroll()
	check(button.tooltip_text == "조작법", "도움말 버튼 툴팁")
	click(button)
	check(popup.is_visible_in_tree() and not button.is_visible_in_tree() and paused, "도움말 클릭으로 팝업 열기")
	var slot: int = game.inventory.selected_slot
	tap(KEY_4)
	tap(KEY_TAB)
	check(game.inventory.selected_slot == slot and not game.get_node("HUD/Inventory/InventoryPanel").visible, "도움말 뒤의 장비·가방 입력 차단")
	tap(KEY_ESCAPE)
	check(not popup.visible and button.is_visible_in_tree() and not paused, "Esc로 농장 복귀")
	click(button)
	click(popup.get_node("Frame/Close"))
	check(not popup.visible and button.is_visible_in_tree() and not paused, "닫기 버튼으로 농장 복귀")
	tap(KEY_TAB)
	check(not button.is_visible_in_tree() and game.get_node("HUD/Inventory/InventoryPanel").visible, "도움말을 닫은 뒤 가방 입력 복구")
	click(button)
	var save_button: Button = popup.get_node("Frame/SaveAndExit")
	check(save_button.text == "저장하고 나가기" and save_button.get_theme_stylebox("normal") == THEME.get_stylebox("normal", &"TradeButton"), "도움말에 목조 저장하고 나가기 버튼")
	game._save_enabled = false
	save_button.pressed.emit()
	check(popup.get_node("Frame/SaveStatus").visible and popup.get_node("Frame/SaveStatus").text.contains("저장"), "저장 실패 안내를 표시하고 게임에 남음")
	game.get_node("HUD/Controls").close_help()
	click(game.get_node("HUD/Inventory/%SkillsTab"))
	check(not button.is_visible_in_tree(), "숙련도 책갈피에서도 도움말 숨김")
	click(game.get_node("HUD/Inventory/%Close"))
	check(button.is_visible_in_tree(), "숙련도 닫기 버튼으로 도움말 복원")

func check_world_notices(game: Node) -> void:
	var notice := game.get_node("HUD/Notice") as Label
	var level := game.get_node("HUD/LevelNotice") as Control
	var hud := game.get_node("HUD")
	for modal: Control in [hud.get_node("Workbench"), hud.get_node("SeedShop"), hud.get_node("Storage"), hud.get_node("PestGame"), hud.get_node("Inventory").panel, hud.get_node("Controls/Popup")]:
		game._show_notice("설치할 공간이 필요해요.")
		game._show_level("foraging", 2)
		check(notice.visible and level.visible, "필드에서 새 알림 표시")
		modal.show()
		check(not notice.visible and not level.visible and notice.get_node("Timer").is_stopped() and level.get_node("Timer").is_stopped(), "%s 진입 시 기존 월드 알림 종료" % modal.name)
		game._show_notice("설치할 공간이 필요해요.")
		game._show_level("foraging", 2)
		modal.hide()
		check(not notice.visible and not level.visible and not level.get_node("Chime").playing, "%s에서 닫힌 월드 알림 재등장 방지" % modal.name)

func run() -> void:
	root.size = Vector2i(704, 448)
	var game := preload("res://game/main.tscn").instantiate()
	var save_path := "user://test-ui-theme-%d.save" % OS.get_process_id()
	game.save_path = save_path
	game.legacy_calendar_path = save_path + ".legacy"
	root.add_child(game)
	game._save_enabled = false
	await process_frame
	check(game.get_node("HUD/WorkStatus").text.is_empty(), "일반 농장 화면 왼쪽 상단에 상시 조작 안내 없음")
	check_help(game)
	check_world_notices(game)
	var shop := game.get_node("HUD/SeedShop")
	var bag := game.get_node("HUD/Inventory")
	var pests := game.get_node("HUD/PestGame")
	await shop._enter()
	shop.get_node("%BuyMenu").pressed.emit()
	await process_frame

	for surface in [shop, bag, pests, game.get_node("HUD/Controls")]:
		for button: Button in surface.find_children("*", "Button", true, false):
			if button.theme_type_variation == &"SocketButton":
				check(button.get_theme_stylebox("normal") is StyleBoxEmpty and button.get_node("Socket").texture != null, "슬롯 PNG 표시")
				continue
			for state in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
				var style := button.get_theme_stylebox(state)
				check(style is StyleBoxTexture and style.texture != null, "%s %s의 PNG" % [button.get_path(), state])
				check(not button.has_theme_stylebox_override(state), "%s의 공통 스타일 상속" % button.name)
			check(button.get_theme_stylebox("focus") != null, "키보드 포커스")
			var initial := button.get_combined_minimum_size()
			var disabled := button.disabled
			button.disabled = not disabled
			check(button.get_combined_minimum_size() == initial, "%s 비활성 전환 중 크기 유지" % button.name)
			button.disabled = disabled

	var left: Button = shop.trade_tabs.get_node("%BuyTab")
	var right: Button = shop.trade_tabs.get_node("%SellTab")
	check(left.get_rect().end.x == right.position.x, "구매와 판매 탭 사이 이음새")
	check(left.button_pressed and not right.button_pressed, "구매 선택")
	check(left.get_theme_stylebox("pressed").texture != left.get_theme_stylebox("normal").texture, "선택 상태의 별도 금빛 원화")
	for tab: Button in shop.catalog_view.get_node("%Tabs").get_children():
		check(tab.theme_type_variation == &"CategoryTab", "동적 카테고리 탭")
	var close_style := left.get_theme_stylebox("normal", &"ShopClose")
	for control in [shop.header.get_node("%Close"), shop.get_node("%Leave"), bag.get_node("%Close"), pests.get_node("%Dismiss")]:
		check(control.get_theme_stylebox("normal") == close_style, "공통 닫기 명패")
	var result := pests.get_node("%Result")
	check(result.get_node("%Meter").get_theme_stylebox("background") == pests.get_node("%Gauge").get_theme_stylebox("background"), "두 게이지의 공통 홈")
	check(result.get_node("%Meter").get_theme_stylebox("fill") != pests.get_node("%Gauge").get_theme_stylebox("fill"), "시간과 성공률의 독립 색")
	check(result.get_node("%Quote").get_parent().get_theme_stylebox("panel") == THEME.get_stylebox("panel", "SpeechBubble"), "결과 말풍선 테마")
	check(bag.get_node("InventoryPanel").texture == shop.get_node("%Dialogue").texture and result.texture == bag.get_node("InventoryPanel").texture, "목조 모달 프레임")
	check(left.get_theme_font("font") == THEME.default_font and left.get_theme_font_size("font_size") == 12, "런타임 픽셀 글꼴과 크기")
	check(left.get_theme_stylebox("panel", &"TooltipPanel") == THEME.get_stylebox("panel", &"TooltipPanel"), "표준 툴팁 목조 패널")
	var slot: Button = bag.quick_slots[2]
	var tip: Control = slot._make_custom_tooltip(slot.tooltip_text)
	root.add_child(tip)
	check(tip.get_child(0).theme_type_variation == &"TooltipTitle", "아이템 툴팁 제목 강조")
	tip.queue_free()
	var seed: Resource = bag.inventory.catalog["pea_seed"]
	var seed_tip := preload("res://features/inventory/item_tooltip.gd").new(seed.display_name, seed)
	root.add_child(seed_tip)
	var tip_text := ""
	for label: Label in seed_tip.find_children("*", "Label", true, false):
		tip_text += label.text + " "
	check(tip_text.contains("심는 계절") and tip_text.contains("봄"), "씨앗 툴팁에 파종 계절")
	seed_tip.queue_free()
	shop.detail_view.show_item(seed, bag.inventory, seed.icon, seed.id)
	check(shop.detail_view.get_node("%Info").text == "봄 파종", "상점 씨앗 상세에 파종 계절")
	print("공통 UI 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
