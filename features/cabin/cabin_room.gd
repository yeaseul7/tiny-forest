extends "res://features/greeting/walk_in_room.gd"

signal furniture_changed
signal kitchen_requested
const Home = preload("res://features/cabin/home_build.gd")
const KitchenView := preload("res://features/cabin/kitchen_view.gd")
const KitchenScene := preload("res://features/cabin/kitchen_view.tscn")
const PlacementGuide := preload("res://features/world/placement_guide.gd")
const KITCHEN := "kitchen"
var home: Home
var kitchen_sprite: KitchenView
var _kitchen_origin: KitchenView
var preview_side := 1
var shift := Vector2.ZERO
const Tent = preload("res://features/cabin/tent_furniture.gd")
var tent: Tent
var inventory: RefCounted
var storage: Control
var editing := false
var selected := ""
var moving := Tent.NONE
var cursor := Vector2i(1, 0)
var sprites := {}
var preview: Sprite2D

const MOVE_ACTIONS := [&"move_left", &"move_right", &"move_up", &"move_down"]
# 마지막 전신 프레임에서 베개에 닿는 뒷머리의 중심.
const PILLOW_CONTACT := Vector2(24, 22)

@export var sleeping_bag := Rect2()
@export var pillow_position := Vector2.ZERO

@onready var resting_guest: AnimatedSprite2D = $Layout/Actors/RestingGuest
@onready var sleep_text: Label = $Layout/Actors/RestingGuest/SleepText
@onready var _pose_count := resting_guest.sprite_frames.get_frame_count(&"lie_down")
@onready var _pose_fps := resting_guest.sprite_frames.get_animation_speed(&"lie_down")
@onready var _pose_seconds := _pose_count / _pose_fps
@onready var rest_hint: Label = $RestHint

var _rested_near_bed := false
var _wants_rest := false
var _rest_time := 0.0
var _breath_frame := 0.0
var _approach_seconds := 0.0
var _bedside := Vector2.ZERO
var _seat := Vector2.ZERO

func configure(model: Tent, bag: RefCounted, container: Control, house: Home = null) -> void:
	home = house
	tent = model
	inventory = bag
	storage = container
	resting_guest.scale = guest.scale
	resting_guest.z_index = 1
	storage.indoor_closed.connect(_storage_closed)
	$Furnish/Bed.pressed.connect(_choose.bind(Tent.BED))
	$Furnish/Box.pressed.connect(_choose.bind(Tent.BOX))
	$Furnish/Kitchen.pressed.connect(_choose_kitchen)
	$Furnish/Edit.pressed.connect(_toggle_edit)
	preview = Sprite2D.new()
	preview.hide()
	layout.add_child(preview)
	_redraw_items()

func _prepare_house() -> void:
	# 출입구와 기존 가구를 함께 옮겨 저장 좌표와 상자 번호를 그대로 유지한다.
	shift = Vector2(144, 168)
	background.texture = preload("res://assets/structures/starter_cabin/interior.png")
	background.scale = Vector2.ONE * (576.0 / background.texture.get_width())
	_place_furnishings(preload("res://features/interiors/cabin.tscn"))
	screen_fraction = 0.75
	guest.scale *= 1.25
	resting_guest.scale = guest.scale
	entry_position += shift
	doorway = Rect2(253, 343, 70, 41)
	walkable_floor = Rect2(32, 182, 510, 166)
	kitchen_sprite = KitchenScene.instantiate()
	kitchen_sprite.home = home
	furnishings.add_child(kitchen_sprite)
	_kitchen_origin = KitchenScene.instantiate()
	_kitchen_origin.home = home
	_kitchen_origin.modulate.a = PlacementGuide.SOURCE_ALPHA
	furnishings.add_child(_kitchen_origin)
	_kitchen_origin.place(0)
	_redraw_items()

func _kitchen_bounds(side: int) -> Rect2:
	var bounds := KitchenView.footprint(side)
	return Rect2(bounds.position * background.scale, bounds.size * background.scale)

func _kitchen_hit(point: Vector2) -> bool:
	return kitchen_sprite != null and kitchen_sprite.visible and kitchen_sprite.get_rect().has_point(kitchen_sprite.to_local(layout.to_global(point)))

