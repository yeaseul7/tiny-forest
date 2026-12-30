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

func click(control: Control) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = control.get_global_rect().get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)

func tap(key: Key, reverse := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.shift_pressed = reverse
		event.pressed = down
		root.push_input(event, true)

func check_cursors(game: Node) -> void:
	var cursors = root.get_node("GameCursors")
	for pair in [[cursors.ARROW, cursors.ARROW_TIP], [cursors.HAND, cursors.FINGERTIP]]:
		var texture := load(pair[0]) as Texture2D
		check(texture.get_size() == Vector2(32, 32), "마우스 커서 32px · " + pair[0])
		if DisplayServer.get_name() != "headless":
			check(texture.get_image().get_pixelv(Vector2i(pair[1])).a == 1.0, "커서 클릭 지점은 불투명한 픽셀")
	var bag = game.get_node("HUD/Inventory")
	for button in [bag.quick_slots[0], bag.get_node("%BagHeader").get_node("%Close")]:
		check(button.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND, "슬롯과 닫기 버튼은 장갑 커서")
	var custom := Button.new()
	custom.mouse_default_cursor_shape = Control.CURSOR_DRAG
	root.add_child(custom)
	check(custom.mouse_default_cursor_shape == Control.CURSOR_DRAG, "별도로 지정한 드래그 커서 유지")
	custom.free()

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
	check(on_screen.is_equal_approx(bounds) and button.size == Vector2(20, 20), "카메라 이동·확대 중 도움말 버튼 위치와 크기")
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
	click(popup.get_node("Frame/MenuHeader/%Close"))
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
	tap(KEY_K)
	check(not button.is_visible_in_tree(), "숙련도 창에서도 도움말 숨김")
	click(game.get_node("HUD/Inventory/%SkillsClose"))
	check(button.is_visible_in_tree(), "숙련도 닫기 버튼으로 도움말 복원")

func focus_preserves_size(button: Button) -> bool:
	var focus := button.get_theme_stylebox("focus")
	return focus is StyleBoxEmpty or (focus is StyleBoxFlat and not focus.draw_center and not focus.anti_aliasing)

func check_workbench_focus(game: Node) -> void:
	var bench := game.get_node("HUD/Workbench")
	var close: Button = bench.get_node("%Header/%Close")
	bench.open()
	var title := bench.get_node("%Title") as Label
	check(not bench.has_node("%Description") and not title.text.is_empty(), "제작 상세에 설명 없이 완성품 이름 표시")
	check(title.get_parent() == bench.get_node("%Result").get_parent() and title.size_flags_vertical == Control.SIZE_SHRINK_CENTER, "제작 제목을 아이콘 옆에 세로 중앙 정렬")
	check(close.has_focus(), "제작대를 열면 닫기 버튼으로 키보드 입력")
	tap(KEY_TAB)
	check(not close.has_focus() and root.gui_get_focus_owner() != null, "Tab으로 다음 컨트롤 이동")
	tap(KEY_TAB, true)
	check(close.has_focus(), "Shift+Tab으로 닫기 버튼 복귀")
	tap(KEY_ENTER)
	check(not bench.visible, "Enter로 제작대 닫기")
	for button: Button in game.get_node("HUD").find_children("*", "Button", true, false):
		check(focus_preserves_size(button), "%s 키보드 포커스가 버튼 배치를 바꾸지 않음" % button.get_path())
	var storage := game.get_node("HUD/Storage")
	check(storage.get_node("%Amount").get_line_edit().get_theme_stylebox("focus") is StyleBoxEmpty, "상자 수량 입력에 추가 포커스 테두리 없음")
	var scroll: ScrollContainer = bench.get_node("%MaterialScroll")
	check(scroll.get_theme_stylebox("focus") is StyleBoxEmpty, "목록 포커스 테두리 없음")
	for bar: ScrollBar in [scroll.get_h_scroll_bar(), scroll.get_v_scroll_bar()]:
		check(bar.get_theme_stylebox("scroll_focus") == bar.get_theme_stylebox("scroll"), "포커스 전후 같은 스크롤 트랙")

func check_world_notices(game: Node) -> void:
	var notice := game.get_node("HUD/Notice") as Label
	var hud := game.get_node("HUD")
	var ui = hud.get_node("Inventory")
	var edit: Button = ui.get_node("%EditButton")
	var shortcut: Button = ui.get_node("%SkillsButton")
	var dock: PanelContainer = ui.get_node("%FieldShortcuts")
	var unread: TextureButton = shortcut.get_node("Unread")
	var progress = game.inventory.progression
	check(shortcut.is_visible_in_tree() and shortcut.get_global_rect().end.x == root.size.x - 12 and shortcut.get_global_rect().position.x > ui.quick_bar.get_global_rect().end.x, "화면 오른쪽 끝의 숙련도 버튼과 초기 읽음 상태")
	check(edit.text.is_empty() and shortcut.text.is_empty() and edit.get_node("Key").text == "B" and shortcut.get_node("Key").text == "K", "기본 단축 명패에는 B와 K 키캡만 표시")
	var edit_hint: Label = edit.get_node("Hint")
	var skill_hint: Label = shortcut.get_node("Hint")
	check(not edit_hint.visible and not skill_hint.visible, "포인터가 밖에 있으면 기능 이름 숨김")
	for button: Button in [edit, shortcut]:
		var keycap: Label = button.get_node("Key")
		var motion := InputEventMouseMotion.new()
		motion.position = keycap.get_global_rect().get_center()
		root.push_input(motion, true)
		var title := "설치물 편집" if button == edit else "숙련도"
		var hint: Label = button.get_node("Hint")
		check(root.gui_get_hovered_control() == button and hint.is_visible_in_tree() and hint.text == title, "%s 키캡 위에서 해당 기능의 툴팁 표시" % keycap.text)
		check(edit_hint.visible != skill_hint.visible and hint.get_global_rect().end.x < dock.get_global_rect().position.x, "가리킨 기능 한 개만 키캡 왼쪽에 표시")
		check(button.accessibility_name == "%s (%s)" % [title, keycap.text], "%s 단축키의 접근성 이름" % keycap.text)
		check(button.size.x == keycap.size.x + 8, "양옆 여백만 남긴 단축키 클릭 영역")
	var leave := InputEventMouseMotion.new()
	leave.position = skill_hint.get_global_rect().get_center()
	root.push_input(leave, true)
	check(not edit_hint.visible and not skill_hint.visible, "키캡에서 설명 쪽으로 나가면 툴팁 해제")
	check(not unread.visible and unread.texture_normal == preload("res://assets/ui/skill_gold_badge.png"), "첫 화면에서 작은 느낌표 말풍선 숨김")
	var resting_size := dock.size
	progress.record_action("gather", "twig")
	check(not unread.visible, "첫 채집을 해도 숙련도 행에 알림 없음")
	preload("res://tests/mission_fixture.gd").foraging(progress)
	check(unread.is_visible_in_tree() and not ui.has_node("%SkillTip"), "채집 승급은 K 버튼에 미확인 표시만 남긴다")
	var popup = ui.get_node("RecipePopup")
	check(not popup.visible, "제작법 구매 자격만 얻은 경우 습득 팝업 없음")
	check(unread.visible, "승급 후 미확인 배지 유지")
	check(dock.size == resting_size and unread.size == Vector2(14, 16), "승급 후에도 같은 크기의 명패에 14×16px 말풍선 표시")
	progress.record_action("gather", "twig")
	progress.record_action("chop", "young_tree", "axe", 2)
	preload("res://tests/mission_fixture.gd").first_split(progress)
	progress.record_action("chop", "young_tree", "axe")
	check(not popup.visible, "벌목은 승급 문구와 도끼 습득 창을 표시하지 않음")
	progress.record_action("till", "", "", progress.skills.farming.xp_thresholds[1])
	check(progress.level("farming") == 2 and progress.unread_levels.has_all(["foraging", "farming"]), "확인 전 두 분야의 승급 기록을 보존")
	progress.level_recipe_learned.emit(progress.recipes.recipe_felling_axe)
	check(skill_hint.text == "숙련도", "여러 분야가 승급해도 K 키의 툴팁은 기능 이름으로 유지")
	check(popup.is_visible_in_tree(), "승급으로 실제 제작법을 배울 때 확인 팝업 표시")
	for resolution in [Vector2i(1408, 896), Vector2i(640, 360), Vector2i(480, 720), Vector2i(400, 300), Vector2i(704, 448)]:
		root.size = resolution
		for frame in 3:
			await process_frame
		var screen := Rect2(Vector2.ZERO, resolution)
		var transform := root.get_final_transform()
		var button_bounds := transform * shortcut.get_global_rect()
		var recipe_bounds: Rect2 = transform * popup.get_node("Frame").get_global_rect()
		check(screen.encloses(recipe_bounds) and recipe_bounds.get_center().distance_to(screen.get_center()) <= 1.5, "%s 승급 제작법 팝업을 화면 중앙에 표시" % resolution)
		var badge_bounds := transform * unread.get_global_rect()
		var key_bounds: Rect2 = transform * shortcut.get_node("Key").get_global_rect()
		check(screen.encloses(badge_bounds) and badge_bounds.has_point(Vector2(key_bounds.end.x, key_bounds.position.y)), "%s에서 말풍선이 K 키캡 우상단 모서리에 겹침" % resolution)
		check(not badge_bounds.has_point(key_bounds.get_center()) and not badge_bounds.intersects(transform * edit.get_global_rect()), "%s에서 말풍선이 K 글자 중심과 B 버튼을 가리지 않음" % resolution)
		var slots_bounds: Rect2 = transform * ui.quick_bar.get_global_rect()
		check(screen.encloses(button_bounds) and absf(button_bounds.end.x - (screen.end.x - 12 * transform.x.length() * ui._ui_scale)) <= 1.5, "%s 오른쪽 끝에 버튼과 알림 표시" % resolution)
		check(absf(slots_bounds.get_center().x - screen.get_center().x) <= 1.5 and not slots_bounds.intersects(transform * dock.get_global_rect()), "%s 가운데 퀵슬롯과 숙련도 분리" % resolution)
	progress.record_action("place", "workbench")
	var saved: Dictionary = game.inventory.snapshot()
	var slot := int(game.inventory.selected_slot)
	click(popup.get_node("%RecipeConfirm"))
	check(not popup.visible and not ui.player.interaction_blocked, "확인 버튼으로 승급 제작법 닫기")
	click(shortcut)
	tap(KEY_4)
	check(ui.skills_panel.visible and not ui.panel.visible and game.inventory.selected_slot == slot and ui.player.interaction_blocked, "숙련도 버튼으로 독립 창 열기·알림 확인·필드 조작 잠금")
	tap(KEY_K)
	check(not ui.skills_panel.visible and not ui.player.interaction_blocked and unread.is_visible_in_tree(), "한 분야만 확인한 뒤에는 숙련도 행에 말풍선 유지")
	click(unread)
	check(ui.skills_panel.visible, "K 키캡에 겹친 느낌표를 클릭해도 숙련도 창 열림")
	tap(KEY_K)
	check(not ui.skills_panel.visible and progress.unread_levels.is_empty() and not progress.xp.has("installation") and not unread.visible, "제작대 설치가 농사 목표 알림을 만들지 않고 마지막 승급 확인 후 느낌표 해제")
	check(game.inventory.restore_snapshot(game.inventory.snapshot()) and not unread.visible, "확인한 승급은 저장을 복원해도 느낌표가 다시 뜨지 않음")
	check(game.inventory.restore_snapshot(saved) and unread.visible, "복원 시 미확인 승급 표시 유지")
	check(not popup.visible and not ui.player.interaction_blocked, "배운 제작법은 복원 시 팝업을 다시 열지 않음")
	for modal: Control in [hud.get_node("Workbench"), hud.get_node("SeedShop"), hud.get_node("Storage"), ui.panel, hud.get_node("Controls/Popup")]:
		game._show_notice("설치할 공간이 필요해요.")
		modal.show()
		check(not notice.visible, "%s에서 필드 알림 숨김" % modal.name)
		modal.hide()
		check(not notice.visible and unread.visible, "%s에서 돌아오면 미확인 숙련도 유지" % modal.name)
	tap(KEY_TAB)
	tap(KEY_K)
	check(ui.skills_panel.visible and not ui.panel.visible, "가방에서 K로 독립 숙련도 창 전환")
	tap(KEY_TAB)
	check(ui.panel.visible and not ui.skills_panel.visible, "숙련도에서 Tab으로 가방 전환")
	tap(KEY_ESCAPE)
	var legacy: Dictionary = saved.duplicate(true)
	legacy.progression.erase("unread_levels")
	check(game.inventory.restore_snapshot(legacy) and not unread.visible, "미확인 승급 기록이 없는 이전 저장은 느낌표와 연출을 숨김")

func check_ui_scale(game: Node) -> void:
	var help = game.get_node("HUD/Controls")
	var bag = game.get_node("HUD/Inventory")
	var camera: Camera2D = game.get_node("Farm/Camera2D")
	var original_zoom := camera.zoom
	var original_index: int = help._scale_index
	# 저장 실패 검증에서 늘어난 안내 영역을 실제 설정 진입 경로로 초기화한다.
	help.open_help(true)
	help.close_help()
	for resolution in [Vector2i(640, 360), Vector2i(640, 400), Vector2i(704, 448), Vector2i(1280, 720), Vector2i(1408, 896)]:
		root.size = resolution
		await process_frame
		await process_frame
		var previous := 0.0
		for index in help.UiScale.OPTIONS.size():
			help._scale_index = index
			help._apply_scale()
			var profile := game.get_node("HUD/Stamina") as Control
			var field := bag.get_node("FieldHUD") as Control
			check(profile.scale == field.scale and profile.get_global_rect().end.y < game.active_request.get_parent().global_position.y, "UI 배율 %d · %s 프로필과 의뢰 간격" % [index, resolution])
			bag.set_inventory_open(true)
			await process_frame
			var screen := Rect2(Vector2.ZERO, resolution)
			var panel: Control = bag.panel
			var transform := root.get_final_transform() * panel.get_global_transform_with_canvas()
			check(screen.encloses(transform * Rect2(Vector2.ZERO, panel.size)), "UI 배율 %d · %s 가방이 화면 안에 들어옴" % [index, resolution])
			var greeting = game.get_node("FirstGreeting")
			greeting._fit_dialogue()
			for dialog: Control in [greeting.get_node("Dialogue"), game.get_node("HUD/SeedShop/%Dialogue")]:
				var bounds := root.get_final_transform() * dialog.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, dialog.size)
				check(screen.encloses(bounds), "UI 배율 %d · %s 대화창이 화면 안에 들어옴" % [index, resolution])
				var well: Rect2 = dialog.get_node("PortraitWell").get_rect()
				check(well.encloses(dialog.get_node("Nameplate").get_rect()) and not well.intersects(dialog.get_node("Page").get_rect()), "초상화 아래 명패와 대사 영역 분리")
			var trade: Control = game.get_node("HUD/SeedShop/%Trade")
			var area: Rect2 = help.UiScale.safe_area(root, root)
			var zoom: float = help.UiScale.factor(index, area)
			var expected := minf(zoom, minf((area.size.x - 12) / panel.size.x, (area.size.y - 12) / 336.0))
			check(screen.encloses(root.get_final_transform() * trade.get_global_rect()) and is_equal_approx(trade.scale.x, help.UiScale.fit_panel(area, trade.size, zoom)), "UI 배율 %d · %s 거래창이 화면 안에 들어옴" % [index, resolution])
			var menu: Control = help.get_node("Popup/Frame")
			var percent: String = help.get_node("%AppliedScale").text
			check(percent.ends_with("%") and is_equal_approx(percent.trim_suffix("%").to_float(), menu.scale.x * 100.0), "설정의 실제 배율 %s · %s" % [resolution, percent])
			if index > 0:
				check(menu.scale.x > previous and field.scale.x > previous, "설정과 퀵슬롯 수동 배율 단계 구분 %s · %s" % [resolution, percent])
				previous = menu.scale.x
			check(screen.encloses(root.get_final_transform() * menu.get_global_rect()), "UI 배율 %d · %s 설정과 도움말이 화면 안에 들어옴" % [index, resolution])
			check(is_equal_approx(expected, panel.scale.x) and camera.zoom == original_zoom, "가방은 공통 배율에서 창 너비와 높이에 맞게만 축소하고 월드 배율 보존")
			var bench: Control = game.get_node("HUD/Workbench/Frame")
			check(screen.encloses(root.get_final_transform() * bench.get_global_rect()), "제작대 카드가 화면 안에 들어옴")
			bag.set_inventory_open(false)
	help._scale_index = original_index
	root.size = Vector2i(704, 448)
	await process_frame
	help._apply_scale()
	await process_frame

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
	# 원본 왼쪽 위 14px 이후는 말풍선 몸통의 둥근 모서리다.
	var tail: TextureRect = game.get_node("HUD/ResidentAmbient/Tail")
	check(tail.texture.region == Rect2(0, 0, 14, 8) and tail.size == tail.texture.get_size()
			and tail.flip_v, "주민 말풍선 꼬리에 두 번째 돌출부가 생기지 않도록 원본 꼬리만 표시")
	check_cursors(game)
	check_help(game)
	check_workbench_focus(game)
	await check_world_notices(game)
	await check_ui_scale(game)
	var shop := game.get_node("HUD/SeedShop")
	var bag := game.get_node("HUD/Inventory")
	await shop._enter()
	shop.get_node("%BuyMenu").pressed.emit()
	await process_frame

	for surface in [shop, bag, game.get_node("HUD/Controls")]:
		for button: Button in surface.find_children("*", "Button", true, false):
			if button.theme_type_variation == &"SocketButton":
				var thin_socket := button.get_node_or_null("ThinSocket") as Panel
				if thin_socket != null and thin_socket.visible:
					var style := thin_socket.get_theme_stylebox("panel")
					var width := 2 if thin_socket.theme_type_variation in [&"BagSlot", &"SelectedBagSlot"] else 1
					check(style is StyleBoxFlat and not style.anti_aliasing and style.border_width_left == width, "퀵슬롯과 가방 슬롯의 픽셀 테두리")
				else:
					check(button.get_theme_stylebox("normal") is StyleBoxEmpty and button.get_node("Socket").texture != null, "슬롯 PNG 표시")
				continue
			for state in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
				var style := button.get_theme_stylebox(state)
				if button.theme_type_variation in [&"DialogueReply", &"FocusedReply"]:
					check(style is StyleBoxEmpty, "주민 대화 답변은 배경 없이 표시")
				elif button.theme_type_variation == &"FieldShortcut":
					if state in [&"normal", &"disabled"]:
						check(style is StyleBoxEmpty, "단축 메뉴 행에 하나의 목재 명패를 공유")
					else:
						check(style is StyleBoxFlat and not style.anti_aliasing, "단축 메뉴의 호버·누름 상태 표시")
				elif button.theme_type_variation == &"DiscardChoice" and state in [&"normal", &"disabled"]:
					check(style is StyleBoxEmpty, "폐기 메뉴의 대기 행은 목조 창 바탕을 사용")
				elif button.theme_type_variation == &"RecipeTab":
					check(style is StyleBoxFlat and not style.anti_aliasing, "%s %s의 공통 픽셀 책갈피" % [button.get_path(), state])
				else:
					check(style is StyleBoxTexture and style.texture != null, "%s %s의 PNG" % [button.get_path(), state])
				check(not button.has_theme_stylebox_override(state), "%s의 공통 스타일 상속" % button.name)
			check(focus_preserves_size(button), "상점 동적 버튼에서 포커스가 배치를 바꾸지 않음")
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
	var categories := shop.categories as HBoxContainer
	check(not shop.categories.filter_menu.visible and not shop.header.has_node("Padding/Row/Filters/Skill"), "전체 탭에는 필터를 표시하지 않음")
	check(categories.get_child_count() == 6 and categories.size.x == shop.header.size.x, "구매 분류 여섯 개를 헤더 폭에 맞춰 한 줄로 표시")
	check(shop.header.texture == null and shop.get_node("%Trade/Backing").theme_type_variation == &"WalnutBacking", "상점과 가방의 고동색 바탕 통일")
	var menu := game.get_node("HUD/Controls/Popup/Frame")
	var header := menu.get_node("MenuHeader") as NinePatchRect
	check(header.scene_file_path == bag.get_node("%BagHeader").scene_file_path and header.texture == null, "메뉴에 인벤토리와 같은 제목 띠 없는 공통 헤더")
	check(menu.get_node("Backing").theme_type_variation == &"WalnutBacking", "설정·도움말 고동색 바탕")
	for card in ["Preferences", "SoundPanel", "Guide/Basic", "Guide/Life"]:
		check(menu.get_node(card).theme_type_variation == &"RecipeDetail", "메뉴 베이지색 카드 " + card)
	for tab: Button in menu.get_node("Tabs").get_children():
		check(tab.theme_type_variation == &"RecipeTab", "메뉴의 공통 책갈피 탭 " + tab.text)
	for card in ["ListCard", "DetailCard", "Empty"]:
		check(shop.get_node("%" + card).theme_type_variation == &"RecipeDetail", "상점 베이지색 카드 " + card)
	for tab: Button in categories.get_children():
		check(tab.theme_type_variation == &"RecipeTab", "상점도 제작대와 같은 책갈피 카테고리")
		var index := tab.get_index()
		check(tab.get_rect() == Rect2(index * 84, 0, 80, 22), "구매 분류의 같은 너비와 간격 · " + tab.text)
	var close_style := left.get_theme_stylebox("normal", &"ShopClose")
	for control in [shop.header.get_node("%Close"), shop.get_node("%Leave"), bag.get_node("%BagHeader").get_node("%Close"), header.get_node("%Close")]:
		check(control.get_theme_stylebox("normal") == close_style, "공통 닫기 명패")
	check(bag.get_node("InventoryPanel").texture == shop.get_node("%Dialogue").texture, "목조 모달 프레임")
	check(left.get_theme_font("font") == THEME.get_default_font() and left.get_theme_font_size("font_size") == 12, "런타임 픽셀 글꼴과 크기")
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
	var tip_tools := seed_tip.find_child("HarvestTools", true, false)
	var tip_seasons := seed_tip.find_child("Seasons", true, false)
	check(tip_text.count("수확 도구 및 계절") == 1 and tip_tools.get_parent() == tip_seasons.get_parent() and tip_tools.get_index() + 1 == tip_seasons.get_index() and tip_seasons.has_node("spring"), "씨앗 툴팁 한 행에 도구 다음 파종 계절 표시")
	seed_tip.queue_free()
	shop.detail_view.show_item(seed, bag.inventory, seed.id)
	var shop_tools: Control = shop.detail_view.get_node("%HarvestTool")
	var shop_seasons: Control = shop.detail_view.get_node("%PlantingSeasons")
	check(shop.detail_view.get_node("%HarvestSeasonKey").text == "수확 도구 및 계절" and shop_tools.get_parent() == shop_seasons.get_parent() and shop_tools.get_index() + 1 == shop_seasons.get_index() and shop_seasons.has_node("spring"), "상점 씨앗 상세 한 행에 도구 다음 파종 계절 표시")
	print("공통 UI 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
