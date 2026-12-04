extends Node2D

signal open_requested(cell: Vector2i)
signal notice(text: String)
const FRAMES := preload("res://assets/structures/chest_frames.tres")
const CLOSED := preload("res://assets/structures/chest_closed.png")
const Guide := preload("res://features/world/placement_guide.gd")
const BUNDLE := preload("res://assets/structures/twig_bundle.png")
const NONE := Vector2i(-1, -1)
var grid: RefCounted
var player: Node2D
var inventory: RefCounted
var sprites: Dictionary[Vector2i, AnimatedSprite2D] = {}
var bundle_sprites: Dictionary[Vector2i, Sprite2D] = {}
var _loaded := true
var _standing := NONE
var _occupied := false
var _allowed := false
var _guide := Guide.new()
var preview := Sprite2D.new()
var _last_target := NONE
var _last_item := ""

func configure(model: RefCounted, actor: Node2D, items: RefCounted) -> void:
	grid = model
	player = actor
	inventory = items
	preview.texture = CLOSED
	preview.hide()
	add_child(_guide)
	_guide.hide()
	add_child(preview)
	grid.workbench_placed.connect(_invalidate)
	grid.tree_collisions_changed.connect(_invalidate)
	grid.boundary_changed.connect(_invalidate)
	grid.chests_changed.connect(_sync_sprites)
	_sync_sprites()

func set_loaded(loaded: bool) -> void:
	_loaded = loaded
	_sync_sprites()

func _sync_sprites() -> void:
	for cell: Vector2i in sprites.keys():
		if not _loaded or not grid.chests.has(cell):
			remove_child(sprites[cell])
			sprites[cell].queue_free()
			sprites.erase(cell)
	for cell: Vector2i in bundle_sprites.keys():
		if not _loaded or not grid.bundles.has(cell):
			remove_child(bundle_sprites[cell])
			bundle_sprites[cell].queue_free()
			bundle_sprites.erase(cell)
	_invalidate()
	if not _loaded:
		return
	for cell: Vector2i in grid.bundles:
		if not bundle_sprites.has(cell):
			var bundle := Sprite2D.new()
			bundle.texture = BUNDLE
			bundle.offset = -inventory.catalog[grid.BUNDLE_ITEM].placement.foot_offset(BUNDLE.get_height())
			bundle.position = grid.cell_center(cell) - bundle.offset
			add_child(bundle)
			bundle_sprites[cell] = bundle
	for cell: Vector2i in grid.chests:
		if sprites.has(cell):
			continue
		var sprite := AnimatedSprite2D.new()
		sprite.sprite_frames = FRAMES
		sprite.animation = &"open"
		sprite.offset = -grid.CRATE.placement.foot_offset(CLOSED.get_height())
		sprite.position = _foot(cell) - sprite.offset
		add_child(sprite)
		sprites[cell] = sprite

func _foot(cell: Vector2i) -> Vector2:
	return grid.cell_center(cell) + grid.CRATE.placement.draw_offset

func _invalidate() -> void:
	_last_target = NONE

func _process(_delta: float) -> void:
	if player == null:
		return
	var id: String = inventory.selected_id()
	preview.visible = id in [grid.Chest.ITEM, grid.BUNDLE_ITEM] and not player.interaction_blocked and not player.is_moving
	_guide.visible = preview.visible
	if not preview.visible:
		_invalidate()
		return
	var standing: Vector2i = player.occupied_cell()
	var target: Vector2i = standing + player.facing
	var occupied: bool = grid.workbench_cell_occupied(target)
	preview.texture = CLOSED if id == grid.Chest.ITEM else BUNDLE
	preview.position = _foot(target) if id == grid.Chest.ITEM else grid.cell_center(target)
	if id != _last_item or target != _last_target or standing != _standing or occupied != _occupied:
		_last_item = id
		_last_target = target
		_standing = standing
		_occupied = occupied
		_allowed = grid.can_place_shape(inventory.catalog[id].placement, target, standing)
		preview.self_modulate = Color(Guide.ALLOWED if _allowed else Guide.BLOCKED, 0.58)
		_guide.present(inventory.catalog[id].placement.area(target, standing), grid.tile_size, _allowed)

func _input(event: InputEvent) -> void:
	if player == null or player.interaction_blocked or player.is_moving or player.get_node("Tilling").is_working():
		return
	if not event.is_action_pressed("use_tool") or event.is_echo():
		return
	var standing: Vector2i = player.occupied_cell()
	var target: Vector2i = standing + player.facing
	if grid.chests.has(target):
		open_requested.emit(target)
	elif grid.bundles.has(target):
		if not grid.unpack_bundle(target, inventory):
			notice.emit(tr("나뭇가지 100개를 담을 공간이 부족해요."))
	elif inventory.selected_id() == grid.Chest.ITEM:
		grid.place_chest(target, standing, inventory)
	elif inventory.selected_id() == grid.BUNDLE_ITEM:
		grid.place_bundle(target, standing, inventory)
	else:
		return
	get_viewport().set_input_as_handled()
