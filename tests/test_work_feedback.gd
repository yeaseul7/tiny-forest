extends SceneTree

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func run() -> void:
	root.size = Vector2i(704, 448)
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	scene.inventory.add_item("hoe")
	scene.inventory.assign_slot(0, "hoe")
	var player = scene.get_node("Farm/Player")
	var visual: AnimatedSprite2D = player.get_node("Visual")
	var held: AnimatedSprite2D = player.get_node("HeldItem")
	var dust: AnimatedSprite2D = player.get_node("HoeDust")
	var indicator = player.get_node("WorkIndicator")
	var popup = scene.get_node("HUD/Inventory/FieldHUD/FarmingXP")
	var orb: Node2D = popup.get_node("Orb")
	var gauge: Control = popup.get_node("Gauge")
	var ui = scene.get_node("HUD/Inventory")
	var key: Button = ui.get_node("%SkillsButton")
	var icon: TextureRect = popup.get_node("%Icon")
	var bar: ProgressBar = popup.get_node("%Progress")
	var progress = scene.inventory.progression
	var work = player.get_node("Tilling")
	player.set_physics_process(false)
	check(not dust.visible and not dust.is_playing(), "No dust while idle")
	check(dust.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "Dust uses nearest filter")
	check(not dust.sprite_frames.get_animation_loop(&"puff"), "Dust burst is finite")
	check(not indicator.visible and not indicator.is_processing(), "대기 중에는 게이지가 숨겨지고 재생하지 않는다")
	check(indicator.position - visual.position == Vector2(0, -50) and indicator.scale == Vector2.ONE, "기존 크기의 게이지를 확대된 머리 위에 배치한다")
	var meter: ProgressBar = indicator.get_node("%Meter")
	check(indicator.get_node("Frame").size == Vector2(22, 6), "머리 위 22×6 논리 픽셀")
	visual.pause()
	visual.frame = 3
	check(not dust.visible, "Idle animation cannot emit dust")
	for entry in [[Vector2i.DOWN, Vector2(5, 7)], [Vector2i.LEFT, Vector2(-16, 5)],
		[Vector2i.RIGHT, Vector2(17, 0)], [Vector2i.UP, Vector2(11, -8)]]:
		player.configure(scene.grid, 5.0, scene.grid.bed_rect.get_center())
		player.facing = entry[0]
		check(work.try_start(), "Start work for dust verification")
		check(indicator.visible and meter.value == 0.0, "시작하면 빈 게이지 표시")
		player._physics_process(1.0)
		check(meter.value == 0.5 and meter.value == work.progress, "호미 1초에 절반")
		check(not indicator.is_processing(), "진행률은 작업의 시간만 사용한다")
		visual.pause()
		visual.frame = 2
		check(not dust.visible, "No burst before ground impact")
		visual.frame = 3
		check(dust.visible and dust.is_playing(), "Ground impact starts dust")
		check((dust.position - visual.position).is_equal_approx(entry[1] * 1.2), "흙먼지가 확대된 호미날의 타격 위치를 따른다")
		var strike := held.sprite_frames.get_frame_texture(held.animation, held.frame).get_image()
		var blade_tip := Vector2i(((dust.position - held.position) / held.scale - held.offset + Vector2(strike.get_size()) / 2.0).floor())
		var contact_pixels := strike.get_region(Rect2i(blade_tip - Vector2i.ONE, Vector2i(3, 3)))
		check(contact_pixels.get_used_rect().has_area(), "타격 시 호미날의 불투명 픽셀이 먼지 접점에 닿는다")
		dust.pause()
		dust.frame = 2
		visual.frame = 3
		check(dust.frame == 2, "Same impact frame does not restart dust")
		visual.frame = 4
		visual.frame = 3
		check(dust.frame == 0 and dust.is_playing(), "Next swing restarts one reusable burst")
		check(work.cancel(), "Cancel active operation")
		check(not dust.visible and not dust.is_playing(), "Cancellation clears particles immediately")
		check(not indicator.visible and not indicator.is_processing() and meter.value == 0.0, "취소하면 게이지를 즉시 숨기고 초기화한다")
	work.try_start()
	visual.pause()
	visual.frame = 3
	await create_timer(0.55).timeout
	check(not dust.visible and not dust.is_playing(), "Burst automatically ends")
	check(scene.grid.can_till(player.current_cell), "Visual effects never commit terrain state")
	visual.frame = 4
	visual.frame = 3
	work.cancel()
	await create_timer(0.55).timeout
	check(not dust.visible, "No delayed burst after cancellation")
	check(not popup.visible, "취소한 작업에는 경험치 알림이 없다")
	work.try_start()
	visual.pause()
	visual.frame = 3
	player._physics_process(2.0)
	check(popup.visible and icon.texture == progress.skills.farming.icon and progress.farming_xp == 1, "경작 완료 시 경험치를 적립하고 농사 아이콘 표시")
	check(popup.find_children("*", "Label", true, false).is_empty() and not bar.show_percentage, "경험치 알림에 획득량과 퍼센트를 표시하지 않음")
	check(not work.is_working() and not dust.visible and not dust.is_playing(), "Completion also clears dust")
	check(indicator.visible and meter.value == 1.0 and meter.theme_type_variation == &"WorkGaugeComplete", "완료하면 꽉 찬 금색 게이지 표시")
	var start: Vector2 = scene.grid.cell_center(work.work_cell) + Vector2.UP * 4
	var farm: Node2D = scene.get_node("Farm")
	check(orb.global_position.is_equal_approx(farm.get_global_transform_with_canvas() * start), "빛은 완료한 칸에서 출발")
	check(not gauge.visible and bar.ratio == 0, "작업 완료 직후 경험치 적립과 게이지 표시 시점 분리")
	popup.set_process(false)
	await create_timer(0.3).timeout
	player.refresh_visual()
	check(not indicator.visible and not indicator.is_processing(), "완료 효과는 한 번만 재생한다")
	check(scene.grid.surface_at(work.work_cell) == 2, "Work completion still commits soil")
	popup._process(0.4)
	check(orb.is_visible_in_tree() and gauge.is_visible_in_tree() and bar.ratio == 0, "흡수 전에는 기존 진행도를 유지")
	check(gauge.get_global_rect().end.x < key.get_global_rect().position.x and absf(gauge.get_global_rect().get_center().y - key.get_global_rect().get_center().y) <= 1, "작업 게이지와 분리해 K 버튼의 왼쪽에 표시")
	var original: Vector2 = player.position
	player.position += Vector2(36, 8)
	popup._process(0.19)
	var destination: Vector2 = farm.get_global_transform_with_canvas() * (player.position + Vector2.UP * 17)
	check(orb.visible and orb.global_position.distance_to(destination) < 5 and bar.ratio == 0, "이동 중에도 0.59초에 현재 몸통으로 접근")
	player.position = original
	popup._process(0.01)
	check(not orb.visible and is_zero_approx(bar.ratio), "0.6초에 빛이 사라지고 게이지 채우기 시작")
	popup._process(0.13)
	check(is_equal_approx(bar.ratio, 0.5 / 288), "게이지가 경험치에 맞춰 부드럽게 차오름")
	popup._process(0.13)
	check(is_equal_approx(bar.ratio, 1.0 / 288), "현재 레벨 구간에서 얻은 만큼 채운다")
	popup._process(1.4)
	check(not popup.visible and not popup.is_processing(), "표시가 끝나면 갱신을 중지한다")
	progress.record_action("water")
	progress.restore(progress.snapshot())
	check(not popup.visible, "빈 흙 급수와 저장 복원에는 알림이 없다")
	# 여러 승급을 같은 프레임에 재현하므로 필드 효과음은 재생하지 않는다.
	progress.level_up.disconnect(scene._show_level)
	progress.record_action("till", "", "", 3)
	popup._process(0.9)
	check(progress.farming_xp == 4 and is_equal_approx(bar.ratio, 4.0 / 288), "범위 경작은 합산한 경험치를 게이지에 반영")
	progress.record_action("harvest", "spinach", "", 71)
	popup._process(0.9)
	check(progress.level("farming") == 2 and bar.ratio == 1.0, "승급 시에는 직전 구간을 모두 채운다")
	progress.record_action("plant")
	popup._process(0.9)
	check(is_equal_approx(bar.ratio, 2.0 / 840), "승급 후 새 레벨 구간으로 전환")
	var cap: int = progress.skills.farming.xp_thresholds[-1]
	progress.record_action("till", "", "", cap - progress.farming_xp - 1)
	progress.record_action("harvest", "spinach")
	popup._process(0.9)
	check(progress.farming_xp == cap and bar.ratio == 1.0, "최고 레벨에 도달하면 상한까지만 적립하고 게이지를 채움")
	popup.dismiss()
	progress.record_action("plant")
	check(not popup.visible, "최고 레벨에서는 획득 알림 없음")
	progress.record_action("chop")
	check(not popup.visible and not progress.xp.has("logging"), "벌목은 경험치 알림 없음")
	for sample in [["gather", "foraging", 1, 1.0 / 90]]:
		progress.record_action(sample[0])
		popup._process(0.9)
		check(popup.visible and icon.texture == progress.skills[sample[1]].icon, "%s 작업의 분야 아이콘" % sample[1])
		check(progress.xp[sample[1]] == sample[2] and is_equal_approx(bar.ratio, sample[3]), "%s 실제 적립량과 진행도" % sample[1])
		popup.dismiss()
	progress.record_action("place", "workbench")
	progress.record_action("expand_fence", "wooden_fence")
	check(not popup.visible, "설치 작업은 경험치 게이지를 띄우지 않음")
	progress.record_action("gather", "twig", "", 89)
	popup._process(0.7)
	var level_tip: Button = ui.get_node("%SkillTip")
	check(level_tip.visible and not gauge.get_global_rect().intersects(level_tip.get_global_rect()), "승급 문구와 게이지를 분리")
	for zoom in [1.0, 1.125, 1.25]:
		ui.set_ui_scale(zoom)
		for i in 3:
			await process_frame
		popup._process(0)
		check(gauge.is_visible_in_tree() and not gauge.get_global_rect().intersects(ui.quick_bar.get_global_rect()) and not gauge.get_global_rect().intersects(level_tip.get_global_rect()), "배율 %s에서 퀵슬롯·승급 알림과 겹치지 않음" % zoom)
	ui.set_ui_scale(1.0)
	ui.set_inventory_open(true)
	check(not popup.visible and not popup.is_processing(), "가방이 열리면 경험치 효과 종료")
	ui.set_inventory_open(false)
	check(not popup.visible and progress.xp.foraging == 90, "닫은 뒤 재생·재지급하지 않음")
	await preload("res://tests/work_fixture.gd").finish_scene(scene)
	print("Work feedback checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
