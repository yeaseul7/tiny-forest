extends Node

const Model := preload("res://features/festivals/spring_festivals.gd")
const Event := Model.Event
const FLAG := preload("res://assets/structures/headman_flag.png")
const MAT := preload("res://assets/structures/interiors/straw34.png")
const RED := preload("res://assets/structures/interiors/red35.png")
const BLUE := preload("res://assets/structures/interiors/blue35.png")
const CHEST := preload("res://assets/structures/interiors/box43.png")
const BOWL := preload("res://assets/structures/interiors/cup14.png")
const PETAL := preload("res://assets/effects/cherry_petal.png")
const BLOOM := preload("res://assets/items/life/meadow_flower.png")
const POT := preload("res://assets/structures/interiors/plant29.png")
const LOW := preload("res://assets/items/life/flowerbed.png")
const HIGH := preload("res://assets/structures/interiors/geranium34.png")
const BOOK := preload("res://assets/items/life/forest_guide.png")
const TAG := preload("res://assets/structures/interiors/ledger29.png")
const SHOOT := preload("res://assets/ui/stamina_sprout.png")
const SHOP_FOOT := Vector2(65, 126)

var game: Node
var model: Model
var branch := Node2D.new()
var hall := Node2D.new()
var counter := Node2D.new()
var flowers := Node2D.new()
var preview := Node2D.new()
var inside := false
var active := -1
var _rendered_day := -1
var _weather: Resource
var _camera_position := Vector2.ZERO
var _focused := false
var _focus_point := Vector2.ZERO
var _hint := Label.new()

func setup(scene: Node, state: Model) -> void:
	game = scene
	model = state
	for node in [hall, flowers, preview, branch]:
		game.get_node("Farm").add_child(node)
		node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	game.get_node("HUD/ShopRoom/Layout/Actors").add_child(counter)
	counter.position = SHOP_FOOT
	counter.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	game.get_node("HUD").add_child(_hint)
	_hint.theme_type_variation = &"FieldShortcutHint"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.hide()
	preview.hide()
	branch.hide()
	_part(branch, preload("res://assets/items/twig.png"),Vector2(0,-35),21)
	_part(branch, BLOOM,Vector2(5,-41),15)
	for changed: Signal in [game.grid.tree_collisions_changed, game.grid.structure_placed, game.grid.workbench_changed, game.grid.boundary_changed, game.grid.sprinklers_changed]:
		changed.connect(_invalidate)
	refresh()

func _invalidate() -> void:
	_rendered_day = -1

func hide_hint() -> void:
	_hint.hide()

func _process(_delta: float) -> void:
	if _rendered_day != model.clock.elapsed_days or _weather != game.weather:
		refresh()
	_hint.hide()
	if not hall.visible and not counter.visible and not flowers.visible:
		return
	var room = game.get_node("HUD/ShopRoom")
	if room.is_visible_in_tree() and room.is_physics_processing() and counter.visible and not room._near_host() and not room._near_board():
		if room.guest.position.distance_to(SHOP_FOOT) < 50:
			_show_hint(counter)
	elif game._world_feedback_visible() and not game.editor.visible:
		var player = game.get_node("Farm/Player")
		if player.interaction_blocked or player.placement.active() or player.is_seated or player.menu_or_dialogue_open or player.get_node("Tilling").is_working():
			return
		var focus := field_focus(player.position, player.placement.resident_in_talk_range())
		if focus != null:
			_show_hint(focus)

func _show_hint(node: Node2D) -> void:
	var label := tr(Model.TITLES[Event.FLOWERS]) if node == flowers else tr(Model.TITLES[active]) if active >= 0 else tr("기념 씨앗")
	if node != flowers and model.waiting() > 0:
		label = tr("기념 씨앗")
	_hint.text = "Space · " + label
	_hint.reset_size()
	var offset := -38 if node == counter else -82 if node == hall and active == Event.PICNIC else -60
	var anchor := node.get_global_transform_with_canvas() * Vector2(0,offset)
	_hint.position = (anchor - Vector2(_hint.size.x * 0.5, _hint.size.y)).round()
	_hint.show()

func _part(parent: Node2D, art: Texture2D, pos: Vector2, width: float) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = art
	s.position = pos
	s.scale = Vector2.ONE * (width / art.get_width())
	parent.add_child(s)
	return s

