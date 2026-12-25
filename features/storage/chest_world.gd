extends Node2D

const ObjectLight := preload("res://features/farm/object_light.gd")
const GroundShadow := preload("res://features/farm/ground_shadow.gd")

signal open_requested(cell: Vector2i)
signal bundle_unpacked
signal notice(text: String)
const FRAMES := preload("res://assets/structures/chest_frames.tres")
const EXPANDED_FRAMES := preload("res://assets/structures/chest_expanded_frames.tres")
const FACING_ANIMATIONS: Array[StringName] = [&"open", &"open_west", &"open_north", &"open_east"]
const Guide := preload("res://features/world/placement_guide.gd")
const BUNDLE := preload("res://assets/structures/twig_bundle.png")
const Fire := preload("res://features/storage/campfire_view.gd")
var fire_sprites: Dictionary[Vector2i, Fire] = {}
var firelight := 0.0
const BLOCK := preload("res://assets/structures/chopping_block.png")
const NONE := Vector2i(-1, -1)
var grid: RefCounted
var player: Node2D
var inventory: RefCounted
var sprites: Dictionary[Vector2i, AnimatedSprite2D] = {}
var bundle_sprites: Dictionary[Vector2i, Sprite2D] = {}
var block_sprites: Dictionary[Vector2i, Sprite2D] = {}
var _loaded := true
var _standing := NONE
var _occupied := false
var _allowed := false
var _guide := Guide.new()
var preview := Sprite2D.new()
var _last_target := NONE
var _last_item := ""

func configure(model: RefCounted, actor: Node2D, items: RefCounted, ground: Node2D) -> void:
	grid = model
	player = actor
	inventory = items
	preview.hide()
	ground.add_child(_guide)
	_guide.hide()
	add_child(preview)
	player.placement.preview_cleared.connect(_clear_preview)
	player.placement.rotated.connect(_update_preview)
	grid.workbench_changed.connect(_invalidate)
	grid.tree_collisions_changed.connect(_invalidate)
	grid.boundary_changed.connect(_invalidate)
	grid.chests_changed.connect(_sync_sprites)
	_sync_sprites()

func set_loaded(loaded: bool) -> void:
	_loaded = loaded
	_sync_sprites()

static func frames_for(chest: RefCounted) -> SpriteFrames:
	return EXPANDED_FRAMES if chest.is_expanded() else FRAMES

func _sync_sprites() -> void:
	for cell: Vector2i in fire_sprites.keys():
		if not _loaded or not grid.campfires.has(cell):
			fire_sprites[cell].queue_free()
			fire_sprites.erase(cell)
	if _loaded:
		for cell: Vector2i in grid.campfires:
			if not fire_sprites.has(cell):
				var fire := Fire.new()
				fire.position = grid.cell_center(cell) + Vector2.DOWN * 10
				add_child(fire)
				# 불꽃은 직접 빛을 낸다. 돌 테두리에만 접지 그림자를 둔다.
				GroundShadow.fit(fire, Vector2(30, 8), Vector2(0, -2))
				fire_sprites[cell] = fire
			fire_sprites[cell].set_burning(grid.campfires[cell] > 0.0, grid.current_fuel(cell) == "charcoal")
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
	for cell: Vector2i in block_sprites.keys():
		if not _loaded or not grid.blocks.has(cell):
			remove_child(block_sprites[cell])
			block_sprites[cell].queue_free()
			block_sprites.erase(cell)
	_invalidate()
	if not _loaded:
		return
	for cell: Vector2i in grid.bundles:
		if not bundle_sprites.has(cell):
			var bundle := Sprite2D.new()
			bundle.texture = BUNDLE
			bundle.offset = -inventory.catalog[grid.BUNDLE_ITEM].placement.foot_offset(BUNDLE.get_height())
			bundle.position = grid.cell_center(cell) - bundle.offset
			ObjectLight.apply(bundle, bundle.get_rect())
			GroundShadow.fit(bundle, Vector2(31, 8), Vector2.ZERO, true)
			add_child(bundle)
			bundle_sprites[cell] = bundle
	for cell: Vector2i in grid.blocks:
		if not block_sprites.has(cell):
			var block := Sprite2D.new()
			block.texture = BLOCK
			block.offset = -inventory.catalog[grid.BLOCK_ITEM].placement.foot_offset(BLOCK.get_height())
			block.position = grid.cell_center(cell) - block.offset
			ObjectLight.apply(block, block.get_rect())
			GroundShadow.fit(block, Vector2(27, 8), Vector2.ZERO, true)
			add_child(block)
			block_sprites[cell] = block
	for cell: Vector2i in grid.chests:
		var chest: RefCounted = grid.chests[cell]
		var animation := FACING_ANIMATIONS[chest.facing]
		var frames := frames_for(chest)
		if not chest.is_expanded() and not chest.expanded.is_connected(_sync_sprites):
			chest.expanded.connect(_sync_sprites, CONNECT_ONE_SHOT)
		var sprite: AnimatedSprite2D = sprites.get(cell)
		if sprite == null:
			sprite = AnimatedSprite2D.new()
			sprite.sprite_frames = frames
			var size := frames.get_frame_texture(animation, 0).get_size()
			sprite.offset = -grid.CRATE.placement.foot_offset(size.y)
			sprite.position = _foot(cell) - sprite.offset
			ObjectLight.apply(sprite, Rect2(sprite.offset - size / 2.0, size))
			GroundShadow.fit(sprite, Vector2(34, 8), Vector2.ZERO, true)
			add_child(sprite)
			sprites[cell] = sprite
		elif sprite.sprite_frames != frames:
			# 보관 화면에서 확장해도 열리던 뚜껑을 같은 프레임부터 이어 간다.
			var frame := sprite.frame
			var progress := sprite.frame_progress
			var speed := sprite.get_playing_speed()
			sprite.sprite_frames = frames
			sprite.animation = animation
			if speed != 0:
				sprite.play(animation, speed)
			sprite.set_frame_and_progress(frame, progress)
		if sprite.animation != animation:
			sprite.stop()
			sprite.animation = animation

