extends RefCounted

const Chest = preload("res://features/storage/wooden_chest.gd")
const BED := "camp_bed"
const BOX := Chest.ITEM
const SIZE := Vector2i(7, 3)
const ENTRY := Vector2i(3, 2)
const NONE := Vector2i(-1, -1)
const ORIGIN := Vector2(32, 72)
const TILE := 32
const ART := {
	BED: preload("res://assets/structures/starter_tent/camp_bed.png"),
	BOX: preload("res://assets/structures/starter_tent/plank_chest.png"),
}
var items: Dictionary[Vector2i, String] = {}
var boxes: Dictionary[Vector2i, Chest] = {}
var capacity := 12
var upgraded := false

func area() -> Rect2i:
	return Rect2i(-3, 0, 13, 3) if upgraded else Rect2i(Vector2i.ZERO, SIZE)


static func cell_at(point: Vector2) -> Vector2i:
	return Vector2i(((point - ORIGIN) / TILE).floor())

static func bounds(cell: Vector2i, item: String) -> Rect2:
	return Rect2(ORIGIN + Vector2(cell) * TILE, Vector2(TILE, TILE * 2 if item == BED else TILE))

func anchor(cell: Vector2i) -> Vector2i:
	if items.has(cell):
		return cell
	if items.get(cell + Vector2i.UP) == BED:
		return cell + Vector2i.UP
	return NONE

# 문까지의 통로와 가구 앞 사용 공간을 남긴다. 배치 중에는 원래 위치를 비운 것으로 계산한다.
static func valid_layout(plan: Dictionary, floor_area := Rect2i(Vector2i.ZERO, SIZE)) -> bool:
	var blocked := {}
	for cell: Vector2i in plan:
		for offset in (2 if plan[cell] == BED else 1):
			var here := cell + Vector2i.DOWN * offset
			if here == ENTRY or not floor_area.has_point(here) or blocked.has(here):
				return false
			blocked[here] = true
	var open: Array[Vector2i] = [ENTRY]
	for here in open:
		for direction: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := here + direction
			if floor_area.has_point(next) and not blocked.has(next) and not open.has(next):
				open.append(next)
	if open.size() + blocked.size() != floor_area.get_area():
		return false
	for cell: Vector2i in plan:
		if plan[cell] == BED:
			if blocked.has(cell + Vector2i.DOWN * 2):
				return false
		elif not open.any(func(point: Vector2i): return point.distance_squared_to(cell) == 1):
			return false
	return true

func allowed(cell: Vector2i, item: String, from: Vector2i, foot: Vector2) -> bool:
	if not ART.has(item) or (from != NONE and items.get(from) != item):
		return false
	if bounds(cell, item).grow(2).has_point(foot):
		return false
	var plan := items.duplicate()
	plan.erase(from)
	if plan.has(cell):
		return false
	plan[cell] = item
	return valid_layout(plan, area())

func place(inv: RefCounted, cell: Vector2i, item: String, from: Vector2i, foot: Vector2) -> bool:
	if not allowed(cell, item, from, foot):
		return false
	if from == NONE:
		if not inv.remove_item(item, 1):
			return false
		if item == BOX:
			# 실외 상자의 양수 번호와 겹치지 않고 이동해도 수확물 출처를 유지한다.
			var id := -1
			while boxes.values().any(func(box: Chest): return box.id == id):
				id -= 1
			boxes[cell] = Chest.new(id, cell, capacity, inv.store.limit, inv.store.item_limits)
	else:
		items.erase(from)
		if item == BOX:
			var box := boxes[from]
			boxes.erase(from)
			box.cell = cell
			boxes[cell] = box
	items[cell] = item
	if from == NONE:
		inv.progression.record_action("place", item)
	return true

func take_back(inv: RefCounted, cell: Vector2i) -> String:
	if not items.has(cell):
		return tr("설치물을 선택하세요.")
	if boxes.has(cell) and boxes[cell].store.slots.any(func(stack): return not stack.is_empty()):
		return tr("상자를 먼저 비워 주세요.")
	if not inv.add_item(items[cell], 1):
		return tr("인벤토리 공간이 부족해요.")
	if boxes.has(cell) and boxes[cell].store.slots.size() == 24:
		inv.grant_reward("chest_upgrade", 1)
	inv.progression.record_action("recover", items[cell])
	items.erase(cell)
	boxes.erase(cell)
	return ""

func snapshot() -> Array:
	var result := []
	for cell in items:
		var entry := {"cell": cell, "item": items[cell]}
		if boxes.has(cell):
			entry.id = boxes[cell].id
			entry.slots = boxes[cell].store.slots.duplicate(true)
		result.append(entry)
	return result

func restore(data: Variant, inv: RefCounted, slots: int) -> bool:
	if not data is Array or data.size() > area().get_area():
		return false
	var plan: Dictionary[Vector2i, String] = {}
	var loaded: Dictionary[Vector2i, Chest] = {}
	var ids := {}
	for entry in data:
		if not entry is Dictionary or not entry.get("cell") is Vector2i or not entry.get("item") is String or not ART.has(entry.item) or plan.has(entry.cell):
			return false
		plan[entry.cell] = entry.item
		if entry.item == BOX:
			if not entry.get("id") is int or entry.id >= 0 or ids.has(entry.id) or not entry.get("slots") is Array or entry.slots.size() not in [slots, 24]:
				return false
			ids[entry.id] = true
			var box := Chest.new(entry.id, entry.cell, entry.slots.size(), inv.store.limit, inv.store.item_limits)
			for stack in entry.slots:
				if not stack is Dictionary:
					return false
				if stack.is_empty():
					continue
				if not stack.get("id") is String or not inv.catalog.has(stack.id) or not stack.get("count") is int or stack.count < 1 or stack.count > inv.store.max_stack(stack.id):
					return false
			box.store.slots.assign(entry.slots.duplicate(true))
			loaded[entry.cell] = box
	if not valid_layout(plan, area()):
		return false
	capacity = slots
	items = plan
	boxes = loaded
	return true