func _show_kitchen(side: int, ghost := false) -> void:
	_kitchen_origin.place(home.kitchen_side if ghost and side != home.kitchen_side else 0)
	kitchen_sprite.place(side)
	kitchen_sprite.modulate = Color.WHITE
	if ghost:
		var blocked := _kitchen_bounds(side).has_point(guest.position)
		kitchen_sprite.modulate = Color(1, 0.3, 0.3, 0.8) if blocked else Color(1, 1, 1, 0.75)
		if side == home.kitchen_side:
			kitchen_sprite.modulate.a = PlacementGuide.SOURCE_ALPHA
		$PlacementHint.text = tr("클릭 · 배치   R · 회수   Esc · 취소") if home.kitchen_side else tr("클릭 · 배치   Esc · 취소")

func _choose_kitchen() -> void:
	if not editing or kitchen_sprite == null or home == null:
		return
	_cancel_pick()
	selected = KITCHEN
	preview_side = home.kitchen_side if home.kitchen_side else 1
	_refresh_toolbar()
	_show_kitchen(preview_side, true)

func _place_kitchen(side: int) -> void:
	if side != 0 and _kitchen_bounds(side).has_point(guest.position):
		return
	home.kitchen_side = side
	_placed()

func _bounds(cell: Vector2i, item: String) -> Rect2:
	var rect := Tent.bounds(cell, item)
	rect.position += shift
	return rect

func enter() -> void:
	if tent and tent.upgraded and shift == Vector2.ZERO:
		_prepare_house()
	editing = false
	sleeping_bag = Rect2()
	_cancel_pick()
	_refresh_toolbar()
	_rested_near_bed = false
	_wants_rest = false
	_rest_time = 0.0
	_stop_breathing()
	guest.show()
	resting_guest.hide()
	rest_hint.hide()
	super()

func is_resting() -> bool:
	return _wants_rest and _rest_time >= _approach_seconds + _pose_seconds

func _can_stand(foot: Vector2) -> bool:
	return not sleeping_bag.has_point(foot) and super(foot)

func _physics_process(delta: float) -> void:
	if editing:
		return
	if _rest_time == 0 and not _wants_rest and tent != null and (not tent.items.is_empty() or shift != Vector2.ZERO):
		sleeping_bag = Rect2()
		super(delta)
		_refresh_prompt()
		return
	if not sleeping_bag.has_area():
		super(delta)
		return
	if is_resting():
		_advance_breathing(delta)
		return
	if _wants_rest or _rest_time > 0.0:
		var end := _approach_seconds + _pose_seconds if _wants_rest else 0.0
		_rest_time = move_toward(_rest_time, end, delta)
		_draw_rest_pose()
		if _rest_time == 0.0:
			_refresh_toolbar()
		if is_resting():
			resting_guest.animation = &"breathe"
			sleep_text.show()
			_advance_breathing(0.0)
		return
	# 침낭 옆으로 일어난 직후에는 충분히 떨어질 때까지 다시 눕지 않는다.
	if not sleeping_bag.grow(6).has_point(guest.position):
		_rested_near_bed = false
	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var next: Vector2 = guest.position + direction * WALK_SPEED * delta
	if not _rested_near_bed and sleeping_bag.has_point(next):
		_begin_rest()
		return
	super(delta)

func interact(event: InputEvent) -> void:
	if _wants_rest or _rest_time > 0.0:
		if _wants_rest and (event.is_action_pressed("use_tool") or MOVE_ACTIONS.any(event.is_action_pressed)):
			_stop_breathing()
			_wants_rest = false
			rest_hint.hide()
		return
	if tent != null and _furniture_input(event):
		return
	super(event)

func _advance_breathing(delta: float) -> void:
	var frames := resting_guest.sprite_frames
	var count := frames.get_frame_count(&"breathe")
	_breath_frame = fposmod(_breath_frame + delta * frames.get_animation_speed(&"breathe"), count)
	resting_guest.frame = floori(_breath_frame)
	# 숨 한 번에 맞춰 글자가 머리 위로 떠올랐다가 사라진다.
	var progress := _breath_frame / count
	sleep_text.position = Vector2(6, -70) + (Vector2(6, -11) * progress).round()
	sleep_text.visible_characters = mini(3, 1 + floori(progress * 6.0))
	sleep_text.modulate.a = smoothstep(0.0, 0.1, progress) * (1.0 - smoothstep(0.7, 0.96, progress))

