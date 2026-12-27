extends SceneTree

const BASELINES := "res://tests/screenshots"
const OUTPUT := "res://.godot/screenshot-results"
const SIZE := Vector2i(704, 448)
var failed := false
var scene: Node

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("스크린샷 테스트에는 그래픽 디스플레이가 필요합니다.")
		quit(1)
		return
	root.size = SIZE
	TranslationServer.set_locale("ko")
	# 새 게임의 시작 집 지붕색과 주민 행동 간격은 무작위다. 기준 화면이 실행마다 같도록 시작값을 고정한다.
	seed(20261210)
	# 실제 키 입력과 커서가 휴식·호버 상태를 바꾸지 않게 하고 root.push_input만 사용한다.
	root.unfocusable = true
	root.mouse_passthrough = true
	DisplayServer.window_set_input_event_callback(Callable(), root.get_window_id())
	scene = preload("res://game/main.tscn").instantiate()
	scene.get_node("HUD/Controls").settings_path = "user://screenshots-defaults.cfg"
	# 고정 FPS에서도 셰이더 TIME은 실행마다 다르다. 이 씬의 햇살과 먼지만 1초 시점으로 고정한다.
	var shafts: ShaderMaterial = scene.get_node("Farm/Weather/Daylight/Shafts").material
	var snapshot := Shader.new()
	snapshot.code = shafts.shader.code.replace("TIME", "1.0")
	shafts.shader = snapshot
	root.add_child(scene)
	if scene.get("inventory") == null:
		push_error("농장 씬의 초기 인벤토리를 불러오지 못했습니다.")
		quit(1)
		return
	# 물리·애니메이션의 시작 프레임을 고정하고 실제 게임의 초기 UI를 사용한다.
	scene.get_node("Farm/Player/Visual").pause()
	scene.get_node("Farm/Player").set_physics_process(false)
	var mouse := InputEventMouseMotion.new()
	mouse.position = Vector2(1, 1)
	root.push_input(mouse, true)
	# 작업 대상이 나타나는 중간 프레임 대신 페이드 완료 상태를 기록한다.
	var view := scene.get_node("Farm/FarmView")
	for frame in 120:
		await process_frame
		if not view.is_processing():
			break
	if view.is_processing():
		push_error("작업 대상 표시 전환이 끝나지 않았습니다.")
		quit(1)
		return
	# 첫 화면의 커서 입력과 지면 표시가 안정된 뒤 캡처한다.
	await create_timer(0.85).timeout
	await capture("farm")
	tap(KEY_TAB)
	if not scene.get_node("HUD/Inventory/InventoryPanel").is_visible_in_tree():
		push_error("Tab 입력 후 가방이 열리지 않았습니다.")
		quit(1)
		return
	await capture("inventory")
	tap(KEY_ESCAPE)
	# 먼저 K를 열면 첫 승급 안내를 이미 확인한 것으로 기록된다.
	scene.inventory.add_item("spinach", 5, "spinach")
	scene.farm_hint.completed("harvest", false)
	preload("res://tests/mission_fixture.gd").foraging(scene.inventory.progression)
	await create_timer(0.25).timeout
	var shortcut: Button = scene.get_node("HUD/Inventory/%SkillsButton")
	var badge: Control = shortcut.get_node("Unread")
	if not badge.is_visible_in_tree() or scene.inventory.progression.level("foraging") != 2:
		push_error("채집 Lv.2 승급 표시가 없습니다.")
		quit(1)
		return
	var hint = scene.farm_hint
	var key: Label = hint.action_key
	if not key.get_node("Arrow").is_visible_in_tree() or key.text != "K" or not hint.is_visible_in_tree():
		push_error("첫 승급 후 숙련도 단축키 안내가 없습니다.")
		quit(1)
		return
	await capture("skills_level_up")
	# 첫 승급 안내는 시간이 지나도 K를 열기 전까지 배지·툴팁과 함께 남는다.
	await create_timer(hint.DURATION).timeout
	await capture("skills_tip", shortcut.get_node("Key").get_global_rect().get_center())
	if not hint.is_visible_in_tree() or not (hint.pending & hint.Tip.SKILL) or key.text != "K":
		push_error("숙련도 창을 열기 전에 첫 승급 안내가 사라졌습니다.")
		failed = true
	if not badge.is_visible_in_tree() or not shortcut.get_node("Hint").is_visible_in_tree():
		push_error("K 버튼에 승급 표시와 숙련도 툴팁이 함께 보이지 않습니다.")
		failed = true
	tap(KEY_K)
	await capture_rewards("skills", "foraging", 3)
	if hint.is_visible_in_tree() or not (hint.field_seen & hint.Tip.SKILL):
		push_error("숙련도 창을 연 뒤 첫 승급 안내가 완료되지 않았습니다.")
		failed = true
	tap(KEY_UP)
	await capture_rewards("growth_missions", "farming", 2)
	tap(KEY_RIGHT)
	tap(KEY_RIGHT)
	await capture_rewards("growth_timeline", "farming", 4)
	tap(KEY_ESCAPE)
	await preload("res://tests/work_fixture.gd").finish_scene(scene)
	quit(1 if failed else 0)

