extends RefCounted

# 집 그림의 왼쪽 위를 기준으로 문턱, 열린 대문, 앞길을 왕복한다.
const LOT_SIZE := Vector2i(5, 4)
const HOUSE_HEIGHT_SCALE := 1.35
const ACTOR_SCALE := 1.05
const SEATED_SIZE := Vector2(44, 42)
# 평상의 발선에서 마루 앞으로 내려와 현관 쪽으로 함께 걷는다.
const SEAT := Vector2(56, 58)
const DOOR := Vector2(96, 53)
const RISE_SECONDS := 0.625
const WALK_SECONDS := 3.15
const TRIP_END := RISE_SECONDS + WALK_SECONDS
const STOPS := [SEAT, SEAT, Vector2(56, 67), Vector2(96, 67), DOOR]
const TIMES := [0.0, RISE_SECONDS, RISE_SECONDS + 0.45, RISE_SECONDS + 2.45, TRIP_END]
const PARTNER_OFFSET := 12.0
var lot := Rect2i()
var origin := Vector2.ZERO
var pixel := 1.0
var time := 0.0
var foot := Vector2.ZERO
var facing: StringName = &"idle"
var indoors: bool:
	get:
		return time >= TRIP_END
var sheltered := false
var outlines: Array[PackedVector2Array] = []

func configure(grid: RefCounted, occupied: Dictionary, preferred: Vector2i, saved_time := 0.0) -> void:
	lot = Rect2i()
	outlines.clear()
	if grid.home.size.x < 20 or grid.home.size.y < 12:
		return
	var candidates: Array[Vector2i] = []
	for y in range(grid.home.position.y, grid.home.end.y - LOT_SIZE.y + 1):
		for x in range(grid.home.position.x, grid.home.end.x - LOT_SIZE.x + 1):
			candidates.append(Vector2i(x, y))
	candidates.sort_custom(func(a: Vector2i, b: Vector2i): return a.distance_squared_to(preferred) < b.distance_squared_to(preferred))
	for cell in candidates:
		var site := Rect2i(cell, LOT_SIZE)
		if not can_use_site(grid, site, occupied):
			continue
		lot = site
		pixel = grid.tile_size / 32.0
		origin = Vector2(cell) * grid.tile_size + Vector2(8, 6) * pixel
		# 현관과 두 사람이 지나는 대문 사이에는 충돌체를 두지 않는다.
		for box: Rect2 in [Rect2(16,27,110,25), Rect2(5,51,8,28), Rect2(131,51,8,28),
				Rect2(0,78,53,5), Rect2(91,78,53,5)]:
			outlines.append(grid._rect_walking_outline(Rect2(origin + box.position * pixel, box.size * pixel)))
		_place(clampf(saved_time, 0.0, TRIP_END))
		return

func can_use_site(grid: RefCounted, site: Rect2i, occupied: Dictionary) -> bool:
	if not grid.home.encloses(site) or site.intersects(grid.cabin_lot.merge(grid.cabin_front(grid.cabin_lot.position))) or site.intersects(grid.headman_lot) or site.intersects(grid.bed_rect.grow(1)):
		return false
	if site.intersects(grid.farm_meadow) or not grid.is_clear_village_site(site, occupied):
		return false
	for y in range(site.position.y, site.end.y):
		for x in range(site.position.x, site.end.x):
			var cell := Vector2i(x, y)
			if grid.surface_at(cell) != grid.Surface.GRASS or grid.is_woody_site(cell) or grid.is_shop_clearing(cell) or grid.village_paths.has_resident_path(cell) or grid.village_paths.cabin_cells.has(cell) or grid.village_paths.shop_cells.has(cell) or grid.forage.has(cell):
				return false
			for corner in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
				if grid.sprinklers.has(cell + Vector2i(corner)):
					return false
	return true

func outside() -> bool:
	return lot.has_area() and not indoors

func resident_feet() -> PackedVector2Array:
	if not outside():
		return PackedVector2Array()
	var offset := Vector2.RIGHT * PARTNER_OFFSET * pixel
	return PackedVector2Array([foot - offset, foot + offset])

func door_foot() -> Vector2:
	return origin + DOOR * pixel

func gate_foot() -> Vector2:
	return origin + Vector2(72, 82) * pixel

func at_door() -> bool:
	return outside() and time >= TRIP_END - 0.62

func _place(at: float) -> void:
	time = at
	var segment := 1
	while segment < TIMES.size() - 1 and time > TIMES[segment]:
		segment += 1
	var from: Vector2 = STOPS[segment - 1]
	var to: Vector2 = STOPS[segment]
	foot = origin + from.lerp(to, inverse_lerp(TIMES[segment - 1], TIMES[segment], time)) * pixel
	if time == 0.0:
		facing = &"seated"
	elif time <= RISE_SECONDS:
		facing = &"rise"
	elif indoors:
		facing = &"idle"
	else:
		var motion := to - from if sheltered else from - to
		if absf(motion.x) > absf(motion.y):
			facing = &"right" if motion.x > 0 else &"left"
		else:
			facing = &"down" if motion.y > 0 else &"up"

func set_weather(stay_inside: bool, settle := false) -> void:
	sheltered = stay_inside
	if settle and lot.has_area():
		_place(TRIP_END if sheltered else 0.0)

func advance(delta: float, player_foot: Vector2) -> void:
	if not lot.has_area():
		return
	var target := TRIP_END if sheltered else 0.0
	while delta > 0.0 and time != target:
		var previous_time := time
		var previous := foot
		var step := minf(delta, 0.1)
		delta -= step
		_place(move_toward(time, target, step))
		for partner in resident_feet():
			var toward := partner - player_foot
			if absf(toward.x) < 16 * pixel and absf(toward.y) < 9 * pixel \
					and (previous_time >= TRIP_END or toward.length_squared() < (toward - foot + previous).length_squared()):
				_place(previous_time)
				if time > RISE_SECONDS and not indoors:
					facing = &"idle"
				return
