extends RefCounted

# 앞쪽 예약 칸은 퀵슬롯이다. 등록된 스택만 자동 입고에 사용한다.
var slots: Array[Dictionary] = []
var limit: int
var reserved: int
var next_expiry := INF

func _init(capacity: int, stack_limit: int, quick_count := 0) -> void:
	limit = stack_limit
	reserved = quick_count
	slots.resize(capacity)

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
			space += limit - count_at(i)
	return space

func put_at(index: int, id: String, amount: int, dates: Array) -> void:
	if slots[index].is_empty():
		slots[index] = {"id": id, "count": 0, "dates": []}
	var stack := slots[index]
	stack.count += amount
	if not dates.is_empty():
		stack.dates.append_array(dates)
		stack.dates.sort()
		next_expiry = minf(next_expiry, stack.dates[0])

func put(id: String, amount: int, dates: Array = [], start := 0) -> bool:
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
			var count := mini(amount - placed, limit - count_at(i))
			if count > 0:
				put_at(i, id, count, dates.slice(placed, placed + count))
				placed += count
			if placed == amount:
				return true
	return false

func take_at(index: int, count: int) -> Array:
	var stack := slots[index]
	var dates: Array = stack.dates.slice(0, count)
	stack.count -= count
	if stack.count == 0:
		slots[index] = {}
	elif not dates.is_empty():
		stack.dates = stack.dates.slice(count)
	return dates

func oldest(id: String) -> int:
	var best := -1
	var earliest := INF
	for i in slots.size():
		if item(i) != id:
			continue
		if slots[i].dates.is_empty():
			return i
		if slots[i].dates[0] < earliest:
			earliest = slots[i].dates[0]
			best = i
	return best

func _refill_registered(index: int, id: String) -> void:
	if index >= reserved or not slots[index].is_empty():
		return
	var spare := find(id, reserved)
	if spare >= 0:
		slots[index] = slots[spare]
		slots[spare] = {}

func take(id: String, amount: int) -> void:
	# 서로 다른 시각에 받은 스택이 섞여 있어도 가장 오래된 개체부터 소비한다.
	while amount > 0:
		var index := oldest(id)
		var count := mini(amount, count_at(index)) if slots[index].dates.is_empty() else 1
		take_at(index, count)
		_refill_registered(index, id)
		amount -= count

func expire(now: float) -> Dictionary[String, int]:
	var spoiled: Dictionary[String, int] = {}
	if now < next_expiry:
		return spoiled
	next_expiry = INF
	var emptied := {}
	for i in slots.size():
		var dates: Array = slots[i].get("dates", [])
		var count := 0
		while count < dates.size() and dates[count] <= now:
			count += 1
		if count > 0:
			var id := item(i)
			spoiled[id] = spoiled.get(id, 0) + count
			take_at(i, count)
			if i < reserved and slots[i].is_empty():
				emptied[i] = id
		if count < dates.size():
			next_expiry = minf(next_expiry, dates[count])
	for i: int in emptied:
		_refill_registered(i, emptied[i])
	return spoiled

# 동일 품목의 다른 묶음에 더 오래된 수확물이 있으면 날짜만 교환한다.
# 선택한 칸에서 수량을 빼면서도 보관함 전체의 선입선출을 유지한다.
func take_for_transfer(index: int, amount: int) -> Array:
	if slots[index].dates.is_empty():
		return take_at(index, amount)
	var id := item(index)
	var outgoing := take_at(index, amount)
	for i in range(outgoing.size() - 1, -1, -1):
		var earliest := oldest(id)
		if earliest < 0 or slots[earliest].dates[0] >= outgoing[i]:
			continue
		var dates: Array = slots[earliest].dates
		var swap = dates.pop_front()
		dates.append(outgoing[i])
		dates.sort()
		outgoing[i] = swap
	outgoing.sort()
	return outgoing

func move_inside(source: int, dest: int, amount: int) -> bool:
	var id := item(source)
	if source == dest or id.is_empty() or dest < reserved or dest >= slots.size():
		return false
	if not item(dest).is_empty() and item(dest) != id:
		return false
	if amount <= 0 or amount > count_at(source) or amount > limit - count_at(dest):
		return false
	var dates := take_at(source, amount)
	put_at(dest, id, amount, dates)
	return true

func tidy() -> void:
	var stacks := slots.slice(reserved)
	stacks.sort_custom(func(a: Dictionary, b: Dictionary): return String(a.get("id", "")) < String(b.get("id", "")))
	for i in range(reserved, slots.size()):
		slots[i] = {}
	for stack in stacks:
		if not stack.is_empty():
			put(stack.id, stack.count, stack.dates, reserved)