func capture_rewards(label: String, skill: String, level: int) -> void:
	var panel = scene.get_node("HUD/Inventory/%Skills")
	if not panel.is_visible_in_tree() or panel.selected_id != skill or panel.reward_level != level:
		push_error("%s · %s Lv.%d 보상 화면이 열리지 않았습니다." % [label, skill, level])
		failed = true
		return
	await capture(label)

func tap(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		root.push_input(event, true)

func capture(label: String, pointer := Vector2(-1, -1)) -> void:
	# 창 포커스가 바뀔 때 실제 포인터가 슬롯 위로 돌아와도 툴팁이 배경을 가리지 않게 한다.
	var mouse := InputEventMouseMotion.new()
	mouse.position = pointer
	root.push_input(mouse, true)
	await process_frame
	await process_frame
	# 창 밖 실제 포인터의 이탈 신호보다 캡처용 포인터와 경작 가능 표시를 나중에 반영한다.
	root.push_input(mouse, true)
	scene.get_node("Farm/Player/Tilling").update_target()
	await process_frame
	RenderingServer.force_draw(false)
	var actual := root.get_texture().get_image()
	if actual == null or actual.get_size() != SIZE:
		push_error("캡처 크기를 확인하세요. 필요한 크기 %s" % SIZE)
		failed = true
		return
	actual.convert(Image.FORMAT_RGB8)
	var path := BASELINES.path_join(label + ".png")
	if "--record" in OS.get_cmdline_user_args():
		if actual.save_png(path) != OK:
			push_error("기준 PNG를 기록할 수 없습니다 · " + path)
			failed = true
		else:
			print("기준 화면 기록 · ", label)
		return
	var expected := Image.new()
	if FileAccess.file_exists(path) and expected.load(path) == OK and expected.get_size() == SIZE:
		expected.convert(Image.FORMAT_RGB8)
		if actual.get_data() == expected.get_data():
			print("기준 화면 일치 · ", label)
			return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	failed = true
	var out := OUTPUT.path_join(label)
	actual.save_png(out + "-actual.png")
	if expected.get_size() == SIZE:
		var diff := Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGB8)
		var count := 0
		for y in SIZE.y:
			for x in SIZE.x:
				if expected.get_pixel(x, y) != actual.get_pixel(x, y):
					diff.set_pixel(x, y, Color.MAGENTA)
					count += 1
		diff.save_png(out + "-diff.png")
		print("달라진 픽셀 · %s · %d개" % [label, count])
	push_error("기준 화면 불일치 · " + ProjectSettings.globalize_path(out + "-actual.png"))
