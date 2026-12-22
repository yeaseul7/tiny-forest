extends SceneTree

var game: Node
var failed := false
var prefix: String
var output := "res://assets/previews/placement_trade/"

func _initialize() -> void:
	run.call_deferred()

func capture(label: String) -> void:
	await process_frame
	await process_frame
	RenderingServer.force_draw(false)
	var img := root.get_texture().get_image()
	assert(img.save_png(output + prefix + "_" + label + ".png") == OK)

func tap(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		root.push_input(event, true)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var width := int(args[0]) if args.size() > 0 else 704
	prefix = "%s_%d" % [args[1] if args.size() > 1 else "after", width]
	root.size = Vector2i(width, width * 448 / 704)
	game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	var player = game.get_node("Farm/Player")
	var grid = game.grid
	var shop = game.get_node("HUD/SeedShop")
	var bench = game.get_node("HUD/Workbench")
	await preload("res://tests/work_fixture.gd").visit_shop(game)
	await capture("dialogue")
	shop.get_node("%BuyMenu").pressed.emit()
	await capture("shop")
	shop._select("pea_seed")
	await capture("locked")
	shop._open_trade(shop.Page.SELL)
	await capture("empty_sell")
	shop._back()
	await shop._leave()
	await preload("res://tests/work_fixture.gd").leave_shop_room(game)
	player.position = grid.cell_center(grid.bed_rect.get_center())
	game.inventory.select_slot(1)
	await capture("blocked")
	player.position = grid.cell_center(Vector2i(7,7))
	player.facing = Vector2i.DOWN
	game.inventory.select_slot(1)
	await capture("allowed")
	tap(KEY_SPACE)
	player.position = grid.bench_bounds.end + Vector2.DOWN * 2
	tap(KEY_SPACE)
	await capture("workbench")
	game.inventory.progression.learned["recipe_wooden_chest"] = true
	game.inventory.add_item("wood", 24)
	game.inventory.add_item("vine", 8)
	bench.get_node("%Tabs").select("설치물")
	await process_frame
	bench._select("recipe_wooden_chest")
	bench.quantity.get_node("%Max").pressed.emit()
	await capture("batch")
	bench._make()
	bench.job.advance(bench.job.duration * 0.45)
	await capture("progress")
	game.free()
	for cherry in [false, true]:
		for front in [false, true]:
			await depth_case(cherry, front)
	quit(int(failed))

# 게임에 실제로 등록된 나무 주변에서 설치 가능한 칸만 비교한다.
func depth_case(cherry: bool, front: bool) -> void:
	game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	var grid = game.grid
	var player = game.get_node("Farm/Player")
	var view = game.get_node("Farm/FarmView")
	var bench = game.get_node("Farm/Workbench")
	var camera = game.get_node("Farm/Camera2D")
	var stream = game.get_node("Farm/WorldStream")
	if front and cherry:
		player.position = grid.cell_center(grid.home.position + Vector2i(7, -8))
		game._process(0)
	while not stream._queue.is_empty():
		stream._build_rows(stream._queue.front(), stream.chunk_size)
	var trees: Dictionary = view._trees.duplicate() if view.visible else {}
	trees.merge(view.forest_trees)
	var best := 0
	var images := {}
	var wood_images := {}
	var first := Vector2i.ZERO
	var standing := Vector2i.ZERO
	var chosen: Sprite2D
	var rotation := 0
	for key: Vector2i in trees:
		var tree: Sprite2D = trees[key]
		if (tree.texture == view.art.cherry_trees) != cherry:
			continue
		for dy in range(-2, 2):
			for dx in range(-2, 3):
				var cell := key + Vector2i(dx, dy)
				for direction in [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP]:
					for angle in [0, 1, 2, 3]:
						var actor: Vector2i = cell + direction
						var area: Rect2i = grid.workbench_footprint(cell, actor, angle)
						var center := Vector2(area.position * grid.tile_size) + Vector2(area.size * grid.tile_size) / 2.0
						var texture: Texture2D = bench._views.get_frame_texture(&"default", angle)
						var extent: Vector2 = texture.get_size() * bench.scale
						var sprite_rect := Rect2(center - extent / 2, extent)
						var delta := sprite_rect.end.y - tree.position.y
						if (delta > 0) != front or absf(delta) < 1:
							continue
						var overlap := sprite_rect.intersection(tree.transform * tree.get_rect())
						if overlap.get_area() < 35 or not grid.can_place_workbench(cell, actor, angle):
							continue
						if not images.has(tree.texture):
							images[tree.texture] = tree.texture.get_image()
						if not wood_images.has(angle):
							wood_images[angle] = texture.get_image()
						var wood: Image = wood_images[angle]
						var leaves: Image = images[tree.texture]
						var hits := 0
						for y in range(ceili(overlap.position.y), floori(overlap.end.y)):
							for x in range(ceili(overlap.position.x), floori(overlap.end.x)):
								var pt := Vector2(x + 0.5, y + 0.5)
								var a := Vector2i((pt - sprite_rect.position) / bench.scale)
								var b := Vector2i((pt - tree.position) / tree.scale - tree.offset + tree.region_rect.position)
								if wood.get_pixelv(a).a > 0.9 and leaves.get_pixelv(b).a > 0.9:
									hits += 1
						if hits > 0 and (best == 0 or absi(hits - 250) < absi(best - 250)):
							best = hits
							chosen = tree
							standing = actor
							first = cell
							rotation = angle
		if best >= 60:
			break
	var label := ("cherry" if cherry else "oak") + ("_front" if front else "_behind")
	if chosen == null:
		push_error("겹치는 설치 위치 없음 " + label)
		failed = true
	else:
		var inv = game.inventory
		inv.select_slot(inv.quick_index(grid.BENCH_ITEM))
		player.set_physics_process(false)
		player.position = grid.cell_center(standing)
		player.facing = first - standing
		player.placement.rotation_index = rotation
		bench._process(0)
		if not grid.place_workbench(first, standing, inv, rotation):
			failed = true
		camera.zoom = Vector2(2, 2)
		camera.position = chosen.position + Vector2.UP * 26
		camera.force_update_scroll()
		player.position = chosen.position + Vector2(18, 12 if front else -16)
		player.refresh_visual()
		game.process_mode = Node.PROCESS_MODE_DISABLED
		await capture(label)
		verify_occlusion(chosen, bench, front, label)
		if cherry and not front:
			for near_front: bool in [false, true]:
				player.position = chosen.position + Vector2(6, 7 if near_front else -7)
				player.refresh_visual()
				var crossing := "player_front" if near_front else "player_behind"
				await capture(crossing)
				verify_occlusion(chosen, player, near_front, crossing)
		print(label, " 지면 Y ", bench.position.y, " / ", chosen.position.y, " · 불투명 교차 픽셀 ", best)
	game.free()

func frame_image() -> Image:
	RenderingServer.force_draw(false)
	return root.get_texture().get_image()

# 불투명 원화가 실제 겹친 픽셀의 색이 앞쪽 오브젝트 단독 렌더와 같은지 확인한다.
func verify_occlusion(tree: CanvasItem, bench: CanvasItem, front: bool, label: String) -> void:
	var both := frame_image()
	bench.hide()
	var tree_only := frame_image()
	tree.hide()
	var ground := frame_image()
	bench.show()
	var bench_only := frame_image()
	tree.show()
	var compared := 0
	var wrong := 0
	var stride := maxi(1, root.size.x / 704)
	for y in range(0, both.get_height(), stride):
		for x in range(0, both.get_width(), stride):
			var leaf := tree_only.get_pixel(x, y)
			var wood := bench_only.get_pixel(x, y)
			var bg := ground.get_pixel(x, y)
			if leaf == wood or leaf == bg or wood == bg:
				continue
			compared += 1
			if both.get_pixel(x, y) != (wood if front else leaf):
				wrong += 1
	print(label, " 렌더 교차 ", compared, " · 불일치 ", wrong)
	if compared == 0 or wrong != 0:
		failed = true