func _stop_breathing() -> void:
	_breath_frame = 0.0
	sleep_text.hide()
	if resting_guest.animation == &"breathe":
		resting_guest.animation = &"lie_down"
		resting_guest.frame = _pose_count - 1

func _begin_rest() -> void:
	_bedside = guest.position
	_seat = Vector2(sleeping_bag.get_center().x, sleeping_bag.end.y + 1.0)
	var distance := (_bedside - _seat).abs()
	_approach_seconds = (distance.x + distance.y) / WALK_SPEED
	_rested_near_bed = true
	$Furnish.hide()
	_wants_rest = true
	$DoorHint.hide()

func _draw_rest_pose() -> void:
	var at_edge := _rest_time > _approach_seconds
	guest.visible = not at_edge
	resting_guest.visible = at_edge
	rest_hint.visible = is_resting()
	if not at_edge:
		# 옆에서 접근해도 침낭의 하단을 돌아 마루를 따라 움직인다.
		var corner := Vector2(_bedside.x, _seat.y)
		var distance := _rest_time * WALK_SPEED
		var foot := _bedside.move_toward(corner, distance)
		if foot.is_equal_approx(corner):
			foot = corner.move_toward(_seat, maxf(0.0, distance - _bedside.distance_to(corner)))
		var motion: Vector2 = foot - guest.position
		if not motion.is_zero_approx():
			_face(motion)
		guest.position = foot
		guest.update_state(facing, _rest_time > 0.0, 3.0)
		return
	guest.position = _seat
	guest.pause()
	# 눕는 도중에도 같은 전신 자세에서 되짚어 일어날 수 있다.
	var pose_time := _rest_time - _approach_seconds
	resting_guest.frame = mini(floori(pose_time * _pose_fps), _pose_count - 1)
	var recline := smoothstep(1.0 / _pose_fps, _pose_seconds, pose_time)
	var pillow_offset := (resting_guest.offset + PILLOW_CONTACT) * resting_guest.scale
	resting_guest.position = _seat.lerp(pillow_position - pillow_offset, recline)

func _redraw_items() -> void:
	sleeping_bag = Rect2()
	for sprite in sprites.values():
		sprite.queue_free()
	sprites.clear()
	furniture.clear()
	if kitchen_sprite != null:
		var side := home.kitchen_side if home != null else 0
		_show_kitchen(side)
		if side != 0:
			furniture.append(_kitchen_bounds(side))
	for cell in tent.items:
		var item := tent.items[cell]
		var sprite := Sprite2D.new()
		$Layout/Actors.add_child(sprite)
		_set_sprite(sprite, cell, item)
		sprites[cell] = sprite
		furniture.append(_bounds(cell, item).grow(-2))

func _set_sprite(sprite: Sprite2D, cell: Vector2i, item: String) -> void:
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.region_enabled = false
	sprite.texture = Tent.ART[item]
	var rect := _bounds(cell, item)
	sprite.position = Vector2(rect.get_center().x, rect.end.y - 4)
	sprite.offset = Vector2(0, -sprite.texture.get_height() / 2.0)
	sprite.scale = Vector2(0.86, 1.16) if item == Tent.BED else Vector2(0.9, 1.0)
	var source := moving if sprite == preview else cell
	if item == Tent.BOX and tent.boxes.has(source) and tent.boxes[source].is_expanded():
		# 필드용 프레임의 투명 여백을 제외하고 실내 상자의 바닥선과 크기를 유지한다.
		sprite.texture = preload("res://assets/structures/chest_expanded_closed.png")
		sprite.region_enabled = true
		sprite.region_rect = Rect2(7, 18, 26, 20)
		sprite.offset = Vector2(0, -10)
		sprite.scale *= Tent.ART[item].get_size() / sprite.region_rect.size
	elif item == Tent.BOX and tent.upgraded:
		sprite.texture = preload("res://assets/structures/interiors/box43.png")
		sprite.offset = Vector2(0, -sprite.texture.get_height() / 2.0)
		sprite.scale *= Tent.ART[item].get_size() / sprite.texture.get_size()

