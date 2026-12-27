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
	var dig: AudioStreamPlayer = dust.get_node("DigSound")
	var sounds := dig.stream as AudioStreamRandomizer
	check(sounds.streams_count == 3 and sounds.playback_mode == AudioStreamRandomizer.PLAYBACK_SEQUENTIAL, "흙 파는 소리 세 가지를 순서대로 사용")
	var indicator = player.get_node("WorkIndicator")
	var popup = scene.get_node("HUD/Inventory/FieldHUD/FarmingXP")
	var orb: Node2D = popup.get_node("Orb")
	var ui = scene.get_node("HUD/Inventory")
	var key: Button = ui.get_node("%SkillsButton")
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
	check(not dig.playing, "대기 중에는 경작음 없음")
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
		check(not dig.playing, "땅에 닿기 전에는 경작음 없음")
		visual.frame = 3
		check(dust.visible and dust.is_playing(), "Ground impact starts dust")
		check(dig.playing, "흙먼지와 같은 프레임에 경작음 재생")
		var hit := dig.get_stream_playback()
		check((dust.position - visual.position).is_equal_approx(entry[1] * 1.2), "흙먼지가 확대된 호미날의 타격 위치를 따른다")
		var strike := held.sprite_frames.get_frame_texture(held.animation, held.frame).get_image()
		var blade_tip := Vector2i(((dust.position - held.position) / held.scale - held.offset + Vector2(strike.get_size()) / 2.0).floor())
		var contact_pixels := strike.get_region(Rect2i(blade_tip - Vector2i.ONE, Vector2i(3, 3)))
		check(contact_pixels.get_used_rect().has_area(), "타격 시 호미날의 불투명 픽셀이 먼지 접점에 닿는다")
		dust.pause()
		dust.frame = 2
		visual.frame = 3
		check(dust.frame == 2, "Same impact frame does not restart dust")
		check(dig.get_stream_playback() == hit, "같은 타격 프레임에서 경작음 중복 재생 방지")
		visual.frame = 4
		visual.frame = 3
		check(dust.frame == 0 and dust.is_playing(), "Next swing restarts one reusable burst")
		check(dig.playing and dig.get_stream_playback() != hit, "다음 타격에서 다시 재생")
		check(work.cancel(), "Cancel active operation")
		check(not dig.playing, "경작 취소 즉시 소리 중지")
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
	check(not scene.has_node("XpSound"), "경험치 흡수 전용 효과음 제거")
	check(not popup.visible, "취소한 작업에는 경험치 알림이 없다")
	work.try_start()
	visual.pause()
	visual.frame = 3
	player._physics_process(2.0)
	check(orb.is_visible_in_tree() and progress.farming_xp == 1, "경작 완료 시 경험치를 적립하고 빛 표시")
	check(popup.get_child_count() == 1 and popup.get_child(0) == orb, "경험치 효과에는 게이지와 글자 없이 빛만 표시")
	check(not work.is_working() and not dust.visible and not dust.is_playing(), "Completion also clears dust")
	check(indicator.visible and meter.value == 1.0 and meter.theme_type_variation == &"WorkGaugeComplete", "완료하면 꽉 찬 금색 게이지 표시")
	var start: Vector2 = scene.grid.cell_center(work.work_cell) + Vector2.UP * 4
	var farm: Node2D = scene.get_node("Farm")
	check(orb.global_position.is_equal_approx(farm.get_global_transform_with_canvas() * start), "빛은 완료한 칸에서 출발")
	popup.set_process(false)
	await create_timer(0.3).timeout
	player.refresh_visual()
	check(not indicator.visible and not indicator.is_processing(), "완료 효과는 한 번만 재생한다")
	check(scene.grid.surface_at(work.work_cell) == 2, "Work completion still commits soil")
	popup._process(0.4)
	check(orb.is_visible_in_tree(), "흡수 전 빛 유지")
	var original: Vector2 = player.position
	player.position += Vector2(36, 8)
	popup._process(0.19)
	var destination: Vector2 = farm.get_global_transform_with_canvas() * (player.position + Vector2.UP * 17)
	check(orb.visible and orb.global_position.distance_to(destination) < 5, "이동 중에도 0.59초에 현재 몸통으로 접근")
	player.position = original
	popup._process(0.01)
	check(not orb.is_visible_in_tree() and not popup.is_processing(), "0.6초에 빛과 갱신이 함께 종료")
	popup._process(0.1)
	progress.record_action("water")
	progress.restore(progress.snapshot())
	check(not popup.visible, "빈 흙 급수와 저장 복원에는 알림이 없다")
	# 여러 승급을 같은 프레임에 재현하므로 필드 효과음은 재생하지 않는다.
	progress.level_up.disconnect(scene._show_level)
	progress.record_action("till", "", "", 3)
	check(progress.farming_xp == 4, "범위 경작 경험치 합산")
	progress.record_action("harvest", "spinach", "", 71)
	check(progress.level("farming") == 2 and not ui.has_node("%SkillTip"), "승급 시 필드에 문구 없음")
	progress.record_action("plant")
	check(progress.farming_xp == 290, "승급 후 새 레벨 경험치 적립")
	var cap: int = progress.skills.farming.xp_thresholds[-1]
	progress.record_action("till", "", "", cap - progress.farming_xp - 1)
	progress.record_action("harvest", "spinach")
	popup._process(0.9)
	check(progress.farming_xp == cap, "최고 레벨 상한 적용")
	popup.dismiss()
	progress.record_action("plant")
	check(not popup.visible, "최고 레벨에서는 획득 알림 없음")
	progress.record_action("chop")
	check(not popup.visible and not progress.xp.has("logging"), "벌목은 경험치 알림 없음")
	progress.record_action("gather")
	check(orb.is_visible_in_tree() and progress.xp.foraging == 1, "채집 경험치 및 빛 표시")
	popup._process(0.61)
	check(not popup.visible, "채집 경험치 흡수 완료")
	progress.record_action("place", "workbench")
	progress.record_action("expand_fence", "wooden_fence")
	check(not popup.visible, "설치 작업은 경험치 게이지를 띄우지 않음")
	progress.record_action("gather", "twig", "", 89)
	check(key.get_node("Unread").is_visible_in_tree() and orb.is_visible_in_tree(), "채집 승급 시 미확인 표시와 빛 유지")
	ui.set_inventory_open(true)
	check(not popup.visible and not popup.is_processing(), "가방이 열리면 경험치 효과 종료")
	ui.set_inventory_open(false)
	popup._process(0.7)
	check(not popup.visible and progress.xp.foraging == 90, "닫은 뒤 재생·재지급하지 않음")
	await preload("res://tests/work_fixture.gd").finish_scene(scene)
	print("Work feedback checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
