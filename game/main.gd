extends Node2D

const FarmGrid = preload("res://features/farm/farm_grid.gd")
const Inventory = preload("res://features/inventory/inventory.gd")

@export var settings: Resource = preload("res://config/default_settings.tres")
var grid: RefCounted
var inventory: RefCounted
var _zoom_multiplier := 1.0
var _camera_initialized := false

func _ready() -> void:
	grid = FarmGrid.new(Vector2i(settings.farm_width, settings.farm_height), settings.tile_size, settings.bed_size, settings.inventory_settings)
	$Farm/FarmView.configure(grid)
	inventory = Inventory.new(settings.inventory_settings)
	inventory.changed.connect(_refresh_balance)
	_refresh_balance()
	$Farm/Player/Tilling.target_changed.connect($Farm/FarmView.show_work_target)
	$Farm/Player.configure(grid, settings.tiles_per_second, grid.size / 2, settings.bare_hands)
	$Farm/Player.bind_inventory(inventory, settings.bare_hands)
	$HUD/Inventory.configure(inventory, $Farm/Player)
	$HUD/SeedShop.configure(inventory, $Farm/Player)
	$HUD/PestGame.configure(grid, $Farm/Player)
	get_viewport().size_changed.connect(_frame_bed)
	_frame_bed()

func _refresh_balance() -> void:
	%Balance.text = "%d원" % inventory.money

func _unhandled_input(event: InputEvent) -> void:
	if $Farm/Player.shop_open or $Farm/Player.pest_game_open:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_multiplier = clampf(_zoom_multiplier * 1.15, 0.5, 1.5)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_multiplier = clampf(_zoom_multiplier / 1.15, 0.5, 1.5)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			var local := $Farm.make_input_local(event) as InputEventMouseButton
			$Farm/Player/Tilling.select_cell(grid.cell_at(local.position))
		else:
			return
		get_viewport().set_input_as_handled()

func _frame_bed(delta: float = 0.0) -> void:
	var camera: Camera2D = $Farm/Camera2D
	var view := get_viewport_rect().size
	# 조작 안내와 퀵슬롯이 차지하는 화면 픽셀은 카메라 배율에 관계없이 남겨 둔다.
	var safe := Rect2(Vector2(16, 42), (view - Vector2(32, 114)).max(Vector2.ONE))
	var foot: Vector2 = $Farm/Player.displayed_foot
	var tile: float = grid.tile_size
	var player_bounds := Rect2(foot - Vector2(0.5, 1.4) * tile, Vector2(1.0, 1.65) * tile)
	# 울타리 주변 초지와 남쪽 오솔길 첫 굽이가 퀵슬롯 위에 보이게 한다.
	var farm_frame: Rect2 = $Farm/FarmView.fence_bounds.grow_individual(tile * 0.5, tile * 0.3, tile * 0.5, tile * 1.4)
	if grid.shop_bounds.has_area():
		farm_frame = farm_frame.merge(grid.shop_bounds.grow(tile * 0.4))
	var subject := farm_frame.merge(player_bounds)
	var fit := minf(safe.size.x / subject.size.x, safe.size.y / subject.size.y)
	var zoom_factor := minf(4.0, fit) * _zoom_multiplier
	var center := (subject.get_center() + (view * 0.5 - safe.get_center()) / zoom_factor)
	var weight := 1.0 if not _camera_initialized else 1.0 - exp(-8.0 * delta)
	var next_zoom := camera.zoom.lerp(Vector2.ONE * zoom_factor, weight)
	var next_center := camera.position.lerp(center, weight)
	_camera_initialized = true
	if camera.zoom != next_zoom or camera.position != next_center:
		camera.zoom = next_zoom
		camera.position = next_center
		camera.force_update_scroll()
		$Farm/FarmView.queue_redraw()

func _process(delta: float) -> void:
	grid.advance_growth(delta)
	_frame_bed(delta)
	$Farm/FarmView.update_scenery_depth($Farm/Player.displayed_foot.y)
	var cell: Vector2i = $Farm/Player/Tilling.selected_cell
	$HUD/Position.text = ""
	if grid.is_farmland(cell):
		var soil_state := "미경작 · 마른 흙" if grid.can_till(cell) else ("경작 · 젖은 흙" if grid.is_watered(cell) else "경작 · 마른 흙")
		$HUD/Position.text = "대상 (%d, %d) · %s" % [cell.x, cell.y, soil_state]
		var crop: Resource = grid.planted_crop(cell)
		if crop != null:
			var status: String = crop.STAGE_NAMES[grid.growth_stage(cell)] if grid.is_watered(cell) else "물 필요"
			$HUD/Position.text += " · %s %s" % [crop.display_name, status]
		if grid.is_fertilized(cell):
			$HUD/Position.text += " · 비료 완료"
	var work = $Farm/Player/Tilling
	if $Farm/Player.shop_open or $Farm/Player.pest_game_open:
		$HUD/WorkStatus.text = ""
	elif not $Farm/Player.inventory_open and grid.at_shop_door($Farm/Player.position):
		$HUD/WorkStatus.text = "Space · 농장 상점 열기"
	else:
		$HUD/WorkStatus.text = work.message if work.is_working() else work.action_hint()