func _refresh_toolbar() -> void:
	if inventory == null:
		return
	var owns: bool = inventory.quantity(Tent.BED) + inventory.quantity(Tent.BOX) > 0
	$Furnish.visible = tent.upgraded or editing or owns or not tent.items.is_empty()
	$Furnish/Kitchen.visible = editing and tent.upgraded and home != null
	$Furnish/Kitchen.text = "3  " + tr("주방")
	$Furnish/Kitchen.set_pressed_no_signal(selected == KITCHEN)
	$Furnish/Edit.text = tr("E · 완료") if editing else tr("E · 가구 배치")
	for id in [Tent.BED, Tent.BOX]:
		var button: Button = $Furnish/Bed if id == Tent.BED else $Furnish/Box
		button.visible = editing
		button.icon = inventory.catalog[id].icon
		button.text = "%d  %s ×%d" % [1 if id == Tent.BED else 2, tr(inventory.catalog[id].display_name), inventory.quantity(id)]
		button.disabled = inventory.quantity(id) == 0
		button.set_pressed_no_signal(selected == id and moving == Tent.NONE)
	$PlacementHint.visible = editing
	if editing:
		$PlacementHint.text = tr("가구를 선택하거나 놓인 가구를 클릭하세요.")

func _toggle_edit() -> void:
	editing = not editing
	_cancel_pick()
	guest.update_state(facing, false, 3.0)
	rest_hint.hide()
	$DoorHint.visible = not editing and doorway.has_point(guest.position)
	_refresh_toolbar()

func _choose(item: String) -> void:
	if not editing or inventory.quantity(item) <= 0:
		return
	_cancel_pick()
	selected = item
	_refresh_toolbar()
	_preview()

func _cancel_pick() -> void:
	if selected == KITCHEN:
		_show_kitchen(home.kitchen_side)
	if sprites.has(moving):
		sprites[moving].modulate.a = 1.0
	moving = Tent.NONE
	selected = ""
	preview.hide()

func _preview() -> void:
	if selected.is_empty():
		return
	_set_sprite(preview, cursor, selected)
	preview.visible = cursor != moving
	var ok := tent.allowed(cursor, selected, moving, guest.position - shift)
	preview.modulate = Color(1, 1, 1, 0.75) if ok else Color(1, 0.3, 0.3, 0.8)
	$PlacementHint.text = tr("클릭 · 배치   R · 회수   Esc · 취소") if moving != Tent.NONE else tr("클릭 · 배치   Esc · 취소")
	if not ok:
		$PlacementHint.text = tr("통로와 가구 앞을 비워 주세요.")

func _placed() -> void:
	_cancel_pick()
	_redraw_items()
	_refresh_toolbar()
	furniture_changed.emit()

func _recover(cell: Vector2i) -> String:
	var reason := tent.take_back(inventory, cell)
	if reason.is_empty():
		_placed()
	return reason

func _place_or_move() -> void:
	if selected.is_empty():
		moving = tent.anchor(cursor)
		if moving != Tent.NONE:
			selected = tent.items[moving]
			cursor = moving
			sprites[moving].modulate.a = PlacementGuide.SOURCE_ALPHA
			_preview()
	elif tent.place(inventory, cursor, selected, moving, guest.position - shift):
		_placed()
	else:
		_preview()

func _near_item(only := Tent.NONE) -> Vector2i:
	var best := Tent.NONE
	var distance := 21.0
	for cell in tent.items:
		if only != Tent.NONE and only != cell:
			continue
		var rect := _bounds(cell, tent.items[cell])
		var delta: Vector2 = guest.position.clamp(rect.position, rect.end) - guest.position
		var score: float = delta.length() - Vector2(facing).dot(delta.normalized()) * 4.0
		if score < distance:
			best = cell
			distance = score
	return best

func _near_kitchen() -> bool:
	return kitchen_sprite != null and kitchen_sprite.visible and _kitchen_bounds(home.kitchen_side).grow(26).has_point(guest.position)

