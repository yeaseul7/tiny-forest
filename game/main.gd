extends Node2D

const FarmGrid = preload("res://features/farm/farm_grid.gd")
const Inventory = preload("res://features/inventory/inventory.gd")

@export var settings: Resource = preload("res://config/default_settings.tres")
var grid: RefCounted
var inventory: RefCounted

func _ready() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		$SpringMusic.play()
	grid = FarmGrid.new(Vector2i(settings.farm_width, settings.farm_height), settings.tile_size, settings.bed_size, settings.inventory_settings, settings.world_seed, settings.world_layout)
	$Farm/FarmView.configure(grid)
	inventory = Inventory.new(settings.inventory_settings)
	$Farm/Chests.configure(grid, $Farm/Player, inventory)
	$Farm/FarmView.visibility_changed.connect(func(): $Farm/Chests.set_loaded($Farm/FarmView.visible))
	$Farm/Chests.notice.connect(_show_notice)
	inventory.produce_spoiled.connect(_show_spoilage)
	$HUD/Spoilage/Timer.timeout.connect($HUD/Spoilage.hide)
	grid.forage_gathered.connect($Farm/FarmView.show_forage_pickup)
	$Farm/Player/Tilling.wood_collected.connect($Farm/FarmView.show_wood_pickup)
	$Farm/Player.tree_grip_changed.connect($Farm/FarmView.show_tree_grip)
	$Farm/Player/Tilling.axe_struck.connect($Farm/FarmView.show_axe_hit)
	$Farm/Player/Tilling.tillable_changed.connect($Farm/FarmView.show_tillable_cells)
	$Farm/Player/Tilling.rare_harvested.connect($Farm/FarmView.show_rare_harvest)
	$Farm/Player/Tilling.target_changed.connect($Farm/FarmView.show_work_target)
	$Farm/Player.configure(grid, settings.tiles_per_second, grid.size / 2, settings.bare_hands)
	$Farm/Player.bind_inventory(inventory, settings.bare_hands)
	$HUD/Storage.configure($Farm/Player, inventory, $Farm/Chests)
	$HUD/Storage.visibility_changed.connect(_update_farm_hud)
	$HUD/Inventory.configure(inventory, $Farm/Player)
	$HUD/Inventory.panel.visibility_changed.connect(_update_farm_hud)
	$HUD/Workbench.configure(inventory, $Farm/Player)
	$HUD/Workbench.visibility_changed.connect(_update_farm_hud)
	inventory.progression.level_up.connect(_show_level)
	$HUD/LevelNotice/Timer.timeout.connect($HUD/LevelNotice.hide)
	$HUD/SeedShop.configure(inventory, $Farm/Player)
	$HUD/SeedShop.visibility_changed.connect(_update_farm_hud)
	$HUD/PestGame.configure(grid, $Farm/Player, inventory)
	$HUD/PestGame.visibility_changed.connect(_update_farm_hud)
	_set_starting_zoom()
	get_viewport().size_changed.connect(_follow_player)
	_follow_player()
	if grid.size != grid.home.size:
		$Farm/WorldStream.configure(grid, $Farm/FarmView)
	$Farm/Forage.configure(grid, $Farm/FarmView, $Farm/WorldStream, $Farm/Player, inventory.catalog)

func _show_notice(text: String) -> void:
	$HUD/Spoilage.text = text
	$HUD/Spoilage.show()
	$HUD/Spoilage/Timer.start()

func _show_spoilage(counts: Dictionary[String, int]) -> void:
	var first: String = counts.keys()[0]
	var name_text: String = inventory.catalog[first].display_name
	if counts.size() > 1:
		name_text += " 외 %d종" % (counts.size() - 1)
	var total := 0
	for amount in counts.values():
		total += amount
	_show_notice("%s %d개가 상했어요" % [name_text, total])

func _update_farm_hud() -> void:
	var world_visible: bool = not ($HUD/Storage.visible or $HUD/SeedShop.visible or $HUD/PestGame.visible or $HUD/Workbench.visible)
	for control in [$HUD/Position, $HUD/WorkStatus, $HUD/Inventory]:
		control.visible = world_visible
	$HUD/Controls.visible = world_visible and not $HUD/Inventory.panel.visible

func _unhandled_input(event: InputEvent) -> void:
	if $Farm/Player.interaction_blocked:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var local := $Farm.make_input_local(event) as InputEventMouseButton
		$Farm/Player/Tilling.select_cell(grid.cell_at(local.position))
		get_viewport().set_input_as_handled()