func _foot(cell: Vector2i) -> Vector2:
	return grid.cell_center(cell) + grid.CRATE.placement.draw_offset

func _clear_preview() -> void:
	preview.hide()
	_guide.hide()
	_invalidate()

func _invalidate() -> void:
	_last_target = NONE

func _process(_delta: float) -> void:
	_update_preview()
	if fire_sprites.is_empty():
		return
	# 여러 화로가 가까이 있어도 가장 가까운 불 하나만 들린다.
	var nearest: Fire
	var distance := 180.0
	for cell in fire_sprites:
		var fire := fire_sprites[cell]
		fire.show_meal(grid.meals.get(cell), player if player.holds_skewer(cell) else null)
		fire.update_light(firelight)
		var d: float = player.position.distance_to(fire.position)
		if fire.burning and d < distance:
			nearest = fire
			distance = d
	for fire in fire_sprites.values():
		fire.set_audible(fire == nearest, distance)

func _update_preview() -> void:
	if player == null:
		return
	var id: String = inventory.selected_id()
	preview.visible = id in [grid.Chest.ITEM, grid.BUNDLE_ITEM, grid.BLOCK_ITEM, grid.CAMPFIRE] and player.placement.can_preview() and player.get_node("Tilling").field_action == &"place"
	_guide.visible = preview.visible
	if not preview.visible:
		_invalidate()
		return
	var standing: Vector2i = player.occupied_cell()
	var target: Vector2i = player.placement.target_cell()
	var occupied: bool = grid.workbench_cell_occupied(target)
	preview.texture = FRAMES.get_frame_texture(FACING_ANIMATIONS[player.placement.rotation_index], 0) if id == grid.Chest.ITEM else (BLOCK if id == grid.BLOCK_ITEM else BUNDLE)
	if id == grid.CAMPFIRE:
		preview.texture = inventory.catalog[id].icon
	preview.position = _foot(target) if id == grid.Chest.ITEM else grid.cell_center(target)
	preview.position += Guide.furniture_lift(grid.tile_size)
	if id != _last_item or target != _last_target or standing != _standing or occupied != _occupied:
		_last_item = id
		_last_target = target
		_standing = standing
		_occupied = occupied
		_allowed = grid.can_place_shape(inventory.catalog[id].placement, target, standing)
		_guide.present(inventory.catalog[id].placement.area(target, standing), grid.tile_size, _allowed)

func interact(target: Vector2i) -> void:
	if grid.campfires.has(target):
		notice.emit(grid.tend_fire(target, inventory))
	elif grid.chests.has(target):
		open_requested.emit(target)
	elif grid.bundles.has(target):
		if grid.unpack_bundle(target, inventory):
			bundle_unpacked.emit()
		else:
			notice.emit(tr("나뭇가지 100개를 담을 공간이 부족해요."))