func _refresh_prompt() -> void:
	if _near_kitchen():
		rest_hint.visible = true
		rest_hint.text = tr("클릭 / Space · 요리하기")
		return
	var target := _near_item()
	rest_hint.visible = target != Tent.NONE and not $DoorHint.visible
	if rest_hint.visible:
		rest_hint.text = tr("Space · 눕기") if tent.items[target] == Tent.BED else tr("클릭 / Space · 나무 상자 열기")

func _storage_closed() -> void:
	_redraw_items()
	explore()
	_refresh_toolbar()
	furniture_changed.emit()

func _furniture_input(event: InputEvent) -> bool:
	var key: Key = event.keycode if event is InputEventKey and event.pressed else KEY_NONE
	if key == KEY_E and $Furnish.visible:
		_toggle_edit()
		return true
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if editing:
		if event.is_action_pressed("cancel_work") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
			if selected.is_empty():
				_toggle_edit()
			else:
				_cancel_pick()
				_refresh_toolbar()
		elif key in [KEY_1, KEY_2]:
			_choose(Tent.BED if key == KEY_1 else Tent.BOX)
		elif key == KEY_3:
			_choose_kitchen()
		elif selected == KITCHEN:
			if key == KEY_R and home.kitchen_side:
				_place_kitchen(0)
			elif key in [KEY_LEFT, KEY_RIGHT]:
				preview_side = -1 if key == KEY_LEFT else 1
				_show_kitchen(preview_side, true)
			elif event.is_action_pressed("use_tool") or key == KEY_ENTER:
				_place_kitchen(preview_side)
			elif click or event is InputEventMouseMotion:
				var point: Vector2 = layout.get_global_transform_with_canvas().affine_inverse() * event.position
				preview_side = -1 if point.x < 288 else 1
				_show_kitchen(preview_side, true)
				if click and _kitchen_hit(point):
					_place_kitchen(preview_side)
		elif key == KEY_R and moving != Tent.NONE:
			var reason := _recover(moving)
			if not reason.is_empty():
				$PlacementHint.text = reason
		elif click or event is InputEventMouseMotion:
			var point: Vector2 = layout.get_global_transform_with_canvas().affine_inverse() * event.position
			if click and selected.is_empty() and _kitchen_hit(point):
				_choose_kitchen()
				return true
			var cell := Tent.cell_at(point - shift)
			if tent.area().has_point(cell):
				cursor = cell
				_preview()
				if click:
					_place_or_move()
		elif event.is_action_pressed("use_tool") or key == KEY_ENTER:
			_place_or_move()
		elif key in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			var direction: Vector2i = {KEY_LEFT: Vector2i.LEFT, KEY_RIGHT: Vector2i.RIGHT, KEY_UP: Vector2i.UP, KEY_DOWN: Vector2i.DOWN}[key]
			cursor = (cursor + direction).clamp(tent.area().position, tent.area().end - Vector2i.ONE)
			_preview()
		return true
	if not click and not event.is_action_pressed("use_tool"):
		return false
	if _near_kitchen() and (not click or _kitchen_hit(layout.get_global_transform_with_canvas().affine_inverse() * event.position)):
		stop_walking()
		rest_hint.hide()
		$Furnish.hide()
		kitchen_requested.emit()
		return true
	var target := _near_item()
	if click:
		var point: Vector2 = layout.get_global_transform_with_canvas().affine_inverse() * event.position
		target = tent.anchor(Tent.cell_at(point - shift))
		if target == Tent.NONE or _near_item(target) == Tent.NONE:
			return false
	elif doorway.has_point(guest.position):
		return false
	if target == Tent.NONE:
		return false
	rest_hint.hide()
	if tent.items[target] == Tent.BED:
		sleeping_bag = _bounds(target, Tent.BED).grow(-2)
		pillow_position = Vector2(sleeping_bag.get_center().x, sleeping_bag.position.y + 6)
		rest_hint.text = tr("Space · 일어나기")
		_begin_rest()
	else:
		stop_walking()
		$Furnish.hide()
		storage.open_indoor(tent.boxes[target], _recover)
	return true

func _input(event: InputEvent) -> void:
	if event is InputEventMouse and $Furnish.is_visible_in_tree() and $Furnish.get_global_rect().has_point(event.position):
		return
	super(event)
