extends RefCounted

# 앞쪽 예약 칸은 퀵슬롯이다. 등록된 스택만 자동 입고에 사용한다.
var slots: Array[Dictionary] = []
var limit: int
var reserved: int
# 설치한 상자는 저장된 고유 번호를 사용한다. 독립 보관함은 인스턴스별로 구분한다.
var storage_key := "temp_%d" % get_instance_id()
var item_limits: Dictionary = {}

func _init(capacity: int, stack_limit: int, quick_count := 0, limits: Dictionary = {}) -> void:
	limit = stack_limit
	reserved = quick_count
	item_limits = limits.duplicate()
	slots.resize(capacity)

func max_stack(id: String) -> int:
	return int(item_limits.get(id, limit))

# 이전 저장의 중첩 도구를 빈칸으로 분리한다. 공간이 없으면 원본을 검증에서 거절한다.
func separated_tools(saved: Array, saved_reserved := reserved) -> Array:
	var result := saved.duplicate(true)
	for i in result.size():
		if not result[i] is Dictionary:
			return saved
		var id := String(result[i].get("id", ""))
		var count: Variant = result[i].get("count", 0)
		if id.is_empty() or max_stack(id) != 1 or typeof(count) != TYPE_INT or count <= 1 or count > limit:
			continue
		result[i].count = 1
		for j in range(saved_reserved, result.size()):
			if result[j] is Dictionary and result[j].is_empty() and count > 1:
				result[j] = {"id": id, "count": 1}
				count -= 1
		if count > 1:
			return saved
	return result

func item(index: int) -> String:
	return slots[index].get("id", "") if index >= 0 and index < slots.size() else ""

func count_at(index: int) -> int:
	return slots[index].get("count", 0) if index >= 0 and index < slots.size() else 0

func find(id: String, start := 0, end := -1) -> int:
	for i in range(start, slots.size() if end < 0 else end):
		if item(i) == id:
			return i
	return -1

func total(id: String) -> int:
	var count := 0
	for i in slots.size():
		if item(i) == id:
			count += count_at(i)
	return count

func room(id: String, start := 0) -> int:
	var space := 0
	for i in range(start, slots.size()):
		if item(i) == id or (i >= reserved and slots[i].is_empty()):
			space += max_stack(id) - count_at(i)
	return space

func put_at(index: int, id: String, amount: int) -> void:
	if slots[index].is_empty():
		slots[index] = {"id": id, "count": 0}
	var stack := slots[index]
	stack.count += amount

func put(id: String, amount: int, start := 0) -> bool:
	if id.is_empty() or amount <= 0 or room(id, start) < amount:
		return false
	var placed := 0
	for empty_pass in [false, true]:
		for i in range(start, slots.size()):
			if empty_pass:
				if i < reserved or not slots[i].is_empty():
					continue
			elif item(i) != id:
				continue
			var count := mini(amount - placed, max_stack(id) - count_at(i))
			if count > 0:
				put_at(i, id, count)
				placed += count
			if placed == amount:
				return true
	return false

func take_at(index: int, count: int) -> void:
	var stack := slots[index]
	stack.count -= count
	if stack.count == 0:
		slots[index] = {}

func _refill_registered(index: int, id: String) -> void:
	if index >= reserved or not slots[index].is_empty():
		return
	var spare := find(id, reserved)
	if spare >= 0:
		slots[index] = slots[spare]
		slots[spare] = {}

func take(id: String, amount: int) -> void:
	while amount > 0:
		var index := find(id)
		var count := mini(amount, count_at(index))
		take_at(index, count)
		_refill_registered(index, id)
		amount -= count

func move_inside(source: int, dest: int, amount: int) -> bool:
	var id := item(source)
	if source == dest or id.is_empty() or dest < reserved or dest >= slots.size():
		return false
	if not item(dest).is_empty() and item(dest) != id:
		return false
	if amount <= 0 or amount > count_at(source) or amount > max_stack(id) - count_at(dest):
		return false
	take_at(source, amount)
	put_at(dest, id, amount)
	return true

func tidy() -> void:
	var stacks := slots.slice(reserved)
	stacks.sort_custom(func(a: Dictionary, b: Dictionary): return String(a.get("id", "")) < String(b.get("id", "")))
	for i in range(reserved, slots.size()):
		slots[i] = {}
	for stack in stacks:
		if not stack.is_empty():
			put(stack.id, stack.count, reserved)
