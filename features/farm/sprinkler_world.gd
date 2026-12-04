extends Node2D

const Guide := preload("res://features/world/placement_guide.gd")
const HEAD := preload("res://features/farm/sprinkler_head.tscn")
var grid: RefCounted
var player: Node2D
var inventory: RefCounted
var art: Resource
var heads: Dictionary[Vector2i, Sprite2D] = {}
var guide := Guide.new()
var preview := Sprite2D.new()

func configure(model: RefCounted, actor: Node2D, items: RefCounted, graphics: Resource) -> void:
	grid = model
	player = actor
	inventory = items
	art = graphics
	add_child(guide)
	add_child(preview)
	guide.hide()
	preview.hide()
	preview.texture = art.sprinkler_head
	preview.scale = Vector2.ONE * grid.tile_size / 32.0
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	grid.sprinklers_changed.connect(_sync_heads)
	_sync_heads()

func _sync_heads() -> void:
	for vertex: Vector2i in heads.keys():
		if not grid.sprinklers.has(vertex):
			heads[vertex].free()
			heads.erase(vertex)
	for vertex: Vector2i in grid.sprinklers:
		if heads.has(vertex):
			continue
		var head = HEAD.instantiate()
		head.position = Vector2(vertex) * grid.tile_size
		head.scale = preview.scale
		add_child(head)
		head.configure(art)
		heads[vertex] = head
	_update_sprays(0.0)

func _update_sprays(delta: float) -> void:
	if heads.is_empty():
		return
	# 회전하는 물살의 끝이 화면 가장자리에 걸쳐도 보이도록 반경 한 칸을 더한다.
	var screen_area := get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	var visible_area := screen_area.grow(grid.tile_size)
	for vertex: Vector2i in heads:
		var head := heads[vertex]
		head.advance_spray(delta, visible_area.has_point(head.position))

func target_vertex() -> Vector2i:
	var look: Vector2i = player.diagonal_aim if player.diagonal_aim != Vector2i.ZERO else player.facing
	var vertex := Vector2i((player.position / float(grid.tile_size) + Vector2(look) * 0.01).round())
	if not grid.has_sprinkler_plots(vertex) and grid.bed_rect.has_point(player.occupied_cell()) and grid.bed_rect.size.x >= 2 and grid.bed_rect.size.y >= 2:
		vertex = vertex.clamp(grid.bed_rect.position + Vector2i.ONE, grid.bed_rect.end - Vector2i.ONE)
	return vertex

func placement_hint() -> String:
	var error: String = grid.sprinkler_placement_error(target_vertex(), player.occupied_cell(), inventory)
	return tr("Space · 스프링클러 설치 (2×2)") if error.is_empty() else error

func _process(delta: float) -> void:
	if inventory == null:
		return
	_update_sprays(delta)
	var placing: bool = inventory.selected_id() == grid.SPRINKLER_ITEM and not player.interaction_blocked and not player.is_moving
	if not placing:
		preview.hide()
		guide.hide()
		return
	var vertex := target_vertex()
	var allowed: bool = grid.sprinkler_placement_error(vertex, player.occupied_cell(), inventory).is_empty()
	var pos := Vector2(vertex) * float(grid.tile_size)
	if preview.visible and preview.position == pos and guide.allowed == allowed:
		return
	preview.position = pos
	preview.self_modulate = Guide.ALLOWED if allowed else Guide.BLOCKED
	preview.show()
	guide.present(grid.sprinkler_area(vertex), grid.tile_size, allowed)

func _input(event: InputEvent) -> void:
	if inventory == null or inventory.selected_id() != grid.SPRINKLER_ITEM or player.interaction_blocked:
		return
	if event.is_action_pressed("use_tool") and not event.is_echo():
		if not player.is_moving and not player.get_node("Tilling").is_working():
			grid.place_sprinkler(target_vertex(), player.occupied_cell(), inventory)
		get_viewport().set_input_as_handled()
