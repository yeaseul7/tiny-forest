extends SceneTree

const SEASONS := ["spring", "summer", "autumn", "winter"]
const FORAGE := ["shepherds_purse", "wild_raspberry", "acorn", "silvergrass"]
var game: Node
var folder: String

func _initialize() -> void:
	run.call_deferred()

func capture(at: Vector2i, zoom: float, name_: String) -> void:
	var player = game.get_node("Farm/Player")
	var camera: Camera2D = game.get_node("Farm/Camera2D")
	player.position = game.grid.cell_center(at)
	camera.position = player.position
	camera.zoom = Vector2.ONE * zoom
	camera.force_update_scroll()
	player.refresh_visual()
	var stream = game.get_node("Farm/WorldStream")
	stream.update_focus(player.position, Vector2.ZERO)
	while not stream._queue.is_empty():
		stream._build_rows(stream._queue.front(), stream.chunk_size)
	await process_frame
	await process_frame
	RenderingServer.force_draw(false)
	assert(root.get_texture().get_image().save_png(folder.path_join(name_ + ".png")) == OK)

func run() -> void:
	folder = "res://assets/previews/undergrowth"
	if not OS.get_cmdline_user_args().is_empty():
		folder = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	root.size = root.content_scale_size
	game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.get_node("Farm/Player").set_physics_process(false)
	game.get_node("HUD").hide()
	var grid = game.grid
	grid.events.draw = func(): return 100
	var home: Vector2i = grid.bed_rect.get_center()
	for i in 3:
		var cell := home + Vector2i(i-1, -1)
		grid.till(cell)
		assert(grid.plant(cell, ["spinach_seed", "lettuce_seed", "scallion_seed"][i]))
		grid.water(cell)
	grid.advance_growth(225)
	for i in SEASONS.size():
		if i > 0:
			game.calendar.advance(game.calendar.DAY_SECONDS * game.calendar.DAYS_PER_SEASON)
		await capture(home + Vector2i.DOWN, 1.4, SEASONS[i] + "_farm")
		await capture(grid.home.position + Vector2i(9, -9), 1.32, SEASONS[i] + "_forest")
		var target: Vector2i = grid.forage.find_key(game.inventory.catalog[FORAGE[i]])
		await capture(target + Vector2i.RIGHT, 2.4, SEASONS[i] + "_forage")
	game.free()
	print("사계절 농장·숲·채집지 12장 저장 · ", folder)
	quit()