func _clear(node: Node2D) -> void:
	for child in node.get_children():
		child.free()
	node.hide()

func hall_anchor() -> Vector2:
	var grid = game.grid
	if not grid.village_hall.lot.has_area():
		return grid.shop_door + Vector2(-46,22)
	return grid.village_hall.door + Vector2(73,64) if active == Event.PICNIC else grid.village_hall.door + Vector2(-51,38)

func _place(index: int) -> Vector2:
	var grid = game.grid
	if index == 1 and grid.shop_bounds.has_area():
		return grid.shop_bounds.position + Vector2(100,115) * grid.shop_scale
	if index == 2 and grid.woody_lot.has_area():
		var yard: Vector2 = grid.woody_door + Vector2(-53,13) * grid.woody_house_scale
		for offset in [-20, 0, 20]:
			var point := yard + Vector2(offset,0)
			var cell: Vector2i = grid.cell_at(point)
			if grid.has_ground_object(cell) or grid.installation_at(point) or grid.village_paths.woody_cells.has(cell):
				return grid.woody_door + Vector2(-41,2) * grid.woody_house_scale
		return yard
	return grid.village_hall.door + Vector2(-142,45) if grid.village_hall.lot.has_area() else hall_anchor() + Vector2(-30,-15)

func _arrange(node: Node2D, r: Dictionary, full: bool, previous: bool) -> void:
	_clear(node)
	node.position = _place(r.place)
	node.show()
	if full:
		for i in [-1,0,1]:
			_part(node, HIGH if r.get("tall",false) else LOW, Vector2(i*16,-20), 18)
		for i in [-1,0,1]:
			_part(node, LOW if r.get("tall",false) else HIGH, Vector2(i*16,-8), 18)
	if not full or previous:
		_part(node, HIGH, Vector2(0,-10), 21)

func focus_on(point: Vector2) -> void:
	var camera: Camera2D = game.get_node("Farm/Camera2D")
	if not _focused:
		_camera_position = camera.position
		_focused = true
	_focus_point = point
	reframe(212.0)

func reframe(height: float) -> void:
	if not _focused:
		return
	var camera: Camera2D = game.get_node("Farm/Camera2D")
	camera.position = _focus_point + Vector2.DOWN * ((height * 0.5 - 30.0) / camera.zoom.y)
	camera.force_update_scroll()

func preview_rows(r: Dictionary) -> void:
	if inside:
		return
	flowers.hide()
	_arrange(preview, r, true, model.latest(Event.FLOWERS,model.clock.year) > 0)
	focus_on(preview.position)

func reset_preview() -> void:
	if _focused:
		_focused = false
		_clear(preview)
		var camera: Camera2D = game.get_node("Farm/Camera2D")
		camera.position = _camera_position
		camera.force_update_scroll()
		refresh()

func _near_cherry() -> bool:
	var view = game.get_node("Farm/FarmView")
	for trees in [view._trees, view.forest_trees]:
		for tree in trees.values():
			if tree.texture == view.art.cherry_trees and tree.position.distance_to(hall.position) < 185:
				return true
	return false

func refresh() -> void:
	var time := model.clock
	inside = Model.indoors(game.weather)
	active = Model.event_at(time)
	var eve := Model.tomorrow(time)
	if active < 0 and time.season_id == "spring" and time.day >= Model.START[0]:
		var past := (time.day - Model.START[0]) / time.DAYS_PER_TERM
		if model.record(past).has("done"):
			active = past
	for node in [hall,counter,flowers]:
		_clear(node)
	var year := model.latest(Event.FLOWERS)
	if year > 0:
		var display := model.flower_display(inside)
		if not display.is_empty():
			_arrange(flowers, display, time.year == year and time.season_id == "spring", false)
	if active < 0 and eve >= 0:
		active = eve
	hall.position = hall_anchor()
	branch.position = game.grid.village_hall.door + Vector2(-105,33)
	branch.visible = active == Event.PICNIC and not inside and game.grid.village_hall.lot.has_area() and not _near_cherry()
	if eve >= 0:
		hall.show()
		_part(hall, FLAG, Vector2(-25,-18), 22)
	if active >= 0 and active != eve:
		_set_table(counter if inside else hall)
	if model.waiting() > 0:
		if not hall.visible or inside or active == eve:
			_part(hall, CHEST, Vector2(0,-9),32)
			_part(hall, BOWL, Vector2(0,-22),16)
		hall.show()
		var seed: String = model.record(Event.SEEDS, model.waiting()).seed
		_part(hall, model.bag.catalog[seed].icon, Vector2(19,-26), 19)

	_rendered_day = time.elapsed_days
	_weather = game.weather

