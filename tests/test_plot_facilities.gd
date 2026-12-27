extends "res://tests/test_sprinkler.gd"

func run() -> void:
	var game = MAIN.instantiate()
	root.add_child(game)
	game.set_process(false)
	Fixture.finish_first_greeting(game)
	var grid = game.grid
	var inv = game.inventory
	var player = game.get_node("Farm/Player")
	var world = game.get_node("Farm/Sprinklers")
	player.set_physics_process(false)
	var center: Vector2i = grid.bed_rect.get_center()
	var corner: Vector2i = grid.bed_rect.position
	var other := center + Vector2i.ONE
	grid.events.draw = func(): return 100
	inv.money = 5000
	inv.progression.restore({"levels":{"farming":6}})
	for id in grid.PLOT_ITEMS:
		check(not inv.purchase(id), id + " 해금 전 구매 차단")
	inv.progression.restore({"levels":{"farming":7}})
	for id in grid.PLOT_ITEMS:
		check(inv.purchase(id), id + " 농사 7레벨 구매")
	var plain: Dictionary = grid.snapshot()
	var sprinkler := "advanced_sprinkler"
	inv.assign_slot(0, sprinkler)
	inv.select_slot(0)
	player.position = grid.cell_center(other + Vector2i.DOWN)
	Fixture.point_at(game, grid.cell_center(center))
	await process_frame
	await process_frame
	check(world.guide.visible and world.guide.allowed and world.guide.bounds.size == Vector2.ONE * grid.tile_size * 3, "급수 범위 표시")
	tap(KEY_SPACE)
	check(grid.plot_items.get(center) == sprinkler and inv.quantity(sprinkler) == 0, "Space 설치")
	for y in 3:
		for x in 3:
			var cell := corner + Vector2i(x, y)
			check(grid.till(cell) and grid.is_watered(cell), "경작 직후 3×3 급수")
	check(world.sprays.has(center), "급수 애니메이션")
	check(grid.can_move(center, center + Vector2i.LEFT), "통행 유지")
	for row in [["kidney_bean", "bamboo_stake", 40, 32], ["grape", "grape_trellis", 45, 36]]:
		var seed: String = row[0] + "_seed"
		var id: String = row[1]
		grid.season_id = inv.catalog[seed].crop.seasons[0]
		inv.assign_slot(0, id)
		inv.select_slot(0)
		check(not grid.place_plot_item(center, inv) and inv.quantity(id) == 1, "겹침 방지")
		check(grid.place_plot_item(corner, inv) and grid.plant(corner, seed), "시설과 작물 공존")
		check(grid.current_growth_seconds(corner) == inv.catalog[seed].crop.growth_seconds, "첫 성장 동일")
		grid.advance_growth(200)
		check(grid.harvest(corner) and grid.is_watered(corner) and grid.current_growth_seconds(corner) == row[3], "재급수와 재성장 단축")
		grid.advance_growth(row[3] * 0.5)
		check(grid.move_structure(id, corner, other, center, 0, inv), "시설 이동")
		check(grid.current_growth_seconds(corner) == row[2] and is_equal_approx(grid._growth_elapsed[corner], row[2] * 0.5), "성장 비율 보존")
		check(grid.move_structure(id, other, corner, center, 0, inv), "시설 복귀")
		var saved: Dictionary = grid.snapshot()
		check(grid.restore_snapshot(saved, inv.catalog) and grid.plot_items.get(corner) == id, "설치와 저장 복원")
		saved.plot_items.append(saved.plot_items[0])
		check(not grid.validate_snapshot(saved, inv.catalog), "중복 저장 거절")
		grid.advance_growth(row[3] * 0.5)
		check(grid.can_harvest(corner), "단축 시간에 성숙")
		check(grid.remove_structure(id, corner, inv, true) and inv.quantity(id) == 1, "시설 회수")
		grid.remove_crop(corner)
	grid.season_id = "spring"
	grid.events.draw = func(): return 9
	grid.events.first_harvest = true
	grid.events.strawberry_planted = true
	grid.plant(other, "strawberry_seed")
	grid.advance_growth(120)
	inv.assign_slot(0, "bird_net")
	inv.select_slot(0)
	check(grid.remove_structure(sprinkler, center, inv, true) and grid.place_plot_item(center, inv), "방조망 설치")
	var foot: Vector2 = grid.cell_center(other + Vector2i.LEFT * 3)
	grid.events.advance_bird(grid, foot, 1)
	check(grid.events.states[other] == grid.events.State.BIRD_WAIT, "대각선 보호")
	grid.move_structure("bird_net", center, corner, center, 0, inv)
	grid.events.advance_bird(grid, foot, 1)
	check(grid.events.active_bird() == other, "범위 밖 새 접근")
	grid.move_structure("bird_net", corner, center, center, 0, inv)
	check(grid.events.active_bird() == grid.events.NO_CELL and grid.can_harvest(other), "방조망으로 접근 차단")
	plain.erase("plot_items")
	check(grid.restore_snapshot(plain, inv.catalog) and grid.plot_items.is_empty(), "이전 저장 호환")
	var trellis := "grape_trellis"
	const Art := preload("res://features/farm/plot_art.gd")
	inv.add_item(trellis, 2)
	inv.assign_slot(0, trellis)
	inv.select_slot(0)
	for dx in 3:
		check(grid.place_plot_item(corner + Vector2i.RIGHT * dx, inv), "시렁 세 칸 설치")
	for dx in 3:
		var cell := corner + Vector2i.RIGHT * dx
		check(Art.texture(grid, trellis, cell) == Art.TRELLIS[[1, 3, 2][dx]], "좌우 연결")
	grid.remove_structure(trellis, corner + Vector2i.RIGHT, inv, true)
	check(Art.texture(grid, trellis, corner) == Art.TRELLIS[0], "가운데 회수 후 독립형")
	print("농사 시설 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
