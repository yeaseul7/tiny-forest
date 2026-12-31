extends RefCounted

# 개인 농지 경계와 분리한다. 빈 저장은 아직 시작하지 않은 밭이다.
signal raked(cell: Vector2i, milestone: String)

const START_DAY := 18 # 첫해 봄 19일, 경과 일수 기준
const BED := Rect2i(12, 44, 13, 6)
const SITE := Rect2i(12, 43, 16, 8)
const ORIGIN := Vector2(BED.position) * 32
const BOUNDS := Rect2(Vector2(SITE.position) * 32, Vector2(SITE.size) * 32)
const CHEST := Vector2(436, 195)
const TRUCK := Vector2(481, 149)
const FEET := [Vector2(57, 161), Vector2(139, 76), Vector2(334, 133)]
const POSTS := [Vector2(102, 137), Vector2(232, 74), Vector2(363, 137)]
const VISITORS := ["field_plaid", "field_hat"]
# 각 후보군에서 하나씩 뽑아 작업자 발밑과 울타리를 피한다.
const PATCHES := [
	[14, 15, 16, 27, 28], [18, 19, 20, 31, 32], [22, 23, 24, 35, 37],
	[42, 43, 44, 55, 56], [46, 47, 48, 59, 60], [50, 51, 61, 63, 64],
]
const RAILS := [Rect2(0, -5, 160, 0), Rect2(288, -5, 128, 0), Rect2(0, 207, 64, 0), Rect2(352, 207, 64, 0)]
var enabled := false
var started := false
var pending: Array[Vector2i] = []
var borrowed := false
var arrival_left := 0.0
var headman_present := false
var resting := false
var complete: bool:
	get: return started and pending.is_empty()

func reserved(cell: Vector2i) -> bool:
	return enabled and SITE.has_point(cell)

func _cell(index: int) -> Vector2i:
	return BED.position + Vector2i(index % BED.size.x, index / BED.size.x)

func begin() -> void:
	if started or not enabled:
		return
	for group in PATCHES:
		pending.append(_cell(group.pick_random()))
	started = true

func can_rake(cell: Vector2i, foot: Vector2) -> bool:
	return borrowed and not resting and BOUNDS.has_point(foot) and cell in pending \
		and foot.distance_to((Vector2(cell) + Vector2.ONE * 0.5) * 32) <= 48.0

func rake(cell: Vector2i, foot: Vector2) -> bool:
	if not can_rake(cell, foot):
		return false
	pending.erase(cell)
	if complete:
		borrowed = false
	var first := pending.size() == PATCHES.size() - 1
	raked.emit(cell, "field_last" if complete else "field_first" if first else "")
	return true

func snapshot() -> Dictionary:
	var left := []
	for cell in pending:
		var offset := cell - BED.position
		left.append(offset.y * BED.size.x + offset.x)
	return {"remaining": left} if started else {}

func restore(data: Variant, today: int, affinity: RefCounted) -> bool:
	if not data is Dictionary:
		return false
	var remaining: Variant = data.get("remaining", [])
	if not data.is_empty() and (not enabled or today < START_DAY or not data.has("remaining")):
		return false
	if not remaining is Array or remaining.size() > PATCHES.size():
		return false
	var cells: Array[Vector2i] = []
	var used := {}
	for index in remaining:
		if not index is int:
			return false
		var zone := PATCHES.find_custom(func(group): return index in group)
		if zone < 0 or used.has(zone):
			return false
		used[zone] = true
		cells.append(_cell(index))
	var first: bool = not data.is_empty() and cells.size() < PATCHES.size()
	var last: bool = first and cells.is_empty()
	if first != affinity.rewarded("field_first") or last != affinity.rewarded("field_last"):
		return false
	for visitor in VISITORS:
		if affinity.score(visitor) != int(first) + int(last):
			return false
	started = not data.is_empty()
	pending = cells
	borrowed = false
	return true
