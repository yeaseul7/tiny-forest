extends SceneTree

const Fixture := preload("res://tests/work_fixture.gd")
var failures := 0

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0)
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		push_error(description)

func run() -> void:
	var game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var pickup: AudioStreamPlayer = game.get_node("GatherPickup")
	var twig: Resource = game.inventory.catalog.twig
	var cell: Vector2i = game.grid.forage.find_key(twig)
	Fixture.stand_by(player, cell)
	check(work.try_start() and not pickup.playing, "채집 시작에 효과음 없음")
	work.advance(0.80)
	check(not pickup.playing, "채집 0.8초에도 효과음 없음")
	player.is_moving = true
	work.advance(0.20)
	check(not work.is_working() and not pickup.playing and game.grid.forage.has(cell), "이동 취소 시 획득음 없음")

	Fixture.stand_by(player, cell)
	check(work.try_start(), "같은 나뭇가지 채집 재시작")
	work.advance(0.99)
	check(not pickup.playing, "완료 전 획득음 대기")
	work.advance(0.01)
	check(pickup.playing and game.inventory.quantity("twig") == 1, "1초 채집 성공 직후 공통 획득음 재생")
	var popup := game.get_node_or_null("Farm/ItemPickup") as Node2D
	check(popup != null and popup.get_child(1) is Label and popup.get_child(1).text == "+1", "채집 완료 시 수량 연출 표시")
	check(popup != null and popup.find_children("*", "AudioStreamPlayer", true, false).is_empty(), "수량 연출에서 별도 보상음 중복 재생 없음")
	check(pickup.stream.resource_path == "res://assets/audio/gather/item_pickup_01.wav", "공통 획득음은 새 효과음 파일을 사용한다")
	if pickup.playing:
		await pickup.finished
	check(not game.grid.gather(cell, game.inventory) and not pickup.playing, "이미 채집한 칸에서는 획득음 없음")
	await check_crop_pickup(game, pickup)
	await Fixture.finish_scene(game)
	print("채집·수확 효과음 검증 실패 %d개" % failures)
	quit(1 if failures else 0)

func check_crop_pickup(game: Node, pickup: AudioStreamPlayer) -> void:
	var grid = game.grid
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var crop: Resource = game.inventory.catalog.spinach_seed.crop
	var dig: AudioStreamPlayer = player.get_node("CropInHand/HarvestSound")
	check(dig.bus == &"Effects" and dig.stream.resource_path == "res://assets/audio/crop_harvest.mp3", "수확 전용 효과음 연결")
	var cell: Vector2i = grid.bed_rect.get_center()
	grid.till(cell)
	grid.plant(cell, "spinach_seed")
	grid.water(cell)
	grid.rarity_rng.seed = 35
	grid.advance_growth(crop.growth_seconds)
	check(grid.harvest_id(cell) == "spinach", "일반 시금치가 수확 가능한 상태")
	Fixture.stand_by(player, cell)
	Fixture._use(game)
	check(work.is_working() and work.active_action == "harvest" and not pickup.playing, "Space로 수확 시작 시 획득음 없음")
	check(not dig.playing, "작물에 손을 뻗기 전에는 수확음 대기")
	player._physics_process(crop.harvest_seconds * 0.5)
	check(dig.playing and not pickup.playing, "맨손으로 흙에 닿을 때 수확음만 재생")
	dig.stop()
	player.refresh_visual()
	check(not dig.playing, "같은 수확 중 효과음이 끝나도 반복하지 않음")
	work.cancel()
	game.inventory.select_slot(game.inventory.quick_index("hoe"))
	Fixture._use(game)
	player._physics_process(work._duration * 0.5)
	check(dig.playing and not pickup.playing, "호미 수확도 작업 시간에 맞춰 흙 소리 재생")
	work.advance(work._duration * 0.5 - 0.01)
	check(grid.can_harvest(cell) and not pickup.playing, "수확 완료 전 획득음 없음")
	work.cancel()
	check(grid.can_harvest(cell) and not pickup.playing and not dig.playing, "취소 시 수확음 정지와 작물 보존")
	game.inventory.select_slot(0)
	Fixture._use(game)
	player._physics_process(crop.harvest_seconds * 0.5)
	check(dig.playing, "수확 재시도 시 소리 복원")
	work.advance(crop.harvest_seconds * 0.5)
	check(not dig.playing, "수확 완료 시 흙 소리 종료")
	check(pickup.playing and game.inventory.quantity("spinach") == 1, "일반 작물이 가방에 들어오는 순간 획득음 재생")
	if pickup.playing:
		await pickup.finished
	Fixture._use(game)
	check(not pickup.playing, "빈 밭에서 다시 입력해도 획득음 없음")
