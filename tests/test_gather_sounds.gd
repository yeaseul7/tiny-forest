extends SceneTree

const Fixture := preload("res://tests/work_fixture.gd")
var failures := 0

func _initialize() -> void:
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
	pickup.stop()
	check(not game.grid.gather(cell, game.inventory) and not pickup.playing, "이미 채집한 칸에서는 획득음 없음")
	game.free()
	print("채집 효과음 검증 실패 %d개" % failures)
	quit(1 if failures else 0)
