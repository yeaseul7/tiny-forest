extends SceneTree

const SEASONS := ["spring", "summer", "autumn", "winter"]
const WILD := ["shepherds_purse", "wild_raspberry", "acorn", "silvergrass"]
const COMMON := ["spinach"]
const OUT := "res://assets/previews/level_one"
var game: Node

func _initialize() -> void:
	run.call_deferred()

func capture(label: String) -> void:
	await process_frame
	game.get_node("Farm/Camera2D").force_update_scroll()
	game._process(0)
	var stream = game.get_node("Farm/WorldStream")
	while not stream._queue.is_empty():
		stream._build_rows(stream._queue.front(), stream.chunk_size)
	await process_frame
	RenderingServer.force_draw(false)
	assert(root.get_texture().get_image().save_png(OUT.path_join(label + ".png")) == OK)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.size = root.content_scale_size
	game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.get_node("Farm/Camera2D").zoom = Vector2.ONE * 2.0
	var player = game.get_node("Farm/Player")
	player.set_physics_process(false)
	var grid = game.grid
	game.grid.events.draw = func(): return 100
	var center: Vector2i = grid.bed_rect.get_center()
	game.calendar.advance(15 * game.calendar.DAY_SECONDS)
	for i in SEASONS.size():
		if i > 0:
			game.calendar.advance(game.calendar.DAY_SECONDS * game.calendar.DAYS_PER_SEASON)
		var seeds := COMMON.duplicate()
		for seed_id in game.inventory.SHOP.seasonal_seed_order[SEASONS[i]]:
			if game.inventory.required_level(seed_id) == 1:
				seeds.append(String(game.inventory.catalog[seed_id].crop.id))
		for j in seeds.size():
			var cell: Vector2i = grid.bed_rect.position + Vector2i(j % 3, floori(j / 3.0))
			grid.remove_crop(cell)
			grid.till(cell)
			assert(grid.plant(cell, seeds[j] + "_seed"))
			grid.water(cell)
		grid.rarity_rng.seed = 200
		grid.advance_growth(120)
		game.get_node("HUD/Calendar").present(game.calendar)
		player.position = grid.cell_center(center + Vector2i(0, 2))
		player.facing = Vector2i.UP
		player.refresh_visual()
		game._process(0)
		await capture(SEASONS[i] + "-crops")
		var item: Resource = game.inventory.catalog[WILD[i]]
		var closest = null
		for cell: Vector2i in grid.forage:
			if grid.forage[cell] == item and (closest == null or cell.distance_squared_to(center) < closest.distance_squared_to(center)):
				closest = cell
		if closest == null:
			push_error(SEASONS[i] + " 제철 채집물 없음")
			quit(1)
			return
		var target: Vector2i = closest
		player.position = grid.cell_center(target) + Vector2.RIGHT * grid.tile_size * 0.92
		player.facing = Vector2i.LEFT
		player.refresh_visual()
		player.get_node("Tilling").select_cell(target)
		game._process(0)
		await capture(SEASONS[i] + "-forage")
		if i == 0:
			var shop = game.get_node("HUD/SeedShop")
			await shop._enter()
			shop._open_trade(shop.Page.BUY)
			await capture("seed_shop_after")
			shop._back()
			await shop._leave()
		print("캡처 완료 · %s %s" % [SEASONS[i], target])
	game.free()
	await create_timer(0.15).timeout
	quit()
