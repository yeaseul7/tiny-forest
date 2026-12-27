extends Node2D

const PlotArt := preload("res://features/farm/plot_art.gd")
const SPRAY := preload("res://assets/structures/vines/spray.tres")
var sprays: Dictionary[Vector2i, AnimatedSprite2D] = {}
const GroundShadow := preload("res://features/farm/ground_shadow.gd")

const Guide := preload("res://features/world/placement_guide.gd")
const HEAD := preload("res://features/farm/sprinkler_head.tscn")
var grid: RefCounted
var player: Node2D
var inventory: RefCounted
var art: Resource
var heads: Dictionary[Vector2i, Sprite2D] = {}
var guide := Guide.new()
var preview := Sprite2D.new()

func configure(model: RefCounted, actor: Node2D, items: RefCounted, graphics: Resource, ground: Node2D) -> void:
	grid = model
	player = actor
	inventory = items
	art = graphics
	ground.add_child(guide)
	add_child(preview)
	guide.hide()
	preview.hide()
	preview.texture = art.sprinkler_head
	preview.scale = Vector2.ONE * grid.tile_size / 32.0
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	player.placement.preview_cleared.connect(_clear_preview)
	grid.sprinklers_changed.connect(_sync_heads)
	grid.plot_sprayed.connect(_spray_plot)
	grid.tile_updated.connect(_check_spray)
	_sync_heads()

func _check_spray(cell: Vector2i) -> void:
	if sprays.has(cell) and grid.plot_items.get(cell) != "advanced_sprinkler":
		_finish_spray(cell)

func _finish_spray(cell: Vector2i) -> void:
	sprays[cell].queue_free()
	sprays.erase(cell)

func _spray_plot(cell: Vector2i) -> void:
	if sprays.has(cell):
		return
	var spray := AnimatedSprite2D.new()
	spray.sprite_frames = SPRAY
	var rect := PlotArt.bounds(grid, cell, "advanced_sprinkler")
	spray.position = rect.get_center()
	spray.scale = rect.size / 32.0
	sprays[cell] = spray
	add_child(spray)
	spray.animation_finished.connect(_finish_spray.bind(cell), CONNECT_ONE_SHOT)
	spray.play(&"spray")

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
		head.scale = Vector2.ONE * grid.tile_size / 32.0
		add_child(head)
		head.configure(art)
		GroundShadow.fit(head, Vector2(16, 5), Vector2(0, 3))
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
	if player.placement.using_mouse():
		return Vector2i((player.placement.pointer_in_farm() / float(grid.tile_size)).round())
	var look: Vector2i = player.diagonal_aim if player.diagonal_aim != Vector2i.ZERO else player.facing
	var vertex := Vector2i((player.position / float(grid.tile_size) + Vector2(look) * 0.01).round())
	if not grid.has_sprinkler_plots(vertex) and grid.bed_rect.has_point(player.occupied_cell()) and grid.bed_rect.size.x >= 2 and grid.bed_rect.size.y >= 2:
		vertex = vertex.clamp(grid.bed_rect.position + Vector2i.ONE, grid.bed_rect.end - Vector2i.ONE)
	return vertex

func _clear_preview() -> void:
	preview.hide()
	guide.hide()

func _process(delta: float) -> void:
	if inventory == null:
		return
	_update_sprays(delta)
	var id: String = inventory.selected_id()
	if id in grid.PLOT_ITEMS and player.placement.active() and player.placement.can_preview():
		var cell: Vector2i = player.placement.target_cell()
		var valid: bool = grid.plot_placement_error(id, cell, inventory).is_empty()
		PlotArt.position_sprite(preview, grid, id, cell)
		preview.modulate.a = 0.7
		preview.show()
		guide.present(grid.plot_area(id, cell), grid.tile_size, valid)
		return
	var placing: bool = id == grid.SPRINKLER_ITEM and player.placement.active() and player.placement.can_preview()
	if not placing:
		preview.hide()
		guide.hide()
		return
	preview.texture = art.sprinkler_head
	preview.scale = Vector2.ONE * grid.tile_size / 32.0
	preview.modulate.a = 1.0
	var vertex := target_vertex()
	var allowed: bool = grid.sprinkler_placement_error(vertex, player.occupied_cell(), inventory).is_empty()
	var pos := Vector2(vertex) * float(grid.tile_size)
	if preview.visible and preview.position == pos and guide.allowed == allowed:
		return
	preview.position = pos
	preview.show()
	guide.present(grid.sprinkler_area(vertex), grid.tile_size, allowed)
