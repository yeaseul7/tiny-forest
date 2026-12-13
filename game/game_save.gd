extends RefCounted

const VERSION := 4
const MAX_BYTES := 4 * 1024 * 1024
const INTERVAL := 5.0
const OLD_TWIG_BUNDLE := "twig_bundle_5"
const MAX_SAVED_COUNT := 0x7fff_ffff_ffff_ffff

# 먼저 임시 파일을 완성하고, 마지막으로 읽은 정상본을 백업에 남긴다.
var path := ""
var rotate_primary := false

# 삭제된 5개 묶음은 원래 보관함에서 먼저 푼다. 상자에 넘친 가지는 가방으로 보낸다.
static func migrate_items(bag: Dictionary, farm: Dictionary, quick_slots: int, limit: int) -> bool:
	if not bag.get("slots") is Array or not bag.get("waiting_rewards") is Dictionary or not farm.get("chests", []) is Array:
		return false
	var waiting: Dictionary = bag.waiting_rewards
	if waiting.has("clearing_mattock"):
		if not _queue_mattocks(waiting, waiting.clearing_mattock):
			return false
		waiting.erase("clearing_mattock")
	var extra := 0
	for chest in farm.get("chests", []):
		if not chest is Dictionary or not chest.get("slots") is Array:
			return false
		if not _rename_mattocks(chest.slots, 0, -1, waiting):
			return false
		var overflow := _unpack_saved_slots(chest.slots, 0, limit, 0)
		if overflow < 0:
			return false
		extra += overflow
	if not _rename_mattocks(bag.slots, quick_slots, bag.get("selected_slot", -1), waiting):
		return false
	extra = _unpack_saved_slots(bag.slots, quick_slots, limit, extra)
	if extra < 0:
		return false
	if waiting.has(OLD_TWIG_BUNDLE):
		var count: Variant = waiting[OLD_TWIG_BUNDLE]
		if typeof(count) != TYPE_INT or count <= 0 or count > (MAX_SAVED_COUNT - extra) / 5:
			return false
		extra += count * 5
		waiting.erase(OLD_TWIG_BUNDLE)
	if extra > 0:
		var pending: Variant = waiting.get("twig", 0)
		if typeof(pending) != TYPE_INT or pending < 0 or pending > MAX_SAVED_COUNT - extra:
			return false
		waiting["twig"] = pending + extra
	return true

# 두 도구가 모두 퀵슬롯에 있으면 선택 중인 등록을 남기고 다른 실물은 가방에 돌려놓는다.
static func _rename_mattocks(slots: Array, quick_count: int, selected: Variant, waiting: Dictionary) -> bool:
	var previous := -1
	var legacy := -1
	for i in slots.size():
		var entry: Variant = slots[i]
		if not entry is Dictionary:
			return false
		match entry.get("id", ""):
			"clearing_mattock":
				if entry.get("count") != 1:
					return false
				entry.id = "mattock"
				if i < quick_count:
					legacy = i
			"mattock":
				if i < quick_count:
					previous = i
	if legacy >= 0 and previous >= 0:
		var index := previous if selected == legacy else legacy
		var free := slots.find({}, quick_count)
		if free >= 0:
			slots[free] = slots[index]
		elif not _queue_mattocks(waiting, slots[index].get("count", 0)):
			return false
		slots[index] = {}
	return true

static func _queue_mattocks(waiting: Dictionary, count: Variant) -> bool:
	var current: Variant = waiting.get("mattock", 0)
	if typeof(count) != TYPE_INT or count <= 0 or typeof(current) != TYPE_INT or current < 0 or count > MAX_SAVED_COUNT - current:
		return false
	waiting["mattock"] = current + count
	return true

static func _unpack_saved_slots(slots: Array, reserved: int, limit: int, extra: int) -> int:
	var registered := false
	for entry in slots.slice(0, reserved):
		if entry is Dictionary and entry.get("id") == "twig":
			registered = true
	for i in slots.size():
		var entry: Variant = slots[i]
		if not entry is Dictionary:
			return -1
		if entry.get("id") != OLD_TWIG_BUNDLE:
			continue
		var count: Variant = entry.get("count")
		if typeof(count) != TYPE_INT or count <= 0 or count > limit:
			return -1
		var branches: int = count * 5
		var keep := mini(branches, limit)
		if i < reserved:
			if registered:
				keep = 0
			registered = true
		slots[i] = {"id": "twig", "count": keep} if keep else {}
		extra += branches - keep
	if extra == 0:
		return 0
	var store := preload("res://features/inventory/stack_store.gd").new(0, limit, reserved)
	for entry: Dictionary in slots:
		if not entry.get("id", "") is String or typeof(entry.get("count", 0)) != TYPE_INT:
			return -1
		if entry.get("id") == "twig" and (entry.get("count", 0) <= 0 or entry.get("count", 0) > limit):
			return -1
	store.slots.assign(slots)
	var accepted := mini(extra, store.room("twig"))
	if accepted > 0:
		store.put("twig", accepted)
		slots.assign(store.slots)
	return extra - accepted

