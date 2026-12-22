extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func capture(label: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var args := OS.get_cmdline_user_args()
	var prefix: String = args[0] if not args.is_empty() else "after"
	root.get_texture().get_image().save_png("res://assets/previews/limits_%s_%s.png" % [prefix, label])

func run() -> void:
	root.size = Vector2i(704, 448)
	var scene = preload("res://game/main.tscn").instantiate()
	root.add_child(scene)
	await preload("res://tests/work_fixture.gd").visit_shop(scene)
	var shop = scene.get_node("HUD/SeedShop")
	shop.get_node("%BuyMenu").pressed.emit()
	scene.inventory.add_item("hoe")
	scene.inventory.money = 10000
	shop.categories.select("도구")
	shop._select("hoe")
	scene.inventory.changed.emit()
	await capture("shop")
	shop._back()
	await shop._leave()
	await preload("res://tests/work_fixture.gd").leave_shop_room(scene)
	scene.inventory.add_item("hoe", 2)
	scene.inventory.add_item("spinach_seed", 120)
	scene.get_node("HUD/Inventory").set_inventory_open(true)
	await capture("bag")
	scene.free()
	quit()