func _set_table(node: Node2D) -> void:
	node.show()
	if active == Event.PICNIC:
		_part(node, MAT, Vector2(0,-5), 34)
		var last := model.latest(Event.PICNIC,model.clock.year)
		_part(node, RED, Vector2(-20,-7), 14)
		_part(node, BLUE, Vector2(20,-7), 14)
		if last > 0:
			var other: bool = model.record(Event.PICNIC,last).seat == "left"
			_part(node, BLUE if other else RED,Vector2(21 if other else -21,-19),13)
		_part(node, BLOOM, Vector2(10,-15), 13)
	else:
		_part(node, CHEST, Vector2(0,-9), 32)
	var bowl_y := -12 if active == Event.PICNIC else -22
	var bowl := _part(node, BOWL, Vector2(0,bowl_y), 16)
	bowl.flip_v = active == Event.PICNIC and model.record(Event.PICNIC).get("step","seat") == "seat"
	if active == Event.FLOWERS:
		for x in [-15,0,15]:
			_part(node, HIGH, Vector2(x,-10), 13)
	if model.record(Event.PICNIC).get("petal") == "float" and active in [Event.PICNIC,Event.FLOWERS]:
		_part(node, PETAL, Vector2(1,bowl_y-4), 6)
	if active == Event.SEEDS:
		var r := model.record(Event.SEEDS)
		var last := model.latest(Event.SEEDS,model.clock.year)
		if last and not r.has("done"):
			_part(node, SHOOT if model.record(Event.SEEDS,last).author.is_empty() else TAG,Vector2(10,-13),12)
		if r.has("done") and model.clock.elapsed_days > r.done:
			var stage := AtlasTexture.new()
			stage.atlas = model.bag.catalog[r.seed].crop.stages
			var side := stage.atlas.get_height()
			stage.region = Rect2(side,0,side,side)
			_part(node, stage, Vector2(0,bowl_y-10), 22)
			_part(node, SHOOT if r.author.is_empty() else TAG, Vector2(-14,-20), 13)
		else:
			_part(node, model.bag.catalog[Model.SEEDS[0]].icon, Vector2(-14,-19), 14)
		if model.record(Event.PICNIC).get("petal") == "bookmark":
			_part(node, BOOK, Vector2(13,-18), 13)
		if model.record(Event.FLOWERS).has("done"):
			_part(node, HIGH if model.record(Event.FLOWERS).get("tall",false) else LOW, Vector2(13,-28), 12)

func _hit(node: Node2D, event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		return event.button_index == MOUSE_BUTTON_LEFT and event.pressed and Rect2(-29,-39,58,47).has_point(node.get_global_transform_with_canvas().affine_inverse() * event.position)
	return event.is_action_pressed("use_tool")

# 평상에 붙으면 순덕과 대화하고, 돗자리 앞에서는 행사에 참여한다.
func field_focus(foot: Vector2, resident: StringName) -> Node2D:
	if hall.visible and foot.distance_to(hall.position) <= 47:
		if resident.is_empty() or (resident == &"sundeok" and foot.y >= hall.position.y - 5):
			return hall
	if flowers.visible and resident.is_empty() and absf(foot.x - flowers.position.x) <= 25 and foot.distance_to(flowers.position) <= 62:
		if foot.distance_to(game.grid.shop_door) < 24 or foot.distance_to(game.grid.woody_door) < 24:
			return null
		return flowers
	return null

func field_target(event: InputEvent, foot: Vector2, resident: StringName) -> String:
	if event.is_action_pressed("use_tool"):
		var focus := field_focus(foot,resident)
		return "hall" if focus == hall else "flowers" if focus == flowers else ""
	if hall.visible and foot.distance_to(hall.position) <= 54 and _hit(hall,event):
		return "hall"
	if flowers.visible and foot.distance_to(flowers.position) <= 86 and _hit(flowers,event):
		return "flowers"
	return ""

func shop_hit(event: InputEvent, foot: Vector2) -> bool:
	return counter.visible and foot.distance_to(SHOP_FOOT) < 50 and _hit(counter,event)
