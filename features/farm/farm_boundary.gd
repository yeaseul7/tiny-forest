extends RefCounted

const SIDES := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
var bed: Rect2i
var home: Rect2i
var extra: Dictionary[Vector2i, bool] = {}
var fences: Dictionary[Vector3i, bool] = {}
var drops: Dictionary[Vector2i, int] = {}
var bounds: Rect2i

func _init(starting_bed: Rect2i, farm_area: Rect2i) -> void:
	bed = starting_bed
	home = farm_area
	bounds = bed
	for y in range(bed.position.y, bed.end.y):
		for x in range(bed.position.x, bed.end.x):
			var cell := Vector2i(x, y)
			for direction: Vector2i in SIDES:
				var neighbor := cell + direction
				if not bed.has_point(neighbor) and neighbor != gate_cell():
					fences[edge(cell, neighbor)] = true

func gate_cell() -> Vector2i:
	return Vector2i(bed.get_center().x, bed.end.y)

func has_cell(cell: Vector2i) -> bool:
	return bed.has_point(cell) or extra.has(cell)

# 두 칸이 가리키는 같은 변을 왼쪽 또는 위쪽 끝점 하나로 식별한다.
static func edge(a: Vector2i, b: Vector2i) -> Vector3i:
	var vertex := a.max(b)
	return Vector3i(vertex.x, vertex.y, int(a.x != b.x))

static func edge_cells(key: Vector3i) -> Array[Vector2i]:
	var cell := Vector2i(key.x, key.y)
	return [cell, cell + (Vector2i.UP if key.z == 0 else Vector2i.LEFT)]

func outer_edge(key: Vector3i) -> bool:
	var pair := edge_cells(key)
	return has_cell(pair[0]) != has_cell(pair[1])

func add_cell(cell: Vector2i) -> int:
	var returned := 0
	for direction: Vector2i in SIDES:
		if fences.erase(edge(cell, cell + direction)):
			returned += 1
	extra[cell] = true
	bounds = bounds.merge(Rect2i(cell, Vector2i.ONE))
	return returned

func snapshot() -> Dictionary:
	return {"cells": extra.keys(), "fences": fences.keys(), "drops": drops.duplicate()}

# 새 모델에 먼저 읽는다. 실패한 저장이 현재 밭이나 가방을 부분 변경하지 않는다.
func read_saved(data: Variant) -> bool:
	if data == null:
		return true
	if not data is Dictionary or not data.get("cells") is Array or not data.get("fences") is Array or not data.get("drops") is Dictionary:
		return false
	for cell in data.cells:
		if not cell is Vector2i or not home.has_point(cell) or has_cell(cell) or cell == gate_cell():
			return false
		extra[cell] = true
		bounds = bounds.merge(Rect2i(cell, Vector2i.ONE))
	var remaining := extra.duplicate()
	var queue: Array[Vector2i] = []
	for cell: Vector2i in extra:
		for dir: Vector2i in SIDES:
			if bed.has_point(cell + dir):
				queue.append(cell)
				remaining.erase(cell)
				break
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for dir: Vector2i in SIDES:
			if remaining.erase(cell + dir):
				queue.append(cell + dir)
	if not remaining.is_empty():
		return false
	var starting_fences := fences.duplicate()
	fences.clear()
	for key in data.fences:
		if not key is Vector3i or key.z not in [0, 1] or not outer_edge(key) or fences.has(key) or key == edge(gate_cell(), gate_cell() + Vector2i.UP):
			return false
		fences[key] = true
	if extra.is_empty() and fences != starting_fences:
		return false
	for cell in data.drops:
		var count: Variant = data.drops[cell]
		if not cell is Vector2i or not extra.has(cell) or not count is int or count < 1 or count > 4:
			return false
		drops[cell] = count
	return true
