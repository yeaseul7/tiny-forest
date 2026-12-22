extends RefCounted

signal recorded(action: String, item: String, detail: String, amount: int)

# 완료된 행동을 종류·품목·도구 또는 출처별로 합산한다. 플레이 시간에 따라 로그 행이 늘지 않는다.
var records: Dictionary[String, int] = {}

func record(action: String, item := "", detail := "", amount := 1) -> void:
	var key := "/".join([action, item, detail])
	records[key] = records.get(key, 0) + amount
	recorded.emit(action, item, detail, amount)

func count(action: String, item := "", detail := "") -> int:
	return evaluate({"action": action, "items": [item] if item != "" else [], "detail": detail})

func evaluate(condition: Dictionary, delivery_crops: Dictionary[String, Resource] = {}) -> int:
	var total := 0
	var distinct := {}
	for key in records:
		var parts := key.split("/")
		var action: Variant = condition.action
		if (action is Array and parts[0] not in action) or (action is String and parts[0] != action):
			continue
		var item := parts[1]
		if parts[0] == "deliver" and delivery_crops.has(item):
			item = delivery_crops[item].id
		var items: Array = condition.get("items", [])
		if not items.is_empty() and item not in items:
			continue
		if condition.get("detail", "") != "" and parts[2] != condition.detail:
			continue
		total += records[key]
		distinct[item] = true
	return distinct.size() if condition.get("distinct", false) else total

func harvested_available(item: String) -> int:
	return maxi(0, count("harvest", "", item) - count("sell", item, "harvested") - count("discard", item, "harvested") - count("deliver", item) - count("cook", item, "harvested") - count("stored_harvest", item))

# 호미 의뢰에 쓸 수 있는 수확물은 누적 수확 기록과 달리 가방·상자 사이를 이동한다.
func rooted(item: String, storage_key := "") -> int:
	return records.get("rooted/%s/%s" % [item, storage_key], 0)

func take_rooted(item: String, amount: int, storage_key := "") -> int:
	var available := rooted(item, storage_key)
	var moved := mini(available, amount)
	if moved > 0:
		var key := "rooted/%s/%s" % [item, storage_key]
		if moved == available:
			records.erase(key)
		else:
			records[key] = available - moved
	return moved

# 상자 안에 있는 동안에는 이 수량을 가방의 판매·폐기·의뢰 판정에서 제외한다.
func move_stored_harvest(item: String, storage_key: String, quantity: int, deposit: bool) -> void:
	var key := "/".join(["stored_harvest", item, storage_key])
	var stored: int = records.get(key, 0)
	var moved := mini(quantity, harvested_available(item) if deposit else stored)
	if moved == 0:
		return
	var roots := take_rooted(item, moved, "" if deposit else storage_key)
	if roots > 0:
		record("rooted", item, storage_key if deposit else "", roots)
	var balance := stored + moved if deposit else stored - moved
	if balance > 0:
		records[key] = balance
	else:
		records.erase(key)

func record_removal(action: String, item: String, amount: int) -> void:
	var grown := mini(amount, harvested_available(item))
	if grown > 0:
		take_rooted(item, grown)
		record(action, item, "harvested", grown)
	var gathered := mini(amount - grown, gathered_available(item))
	if gathered > 0:
		record(action, item, "gathered", gathered)
	if grown + gathered < amount:
		record(action, item, "", amount - grown - gathered)

func gathered_available(item: String) -> int:
	return maxi(0, count("gather", item) - count("material", item) - count("sell", item, "gathered") - count("discard", item, "gathered") - count("deliver", item))

func record_craft(item: String, amount: int, materials: Dictionary, batches: int) -> void:
	var from_field := false
	for material: String in materials:
		var used := mini(gathered_available(material), materials[material] * batches)
		if used > 0:
			from_field = true
			record("material", material, "", used)
	record("craft", item, "gathered" if from_field else "", amount)
