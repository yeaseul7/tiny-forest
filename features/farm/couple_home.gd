extends RefCounted

# 집 그림의 왼쪽 위를 기준으로 문턱, 열린 대문, 앞길을 왕복한다.
const LOT_SIZE := Vector2i(5, 4)
const TIMES := [0.0, 3.0, 5.0, 6.4, 7.6, 8.4, 13.0, 13.8, 15.0, 16.4, 18.4, 23.0]
const STOPS := [Vector2(116,101), Vector2(116,101), Vector2(72,101), Vector2(72,68),
	Vector2(96,68), Vector2(96,53), Vector2(96,53), Vector2(96,68), Vector2(72,68),
	Vector2(72,101), Vector2(116,101), Vector2(116,101)]
const PERIOD := 23.0
const PARTNER_OFFSET := 12.0
var lot := Rect2i()
var origin := Vector2.ZERO
var pixel := 1.0
var time := 0.0
var foot := Vector2.ZERO
var facing: StringName = &"idle"
var indoors := false
var sheltered := false:
	set(value):
		if value and not sheltered and lot.has_area():
			_sample(12.5)
		sheltered = value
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
		if not _available(grid, site, occupied):
			continue
		lot = site
		pixel = grid.tile_size / 32.0
		origin = Vector2(cell) * grid.tile_size + Vector2(8, 6) * pixel
		# 현관과 두 사람이 지나는 대문 사이에는 충돌체를 두지 않는다.
		for box: Rect2 in [Rect2(16,27,110,25), Rect2(5,51,8,28), Rect2(131,51,8,28),
				Rect2(0,78,53,5), Rect2(91,78,53,5)]:
			outlines.append(grid._rect_walking_outline(Rect2(origin + box.position * pixel, box.size * pixel)))
		_sample(fposmod(saved_time, PERIOD))
		return

func _available(grid: RefCounted, site: Rect2i, occupied: Dictionary) -> bool:
	if site.intersects(grid.cabin_lot.merge(grid.cabin_front(grid.cabin_lot.position))) or site.intersects(grid.headman_lot) or site.intersects(grid.bed_rect.grow(1)):
		return false
	if not grid.is_clear_village_site(site, occupied):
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
	return lot.has_area() and not indoors and not sheltered

func _sample(at: float) -> void:
	time = at
	var i := 1
	while i < TIMES.size() - 1 and time >= TIMES[i]:
		i += 1
	var a: Vector2 = STOPS[i - 1]
	var b: Vector2 = STOPS[i]
	foot = origin + a.lerp(b, inverse_lerp(TIMES[i - 1], TIMES[i], time)) * pixel
	indoors = i == 6
	if a == b:
		facing = &"idle"
	elif a.x != b.x:
		facing = &"right" if b.x > a.x else &"left"
	else:
		facing = &"down" if b.y > a.y else &"up"

func advance(delta: float, player_foot: Vector2) -> void:
	if not lot.has_area() or sheltered:
		return
	var last_time := time
	var previous := foot
	_sample(fposmod(time + minf(delta, 0.1), PERIOD))
	if not outside():
		return
	for side in [-1, 1]:
		var offset := Vector2(side * PARTNER_OFFSET * pixel, 0)
		var next := foot + offset - player_foot
		if absf(next.x) < 16 * pixel and absf(next.y) < 9 * pixel and next.length_squared() <= (previous + offset - player_foot).length_squared():
			_sample(last_time)
			facing = &"idle"
			return
