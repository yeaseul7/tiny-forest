extends RefCounted

const SIDES := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
var east_gate: bool
var bed: Rect2i
var home: Rect2i
var extra: Dictionary[Vector2i, bool] = {}
var posts: Dictionary[Vector2i, bool] = {}
var peak_posts := 0
var drops: Dictionary[Vector2i, int] = {}
var bounds: Rect2i

func _init(starting_bed: Rect2i, farm_area: Rect2i, opens_east := false) -> void:
	east_gate = opens_east
	bed = starting_bed
	home = farm_area
	bounds = bed

func gate_cell() -> Vector2i:
	if east_gate:
		return bed.end + Vector2i.UP
	return Vector2i(bed.get_center().x, bed.end.y)

func has_cell(cell: Vector2i) -> bool:
	return bed.has_point(cell) or extra.has(cell)

# 기둥만 저장하고 실제 난간과 미리보기는 같은 상하좌우 이웃으로 결정한다.
func connections(cell: Vector2i) -> Array[Vector2i]:
	var neighbors: Array[Vector2i] = []
	for direction: Vector2i in SIDES:
		if posts.has(cell + direction):
			neighbors.append(direction)
	return neighbors

func add_cell(cell: Vector2i) -> bool:
	extra[cell] = true
	bounds = bounds.merge(Rect2i(cell, Vector2i.ONE))
	return posts.erase(cell)

func snapshot() -> Dictionary:
	return {"cells": extra.keys(), "posts": posts.keys(), "peak_posts": peak_posts, "drops": drops.duplicate()}

# 새 모델에 먼저 읽는다. 실패한 저장이 현재 밭이나 가방을 부분 변경하지 않는다.
func read_saved(data: Variant) -> bool:
	if data == null:
		return true
	if not data is Dictionary or not data.get("cells") is Array or not data.get("drops") is Dictionary:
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
	for cell in data.drops:
		var count: Variant = data.drops[cell]
		if not cell is Vector2i or not home.has_point(cell) or not count is int or count < 1 or count > 0x7fffffff:
			return false
		drops[cell] = count
	posts.clear()
	if not data.has("posts"):
		if not _read_old_edges(data.get("fences")):
			return false
		peak_posts = posts.size()
		return true
	if not data.posts is Array or data.has("fences"):
		return false
	for cell in data.posts:
		if not cell is Vector2i or not home.has_point(cell) or has_cell(cell) or cell == gate_cell() or posts.has(cell):
			return false
		posts[cell] = true
	var peak: Variant = data.get("peak_posts", posts.size())
	if not peak is int or peak < posts.size() or peak > home.get_area():
		return false
	peak_posts = peak
	return true

# 옛 저장은 한 변당 한 개였다. 같은 바깥 칸을 공유하는 변의 여분도 보존한다.
func _read_old_edges(edges: Variant) -> bool:
	if not edges is Array:
		return false
	var seen := {}
	for key in edges:
		if not key is Vector3i or key.z not in [0, 1] or seen.has(key):
			return false
		seen[key] = true
		var a := Vector2i(key.x, key.y)
		var b := a + (Vector2i.UP if key.z == 0 else Vector2i.LEFT)
		if has_cell(a) == has_cell(b):
			return false
		var outside := b if has_cell(a) else a
		var inside := a if has_cell(a) else b
		if outside == gate_cell() or not home.has_point(outside) or posts.has(outside):
			drops[inside] = drops.get(inside, 0) + 1
		else:
			posts[outside] = true
	# 기본 울타리의 두 면이 남아 있으면 그 사이에 원래 서 있던 모서리 기둥도 잇는다.
	var ring := bed.grow(1)
	for x in [ring.position.x, ring.end.x - 1]:
		for y in [ring.position.y, ring.end.y - 1]:
			var corner := Vector2i(x, y)
			var inward := (bed.get_center() - corner).sign()
			if home.has_point(corner) and not has_cell(corner) and posts.has(corner + Vector2i(inward.x, 0)) and posts.has(corner + Vector2i(0, inward.y)):
				posts[corner] = true
	return true
