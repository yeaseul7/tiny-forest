extends SceneTree

const SEEDS := ["lettuce_seed", "scallion_seed", "minari_seed"]
const OUT := "res://assets/previews/common_regrowth/"
var game: Node
var cells: Array[Vector2i] = []
var failed := false

func _initialize() -> void:
	run.call_deferred()

func capture(label: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var screen := root.get_texture().get_image()
	if screen.save_png(OUT + label + ".png") != OK:
		failed = true

func run() -> void:
	root.size = Vector2i(704, 448)
	game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	var grid = game.grid
	grid.events.draw = func(): return 100
	grid.rarity_rules = grid.rarity_rules.duplicate()
	grid.rarity_rules.unfertilized_percent = 0
	var player = game.get_node("Farm/Player")
	player.set_physics_process(false)
	player.position = grid.cell_center(grid.bed_rect.get_center() + Vector2i.DOWN * 2)
	player.refresh_visual()
	for i in SEEDS.size():
		var cell: Vector2i = grid.bed_rect.position + Vector2i(i, 1)
		cells.append(cell)
		grid.till(cell)
		grid.plant(cell, SEEDS[i])
		grid.water(cell)
	grid.advance_growth(90.0)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	await capture("01_mature")
	for cycle in range(1, 3):
		for cell in cells:
			grid.harvest(cell)
		await capture("%02d_cut" % (cycle * 3 - 1))
		for cell in cells:
			if grid.planted_crop(cell) != null:
				grid.water(cell)
		grid.advance_growth(15.0)
		await capture("%02d_growing" % (cycle * 3))
		grid.advance_growth(30.0)
		await capture("%02d_mature" % (cycle * 3 + 1))
	game.free()
	quit(int(failed))
