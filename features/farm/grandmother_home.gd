extends RefCounted

const SIZE := Vector2i(7, 6)
var lot := Rect2i()
var approach := Rect2i()
var bounds := Rect2()
var origin := Vector2.ZERO
var door := Vector2.ZERO
var dog_foot := Vector2.ZERO
var path := PackedVector2Array()
var outlines: Array[PackedVector2Array] = []
var indoors := false
var dog_away := false

func configure(grid: RefCounted, occupied := {}, saved: Variant = null, player_cell := Vector2i(-1, -1)) -> void:
	lot = Rect2i()
	approach = Rect2i()
	bounds = Rect2()
	path.clear()
	outlines.clear()
	var hall: Rect2i = grid.village_hall.lot
	if not hall.has_area():
		return
	# 광장 아래쪽에 대문을 맞추고, 기존 저장에서 서쪽이 차 있으면 동쪽을 쓴다.
	var sites: Array[Vector2i] = []
	for gap in range(0, 13):
		sites.append(Vector2i(hall.position.x - SIZE.x - gap, hall.end.y - SIZE.y))
		sites.append(Vector2i(hall.end.x + gap, hall.end.y - SIZE.y))
	if saved is Vector2i and sites.has(saved):
		sites.erase(saved)
		sites.push_front(saved)
	var world := Rect2i(Vector2i.ZERO, grid.size)
	for site in sites:
		var area := Rect2i(site, SIZE)
		if not world.encloses(area) or (site != saved and area.has_point(player_cell)):
			continue
		if not grid.village_hall.available(grid, area, occupied):
			continue
		var left := mini(area.end.x, hall.end.x)
		var right := maxi(area.position.x, hall.position.x)
		var road := Rect2i(left, hall.end.y - 1, right - left, 1)
		if road.has_area() and not grid.village_hall.available(grid, road, occupied):
			continue
		lot = area
		approach = road
		bounds = Rect2(Vector2(site) * grid.tile_size, Vector2(SIZE) * grid.tile_size)
		var pixel: float = grid.tile_size / 32.0
		origin = Vector2(site) * grid.tile_size + Vector2(16, 0) * pixel
		door = origin + Vector2(110, 93) * pixel
		dog_foot = origin + Vector2(78, 102) * pixel
		var turn := origin + Vector2(96, 176) * pixel
		path = PackedVector2Array([origin + Vector2(96, 143) * pixel, turn, Vector2(grid.village_hall.door.x, turn.y)])
		for box: Rect2 in [Rect2(16, 59, 120, 34), Rect2(135, 81, 41, 26),
				Rect2(4, 78, 12, 62), Rect2(176, 78, 12, 62),
				Rect2(4, 137, 65, 6), Rect2(124, 137, 64, 6)]:
			outlines.append(grid._rect_walking_outline(Rect2(origin + box.position * pixel, box.size * pixel)))
		return

func blocks_tree(cell: Vector2i) -> bool:
	return lot.has_area() and (lot.grow_side(SIDE_BOTTOM, 2).has_point(cell) or approach.has_point(cell))

func contains(cell: Vector2i) -> bool:
	return lot.has_point(cell) or approach.has_point(cell)