# 구버전의 검증된 월드 기록만 사용한다. 소지품은 구매·이동 경로를 구분할 수 없다.
static func restore_action_evidence(progress: RefCounted, grid: RefCounted, farm: Dictionary, forage: Dictionary) -> void:
	var data: Dictionary = progress.snapshot()
	var history := preload("res://features/progression/action_history.gd").new()
	for entry: Dictionary in forage.pending:
		history.record("gather", entry.id)
	var cut: int = grid.felled_cells.size() + grid.regrown_trees.size()
	if cut > 0:
		history.record("chop", "", "", cut)
	for entry: Dictionary in farm.crops:
		var cell := Vector2i(entry.cell[0], entry.cell[1])
		var crop: Resource = grid.planted_crop(cell)
		if grid.is_fertilized(cell):
			history.record("fertilize", crop.id, "planted")
		var picked: int = grid.harvest_count(cell)
		if picked > 0:
			history.record("harvest", crop.id, "", picked)
	data.history = history.records
	progress.restore(data)

func read(candidate: String) -> Dictionary:
	var file := FileAccess.open(candidate, FileAccess.READ)
	if file == null or file.get_length() < 12 or file.get_length() > MAX_BYTES:
		return {}
	var magic := file.get_buffer(4).get_string_from_ascii()
	if magic != "TFRM":
		file.close()
		return {}
	var version := file.get_32()
	if version < 1 or version > VERSION:
		file.close()
		return {"unsupported_version": version}
	var checksum := file.get_32()
	var bytes := file.get_buffer(file.get_length() - file.get_position())
	file.close()
	if bytes.is_empty() or hash(bytes) != checksum:
		return {}
	var data = bytes_to_var(bytes)
	if not data is Dictionary:
		return {}
	if version < 4:
		migrate_quest_layers(data)
	return data

# 옛 의뢰와 관련된 증거만 옮긴다. 지급 영수증, 지갑, 숙련도 레벨은 그대로 둔다.
static func migrate_quest_layers(data: Dictionary) -> void:
	var bag: Variant = data.get("inventory")
	if not bag is Dictionary or not bag.get("progression") is Dictionary:
		return
	var progress: Dictionary = bag.progression
	var completed: Variant = progress.get("completed", [])
	var records: Variant = progress.get("history", {})
	var receipts: Variant = bag.get("paid_request_rewards", {})
	if not completed is Array or not records is Dictionary or not receipts is Dictionary:
		return
	var feast_done: bool = data.get("feast_request") == 2 or "farming_deliver_lettuce" in completed
	if feast_done:
		data["feast_request"] = 2
		# 전달 직후에는 수업 값이 없거나 NONE인 구버전도 있다.
		if data.get("fertilizer_lesson", 0) == 0:
			data["fertilizer_lesson"] = 5
		if "farming_deliver_lettuce" not in completed:
			completed.append("farming_deliver_lettuce")
		var recipes: Variant = progress.get("recipes", [])
		if recipes is Array and "recipe_fertilizer" not in recipes:
			recipes.append("recipe_fertilizer")
			progress["recipes"] = recipes
	var hoe_harvests: Variant = data.get("shop_hoe_harvests", -1)
	if hoe_harvests is int and hoe_harvests > 0 and not records.keys().any(func(key): return key is String and key.begins_with("harvest_tool/") and key.ends_with("/hoe")):
		records["harvest_tool//hoe"] = hoe_harvests
	if data.get("shop_hoe_followup_seen", false) and "shop_hoe_lesson" not in completed:
		completed.append("shop_hoe_lesson")
	if receipts.get("shop_wood_order", 0) is int and receipts.get("shop_wood_order", 0) > 0 and "shop_wood_order" not in completed:
		completed.append("shop_wood_order")
	if data.get("kimjang_request") == 2 and "farming_deliver_scallion" not in completed:
		completed.append("farming_deliver_scallion")
	if data.get("fertilizer_lesson") == 6 and "farming_make_fertilizer" not in completed:
		completed.append("farming_make_fertilizer")
	if (data.get("feast_request") in [1, 2] or "headman_workbench" in receipts) and "farming_place_workbench" not in completed:
		completed.append("farming_place_workbench")
	progress["completed"] = completed
	progress["history"] = records
	# 선물을 받았다면 카운터에서 바로 납품할 수 있다. 수령 전에는 카운터에서 이어 받는다.
	if data.get("shop_intro") in [5, 6]:
		data["shop_intro"] = 7
	# 망가진 작업대 납품을 이미 기다리던 농장은 기존 카운터 납품을 유지한다.
	if data.get("shop_wood_request") == 1:
		data["shop_wood_request"] = 2

func write(data: Dictionary) -> bool:
	var bytes := var_to_bytes(data)
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer("TFRM".to_ascii_buffer())
	file.store_32(VERSION)
	file.store_32(hash(bytes))
	file.store_buffer(bytes)
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	if not ok:
		DirAccess.remove_absolute(temporary)
		return false
	if read(temporary) != data:
		DirAccess.remove_absolute(temporary)
		return false
	if rotate_primary and FileAccess.file_exists(path):
		if DirAccess.rename_absolute(path, path + ".bak") != OK:
			DirAccess.remove_absolute(temporary)
			return false
		rotate_primary = false
	if DirAccess.rename_absolute(temporary, path) != OK:
		DirAccess.remove_absolute(temporary)
		return false
	rotate_primary = true
	return true
