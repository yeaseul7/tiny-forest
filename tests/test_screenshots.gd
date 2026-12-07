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
	scene.inventory.progression.record_action("place", "workbench")
	var greeting = scene.get_node("FirstGreeting")
	greeting.feast = greeting.Feast.ACTIVE
	tap(KEY_K)
	await capture("growth_missions")
	tap(KEY_ESCAPE)
	greeting.feast = greeting.Feast.NOT_OFFERED
	preload("res://tests/mission_fixture.gd").foraging(scene.inventory.progression)
	await create_timer(3.00).timeout
	await capture("skills_level_up", Rect2i(515, 295, 189, 81))
	await create_timer(1.25).timeout
	await capture("skills_tip")
	tap(KEY_K)
	await capture("skills")
	tap(KEY_ESCAPE)
	greeting.feast = greeting.Feast.ACTIVE
	scene.inventory.add_item("spinach", 5, "spinach")
	scene.inventory.deliver_harvest("spinach", 5, "headman")
	greeting.feast = greeting.Feast.DELIVERED
	greeting.lesson = greeting.Lesson.ASSIGNED
	greeting.feast_changed.emit()
	await create_timer(4.5).timeout
	tap(KEY_K)
	scene.get_node("HUD/Inventory/%Skills/%Tabs/farming").pressed.emit()
	await capture("growth_timeline")
	tap(KEY_ESCAPE)
	await capture_pesticide(scene)
	scene.free()
	await create_timer(0.15).timeout
	quit(1 if failed else 0)

func capture_pesticide(scene: Node) -> void:
	scene.set_process(false)
	var grid = scene.grid
	var cell: Vector2i = grid.bed_rect.get_center()
	var neighbor := cell + Vector2i.RIGHT
	grid.events.draw = func(): return 100
	grid.rarity_rules = grid.rarity_rules.duplicate()
	grid.rarity_rules.unfertilized_percent = 0
	for plot: Vector2i in [cell, neighbor, cell + Vector2i.UP, neighbor + Vector2i.UP]:
		grid.till(plot)
		grid.plant(plot, "lettuce_seed")
		grid.water(plot)
	grid.advance_growth(60.0)
	grid.apply_pesticide(cell)
	grid.advance_growth(36.0)
	grid.apply_pesticide(neighbor)
	scene.get_node("Farm/Player").position = grid.cell_center(cell + Vector2i.DOWN * 2)
	scene._follow_player()
	var pointer: Vector2 = scene.get_node("Farm").get_global_transform_with_canvas() * grid.cell_center(cell)
	preload("res://tests/work_fixture.gd").point_at(scene, grid.cell_center(cell))
	scene._process(0)
	await capture("pesticide_markers", Rect2i(Vector2i(pointer) - Vector2i(32, 82), Vector2i(128, 118)), pointer)

func tap(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		root.push_input(event, true)

func capture(label: String, region := Rect2i(Vector2i.ZERO, SIZE), pointer := Vector2(1, 1)) -> void:
	# 창 포커스가 바뀔 때 실제 포인터가 슬롯 위로 돌아와도 툴팁이 배경을 가리지 않게 한다.
	var mouse := InputEventMouseMotion.new()
	mouse.position = pointer
	root.push_input(mouse, true)
	await process_frame
	await process_frame
	RenderingServer.force_draw(false)
	var actual := root.get_texture().get_image()
	if actual == null or actual.get_size() != SIZE:
		push_error("캡처 크기를 확인하세요. 필요한 크기 %s" % SIZE)
		failed = true
		return
	actual = actual.get_region(region)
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
	if FileAccess.file_exists(path) and expected.load(path) == OK and expected.get_size() == region.size:
		expected.convert(Image.FORMAT_RGB8)
		if actual.get_data() == expected.get_data():
			print("기준 화면 일치 · ", label)
			return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	failed = true
	var out := OUTPUT.path_join(label)
	actual.save_png(out + "-actual.png")
	if expected.get_size() == region.size:
		var diff := Image.create_empty(region.size.x, region.size.y, false, Image.FORMAT_RGB8)
		var count := 0
		for y in region.size.y:
			for x in region.size.x:
				if expected.get_pixel(x, y) != actual.get_pixel(x, y):
					diff.set_pixel(x, y, Color.MAGENTA)
					count += 1
		diff.save_png(out + "-diff.png")
		print("달라진 픽셀 · %s · %d개" % [label, count])
	push_error("기준 화면 불일치 · " + ProjectSettings.globalize_path(out + "-actual.png"))
