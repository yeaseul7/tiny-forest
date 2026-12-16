extends Node2D

signal presentation_changed
signal completed

const ShopOrder := preload("res://features/greeting/shop_order.gd")
const CoupleDialogue := preload("res://features/greeting/couple_dialogue.gd")
const ResidentBody := preload("res://features/greeting/resident_body.gd")
const SeedShop := preload("res://features/shop/seed_shop.gd")
const Greeting := preload("res://features/greeting/first_greeting.gd")
const Seasons := preload("res://config/season_catalog.gd")
const MARKER := preload("res://assets/ui/skill_unread_bubble.png")
const CHARACTER_ART := preload("res://config/art/default_character_art.tres")
const SEED_GIFT := 3
const SEED_AWARD := "잔치 답례 · %s %d개"
const WELCOME := "자, 다들 기다렸네. 천천히 돌아보며 이야기도 나누게나."
const TOAST := "자, 잔을 들게나. 다들 손을 보탠 덕에 오늘 상이 이렇게 푸짐하구먼. 우리 마을과 다음 계절을 위하여!"
const GIFT := "다음 계절에 심을 씨앗을 챙겼네. 잔치 답례로 받아 두게나."
const GUESTS := [
	{"title": "이장님", "body": preload("res://assets/npcs/village_headman.png"), "portrait": preload("res://assets/portraits/village_headman.png"), "foot": Vector2(24, 105), "scale": 0.45,
		"lines": ["오늘은 일손을 놓고 이웃들과 느긋하게 이야기 나누게나."]},
	{"title": "상점 주인", "body": preload("res://assets/npcs/shopkeeper.png"), "foot": Vector2(24, 68), "scale": 0.60,
		"lines": ["제철 채소 보이세요? 자꾸 어디서 난 거냐고 물으셔서 농부님 밭에서 기른 거라고 했어요!"]},
	{"title": "우디", "body": preload("res://assets/npcs/woody.png"), "poses": preload("res://assets/npcs/woody_poses.tres"), "foot": Vector2(24, 84), "scale": 0.56,
		"lines": ["다들 평상에 앉아 이야기하는 걸 보니 고치길 잘했어. 목재를 구해 줘서 고마워!"]},
	{"title": CoupleDialogue.SEONGHO, "body": preload("res://assets/npcs/farm_couple.png"), "portrait": CoupleDialogue.PORTRAIT, "foot": Vector2(24, 41), "scale": 1.0, "shadow_feet": [Vector2(-12, 0), Vector2(14, 0)],
		"lines": ["우리도 저쪽 밭을 돌보고 있어요. 이렇게 다 같이 만나니 반갑네요.", "같은 마을에서 농사짓는 사람끼리, 지나가다 보면 인사하며 지내요."]},
]

var active := false
var return_foot := Vector2.ZERO
var return_facing := Vector2i.DOWN
var _grid: RefCounted
var _inventory: RefCounted
var _player: Node2D
var _greeting: CanvasLayer
var _iris: CanvasLayer
var _must_leave := false
var _closing := false
var _guests: Array[Sprite2D] = []
var _heard: Array[bool] = [false, false, false, false]
var _markers: Array[Sprite2D] = []

func configure(grid: RefCounted, inventory: RefCounted, player: Node2D, greeting: CanvasLayer, iris: CanvasLayer) -> void:
	_grid = grid
	_inventory = inventory
	_player = player
	_greeting = greeting
	_iris = iris
	_must_leave = _greeting.festival_announced() and _near_flag()

func flag_foot() -> Vector2:
	return _grid.headman_door + Vector2(-34, 19) * _grid.headman_house_scale * _grid.tile_size / 32.0

func _near_flag() -> bool:
	return _grid.headman_lot.has_area() and _player.position.distance_to(flag_foot()) <= _grid.tile_size * 1.35 \
		and not _grid.crosses_fence(_player.position, flag_foot())

# 예고를 들은 자리가 마당이면 바깥으로 나갔다가 접근할 때 시작한다.
func announced() -> void:
	_must_leave = _near_flag()