func _set_starting_zoom() -> void:
	var tile: float = grid.tile_size
	var farm_frame: Rect2 = $Farm/FarmView.fence_bounds.grow_individual(tile * 0.5, tile * 0.3, tile * 0.5, tile * 1.4)
	if grid.shop_bounds.has_area():
		farm_frame = farm_frame.merge(grid.shop_bounds.grow(tile * 0.4))
	var available := (get_viewport_rect().size - Vector2(32, 114)).max(Vector2.ONE)
	var fit := available / farm_frame.size
	$Farm/Camera2D.zoom = Vector2.ONE * minf(4.0, minf(fit.x, fit.y))

func _follow_player() -> void:
	var camera: Camera2D = $Farm/Camera2D
	# 걸음이나 작업 프레임에 따라 흔들리지 않도록 발에서 반 칸 위의 몸통을 따라간다.
	var center: Vector2 = $Farm/Player.position + Vector2.UP * grid.tile_size * 0.5
	if grid.size != grid.home.size:
		var half_view := get_viewport_rect().size / (2.0 * camera.zoom)
		var world_size: Vector2 = Vector2(grid.size) * grid.tile_size
		var margin := half_view.min(world_size * 0.5)
		center = center.clamp(margin, world_size - margin)
	if camera.position != center:
		camera.position = center
		camera.force_update_scroll()
		$Farm/FarmView.queue_redraw()

func _process(delta: float) -> void:
	inventory.advance_storage(delta, grid.chests)
	grid.advance_growth(delta)
	grid.advance_tree_cooldowns(delta)
	_follow_player()
	if grid.size != grid.home.size:
		$Farm/WorldStream.update_focus($Farm/Player.displayed_foot, $Farm/Player.input_direction())
	$Farm/FarmView.update_scenery_depth($Farm/Player.displayed_foot.y)
	var cell: Vector2i = $Farm/Player/Tilling.selected_cell
	$HUD/Position.text = ""
	if grid.is_farmland(cell):
		var soil_state := "미경작 · 마른 흙" if grid.can_till(cell) else ("경작 · 젖은 흙" if grid.is_watered(cell) else "경작 · 마른 흙")
		$HUD/Position.text = "대상 (%d, %d) · %s" % [cell.x, cell.y, soil_state]
		var crop: Resource = grid.planted_crop(cell)
		if crop != null:
			var status: String = crop.STAGE_NAMES[grid.growth_stage(cell)] if grid.is_watered(cell) else "물 필요"
			$HUD/Position.text += " · %s %s" % [crop.rare_display_name if grid.is_rare(cell) else crop.display_name, status]
		if grid.is_fertilized(cell):
			$HUD/Position.text += " · 비료 완료"
	var work = $Farm/Player/Tilling
	var player = $Farm/Player
	var prompt := ""
	if not player.interaction_blocked and not player.is_moving and not work.is_working():
		if grid.chests.has(player.occupied_cell() + player.facing):
			prompt = "Space · 나무 상자 열기"
		elif grid.can_harvest(cell):
			prompt = "Space · 수확"
		elif inventory.selected_id() == grid.Chest.ITEM:
			prompt = "Space · 나무 상자 설치"
		elif grid.at_workbench(player.position):
			prompt = "Space · 제작대"
		elif grid.at_shop_door(player.position):
			prompt = "Space · 농장 상점 열기"
		elif grid.tree_feet.has(cell):
			prompt = work.action_hint()
		elif grid.forage.has(cell) or (cell == work.NO_CELL and grid.forage.has(player.occupied_cell())):
			prompt = work.action_hint()
	$HUD/WorkStatus.text = prompt

func _show_level(id: String, level: int) -> void:
	var skill: Resource = inventory.progression.skills[id]
	var names: PackedStringArray = inventory.unlock_names(id, level)
	var line := "%s 숙련도 Lv.%d 달성!" % [skill.title, level]
	if inventory.bag_reward_slots(id, level) > 0:
		line += "\n소지품 +%d칸" % inventory.bag_reward_slots(id, level)
	if not names.is_empty():
		line += "\n상점 구매 해금 · " + " · ".join(names)
	$HUD/LevelNotice/Text.text = line
	$HUD/LevelNotice/Icon.texture = skill.icon
	$HUD/LevelNotice.show()
	$HUD/LevelNotice/Chime.play()
	$HUD/LevelNotice/Timer.start()
