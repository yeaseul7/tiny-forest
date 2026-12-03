extends SceneTree

const BASELINES := "res://tests/screenshots"
const OUTPUT := "res://.godot/screenshot-results"
const SIZE := Vector2i(704, 448)
var failed := false

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("스크린샷 테스트에는 그래픽 디스플레이가 필요합니다.")
		quit(1)
		return
	root.size = SIZE
	var scene := preload("res://game/main.tscn").instantiate()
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
	await capture("farm")
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.physical_keycode = KEY_TAB
	tab.pressed = true
	root.push_input(tab, true)
	if not scene.get_node("HUD/Inventory/InventoryPanel").is_visible_in_tree():
		push_error("Tab 입력 후 가방이 열리지 않았습니다.")
		quit(1)
		return
	await capture("inventory")
	scene.free()
	quit(1 if failed else 0)

func capture(label: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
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