func try_start(weather: Resource) -> bool:
	if active or _iris.mask.visible or _player.interaction_blocked or _greeting.visible:
		return false
	if not _near_flag():
		_must_leave = false
		return false
	if _must_leave or _greeting.feast_held or not _greeting.festival_announced() or not _greeting.festival_ready(_inventory) \
			or (weather != null and weather.shelters_residents):
		return false
	var spots := _arrange()
	if spots.size() != GUESTS.size() + 2:
		return false
	active = true
	return_foot = _player.position
	return_facing = _player.facing
	_player.greeting_open = true
	_player.get_node("Tilling").clear_mouse_target()
	presentation_changed.emit()
	_iris.play(_set_scene.bind(spots), _welcome)
	return true

# 기존 구조물과 통행로는 유지하고, 출입 지점에 인접한 빈 칸에서 손님과 가구 자리를 잡는다.
func _arrange() -> PackedVector2Array:
	var yard: Vector2i = _grid.cell_at(_grid.headman_door)
	var options: Array[Vector2i] = []
	var start: Vector2 = _player.position
	for y in range(-1, 5):
		for x in range(-5, 6):
			var cell := yard + Vector2i(x, y)
			if cell == _grid.cell_at(start) or not _grid.resident_can_stand(cell) or _grid.is_farmland(cell):
				continue
			var foot: Vector2 = _grid.cell_center(cell)
			if not _grid.crosses_fence(start, foot):
				options.append(cell)
	if options.size() < 7:
		return PackedVector2Array()
	# 주민과 좌판이 둘러선 가운데 칸은 통로로 비워 둔다.
	var center := _take_spot(options, yard + Vector2i(-2, 2))
	var stall := _take_spot(options, yard + Vector2i(2, 2))
	var bench := _take_spot(options, yard + Vector2i(-3, 3))
	var headman := _take_spot(options, center + Vector2i(-1, 0))
	var shopkeeper := _take_spot(options, stall + Vector2i(0, -1))
	var woody := _take_spot(options, bench + Vector2i(-1, -1))
	var couple := _take_spot(options, center + Vector2i(1, 0))
	var result := PackedVector2Array()
	for cell: Vector2i in [headman, shopkeeper, woody, couple, stall, bench]:
		result.append(_grid.cell_center(cell))
	return result

func _take_spot(options: Array[Vector2i], target: Vector2i) -> Vector2i:
	options.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.distance_squared_to(target) < b.distance_squared_to(target))
	return options.pop_front()

func _set_scene(spots: PackedVector2Array) -> void:
	_grid.feast_feet = spots
	for i in GUESTS.size():
		var guest: Dictionary = GUESTS[i]
		var sprite := _sprite(guest.body, spots[i], guest.foot, guest.scale, guest.get("poses"))
		_add_guest_shadows(sprite, guest)
		_guests.append(sprite)
		var marker := _child_sprite(sprite, MARKER, Vector2(4, -guest.foot.y - 9), 1.0 / float(guest.scale))
		_markers.append(marker)
	var stall := _sprite(preload("res://assets/structures/shop_bench_repaired.png"), spots[4], Vector2(24, 36), 1.12)
	_sprite(preload("res://assets/structures/headman_bench.png"), spots[5], Vector2(16, 17), 1.3)
	_stock_stall(stall)

func _sprite(texture: Texture2D, foot: Vector2, anchor: Vector2, ratio: float, poses: SpriteFrames = null) -> Sprite2D:
	var sprite: Sprite2D = ResidentBody.new() if poses != null else Sprite2D.new()
	if sprite is ResidentBody:
		sprite.pose_frames = poses
		sprite.display_scale = 1.0
	sprite.texture = texture
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = false
	sprite.offset = -anchor
	sprite.position = foot
	sprite.scale = Vector2.ONE * _grid.tile_size / 32.0 * ratio
	add_child(sprite)
	if sprite is ResidentBody:
		sprite.set_process(false)
		sprite.face_direction(Vector2.DOWN)
	return sprite

func _add_guest_shadows(body: Sprite2D, guest: Dictionary) -> void:
	var feet: Array = guest.get("shadow_feet", [Vector2.ZERO])
	var width := 0.75 if feet.size() > 1 else 1.0
	var ratio: float = width / (float(guest.scale) * CHARACTER_ART.shadow_density)
	for foot: Vector2 in feet:
		var shadow := _child_sprite(body, CHARACTER_ART.shadow, foot, ratio)
		shadow.offset = CHARACTER_ART.shadow.get_size() * 0.5 - CHARACTER_ART.shadow_foot
		shadow.show_behind_parent = true

