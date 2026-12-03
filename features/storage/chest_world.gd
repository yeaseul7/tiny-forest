extends Node2D

signal open_requested(cell: Vector2i)
signal notice(text: String)
const FRAMES := preload("res://assets/structures/chest_frames.tres")
const CLOSED := preload("res://assets/structures/chest_closed.png")
const NONE := Vector2i(-1, -1)
var grid: RefCounted
var player: Node2D
var inventory: RefCounted
var sprites: Dictionary[Vector2i, AnimatedSprite2D] = {}
var preview := Sprite2D.new()
var _last_target := NONE

func configure(model: RefCounted, actor: Node2D, items: RefCounted) -> void:
	grid = model
	player = actor
	inventory = items
	preview.texture = CLOSED
	preview.hide()
	add_child(preview)
	grid.chests_changed.connect(_sync_sprites)
	_sync_sprites()

func set_loaded(loaded: bool) -> void:
	visible = loaded
	_sync_sprites()

func _sync_sprites() -> void:
	for cell: Vector2i in sprites.keys():
		if not visible or not grid.chests.has(cell):
			sprites[cell].queue_free()
			sprites.erase(cell)
	if not visible:
		return
	for cell: Vector2i in grid.chests:
		if sprites.has(cell):
			continue
		var sprite := AnimatedSprite2D.new()
		sprite.sprite_frames = FRAMES
		sprite.animation = &"open"
		sprite.position = _foot(cell)
		add_child(sprite)
		sprites[cell] = sprite
	_last_target = NONE

func _foot(cell: Vector2i) -> Vector2:
	return grid.cell_center(cell) + Vector2.UP * 5

func _process(_delta: float) -> void:
	if player == null:
		return
	if inventory.selected_id() != grid.Chest.ITEM or player.interaction_blocked or player.is_moving or grid.can_harvest(player.get_node("Tilling").selected_cell):
		preview.hide()
		_last_target = NONE
		return
	var target: Vector2i = player.occupied_cell() + player.facing
	if target != _last_target:
		_last_target = target
		preview.visible = grid.can_place_chest(target, player.occupied_cell())
		preview.position = _foot(target)
		preview.modulate = Color(0.82, 1.0, 0.70)

func _input(event: InputEvent) -> void:
	if player == null or player.interaction_blocked or player.is_moving or player.get_node("Tilling").is_working():
		return
	if not event.is_action_pressed("use_tool") or event.is_echo():
		return
	var standing: Vector2i = player.occupied_cell()
	var target: Vector2i = standing + player.facing
	if grid.chests.has(target):
		open_requested.emit(target)
	elif inventory.selected_id() == grid.Chest.ITEM and not grid.can_harvest(player.get_node("Tilling").selected_cell):
		if not grid.place_chest(target, standing, inventory):
			notice.emit("이곳에는 상자를 놓을 수 없어요.")
	else:
		return
	get_viewport().set_input_as_handled()
