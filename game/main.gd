extends Node2D

const FarmGrid = preload("res://features/farm/farm_grid.gd")
const Inventory = preload("res://features/inventory/inventory.gd")

@export var settings: Resource = preload("res://config/default_settings.tres")
var grid: RefCounted
var inventory: RefCounted

func _ready() -> void:
	grid = FarmGrid.new(Vector2i(settings.farm_width, settings.farm_height), settings.tile_size, settings.bed_size)
	$Farm/FarmView.configure(grid)
	inventory = Inventory.new(settings.inventory_settings)
	$Farm/Player.configure(grid, settings.tiles_per_second, grid.size / 2, settings.bare_hands)
	$Farm/Player.bind_inventory(inventory, settings.bare_hands)
	$HUD/Inventory.configure(inventory, $Farm/Player)
	get_viewport().size_changed.connect(_frame_bed)
	_frame_bed()

func _frame_bed() -> void:
	var camera: Camera2D = $Farm/Camera2D
	var view := get_viewport_rect().size
	# 조작 안내와 퀵슬롯이 차지하는 화면 픽셀은 카메라 배율에 관계없이 남겨 둔다.
	var safe := Rect2(Vector2(16, 42), (view - Vector2(32, 114)).max(Vector2.ONE))
	var foot: Vector2 = $Farm/Player.position
	var tile: float = grid.tile_size
	var player_bounds := Rect2(foot - Vector2(0.5, 1.0) * tile, Vector2(1.0, 1.25) * tile)
	var subject: Rect2 = $Farm/FarmView.fence_bounds.merge(player_bounds)
	var fit := minf(safe.size.x / subject.size.x, safe.size.y / subject.size.y)
	var zoom_factor := minf(4.0, floorf(fit)) if fit >= 1.0 else fit
	var center := (subject.get_center() + (view * 0.5 - safe.get_center()) / zoom_factor).snapped(Vector2.ONE / zoom_factor)
	if camera.zoom != Vector2.ONE * zoom_factor or camera.position != center:
		camera.zoom = Vector2.ONE * zoom_factor
		camera.position = center
		camera.force_update_scroll()
		$Farm/FarmView.queue_redraw()

func _process(_delta: float) -> void:
	_frame_bed()
	$Farm/FarmView.update_scenery_depth($Farm/Player.position.y)
	var cell: Vector2i = $Farm/Player.occupied_cell()
	$HUD/Position.text = "Tile (%d, %d)   Reached (%d, %d)" % [cell.x, cell.y, $Farm/Player.current_cell.x, $Farm/Player.current_cell.y]
	var work = $Farm/Player/Tilling
	$HUD/WorkStatus.text = work.message + ("  %d%%" % roundi(work.progress * 100) if work.is_working() else "")