func _child_sprite(root: Sprite2D, texture: Texture2D, point: Vector2, ratio: float) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.position = point
	sprite.scale = Vector2.ONE * ratio
	root.add_child(sprite)
	return sprite

func _stock_stall(stall: Sprite2D) -> void:
	var season: String = _greeting.shop_order.season
	var seed: String = String(ShopOrder.BY_SEASON[season].id) + "_seed" if ShopOrder.BY_SEASON.has(season) else "young_radish_seed"
	var crop: Resource = _inventory.catalog[seed].crop
	var rare: int = mini(_inventory.progression.history.count("feast_order", crop.rare_id), 3)
	for i in 3:
		var id: String = crop.rare_id if i < rare else crop.id
		_child_sprite(stall, _inventory.catalog[id].icon, Vector2((i - 1) * 12, -21 + i % 2 * 2), 0.45)

func _welcome() -> void:
	_speak(0, [WELCOME], _player.finish_dialogue)

func interact(event: InputEvent) -> void:
	if _closing or _greeting.visible or _iris.mask.visible or event.is_echo():
		return
	var click := event as InputEventMouseButton
	if click:
		if click.button_index != MOUSE_BUTTON_LEFT or not click.pressed:
			return
	elif not event.is_action_pressed("use_tool"):
		return
	var best := -1
	var distance: float = _grid.tile_size * 1.65
	for i in _guests.size():
		var guest := _guests[i]
		if _heard[i] or _grid.crosses_fence(_player.position, guest.position):
			continue
		if click and not _hit(guest, click.position) and not _hit(_markers[i], click.position):
			continue
		var reach: float = _player.position.distance_to(guest.position)
		if reach < distance:
			best = i
			distance = reach
	if best >= 0:
		_speak(best, GUESTS[best].lines, _heard_guest.bind(best))

func _hit(sprite: Sprite2D, screen: Vector2) -> bool:
	return sprite.get_rect().has_point(sprite.get_global_transform_with_canvas().affine_inverse() * screen)

func _speak(index: int, lines: Array, done: Callable) -> void:
	var guest: Dictionary = GUESTS[index]
	_player.greeting_open = true
	var body := _guests[index]
	if body is ResidentBody:
		body.start_talking(_player)
	var portrait: Texture2D
	match index:
		1: portrait = SeedShop.portrait_for(SeedShop.Mood.HAPPY)
		2: portrait = Greeting.woody_portrait(Greeting.WoodyMood.HAPPY)
		_: portrait = guest.portrait
	var partner := CoupleDialogue.EUNJU if index == 3 else ""
	_greeting.guest_dialogue(guest.title, portrait, PackedStringArray(lines), done, partner)

func _heard_guest(index: int) -> void:
	var body := _guests[index]
	if body is ResidentBody:
		body.stop_talking()
		body.face_direction(Vector2.DOWN)
	_heard[index] = true
	_markers[index].hide()
	if _heard.all(func(heard: bool) -> bool: return heard):
		_closing = true
		_speak(0, [TOAST, GIFT], _leave)
	else:
		_player.finish_dialogue()

func next_seed() -> String:
	for i in Seasons.SEASONS.size():
		if Seasons.SEASONS[i].id == _grid.season_id:
			return String(ShopOrder.BY_SEASON[Seasons.id_at(i + 1)].id) + "_seed"
	return "young_radish_seed"

func _leave() -> void:
	_iris.play(_finish, _player.finish_dialogue)

func _finish() -> void:
	var seed := next_seed()
	# 수령 대기와 완료 상태는 같은 저장에 반영한다.
	_greeting.feast_held = true
	_inventory.grant_reward(seed, SEED_GIFT)
	_grid.feast_feet = PackedVector2Array()
	_player.position = return_foot
	_player.facing = return_facing
	_player.refresh_visual()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_guests.clear()
	_markers.clear()
	active = false
	_closing = false
	presentation_changed.emit()
	completed.emit()
