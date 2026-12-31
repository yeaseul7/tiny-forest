extends RefCounted

signal affection(changes: Dictionary)

const ForageItem := preload("res://config/forage_item.gd")
const Dialogue := preload("res://features/greeting/resident_lines.gd")
const Lines := Dialogue.TEXT
const Affinity := preload("res://features/greeting/affinity.gd")
const Couple := preload("res://features/greeting/couple_dialogue.gd")
const Memories := {
	"headman": {"arrival_reason": {"city_life":"city", "own_farm":"farm"}, "farm_impression":{"untidy":"untidy"}},
	"woody": {"small_home":{"small":"tent"}, "block_reply":{"praise":"praise"}, "fire_reply":{"together":"together"}},
	"sundeok": {"poppy":{"kind":"kind","scold":"scold"}},
	"shopkeeper": {"new_regular":{"regular":"regular"}},
	"eunju": {"couple_gift":{"rare_crop":"rare_crop","crop":"crop","installation":"installation"}, "couple_dinner":{"decline":"decline"}},
	"seongho": {"couple_gift":{"installation":"installation"}},
}

var affinity: Affinity
var calendar: RefCounted
var bag: RefCounted
var _dates := {}
var _counts := {}
var _last := {}
var today: int:
	get: return calendar.elapsed_days

func setup(model: Affinity, clock: RefCounted, inventory: RefCounted, saved: Dictionary) -> void:
	affinity = model
	calendar = clock
	bag = inventory
	_dates = saved.get("dates", {}).duplicate()
	_counts = saved.get("counts", {}).duplicate()
	bag.progression.history.recorded.connect(_action)
	bag.progression.level_up.connect(_level_up)

func snapshot() -> Dictionary:
	return {"dates": _dates.duplicate(), "counts": _counts.duplicate()}

static func valid(data: Variant, day: int) -> bool:
	if not data is Dictionary or (not data.is_empty() and not data.has_all(["dates", "counts"])):
		return false
	for field in ["dates", "counts"]:
		var values: Variant = data.get(field, {})
		if not values is Dictionary:
			return false
		for key in values:
			if not key is String or key.is_empty() or not values[key] is int or values[key] < 0:
				return false
			if field == "dates" and values[key] > day:
				return false
	return true

func _add(key: String, amount := 1) -> int:
	_counts[key] = _counts.get(key, 0) + amount
	return _counts[key]

# 같은 사건도 주민마다 다른 날에 언급한다. 지난 소식은 세 날짜까지만 유효하다.
func news(key: String) -> void:
	_dates["news/" + key] = today

func _first(key: String) -> void:
	if not _dates.has("news/" + key):
		news(key)

func _recent(prefix: String) -> String:
	var chosen := ""
	var latest := today - 3
	for key: String in _dates:
		if not key.begins_with("news/" + prefix + ".") or _dates[key] <= latest:
			continue
		if _dates.get("heard/" + key, -1) >= _dates[key]:
			continue
		var line := key.trim_prefix("news/").get_slice("/", 0)
		if Lines.has(line) and (prefix != "pair" or Lines.has(line + "b")) and _ready(line, 7):
			chosen = key
			latest = _dates[key]
	if chosen.is_empty():
		return ""
	_dates["heard/" + chosen] = today
	var id := chosen.trim_prefix("news/").get_slice("/", 0)
	_dates[id] = today
	return id

func _ready(tag: String, days := 1) -> bool:
	return today - _dates.get(tag, -100) >= days

func _level_up(skill: String, level: int) -> void:
	if skill == "farming":
		news("pair.level")

func _action(action: String, item: String, detail: String, amount: int) -> void:
	var history = bag.progression.history
	match action:
		"harvest":
			if history.count(action) == amount:
				_first("seongho.harvest")
				_first("pair.harvest")
			if item == "spinach" and detail == "spinach" and history.count(action, item) == amount:
				_first("headman.spinach")
			if item == "lettuce" and history.count(action, item) == amount:
				_first("eunju.lettuce")
			var total: int = history.count(action, item)
			if total >= 30 and total - amount < 30:
				news("seongho.bulk")
			if bag.catalog.has(detail) and bag.catalog[detail].is_rare_produce:
				var rare := _add("rare", amount)
				if rare == amount:
					_first("seongho.rare")
					_first("pair.rare")
				if rare >= 10 and rare - amount < 10:
					news("headman.rare")
		"expand":
			var size: int = history.count(action)
			if size in [5, 15, 30]:
				news("headman.expand")
				news("seongho.expand")
			if size in [1, 5, 15, 30]:
				news("pair.expand")
		"expand_fence":
			var posts: int = history.count(action)
			if posts in [8, 20]:
				news("seongho.fence")
				news("pair.fence")
			if posts == 20:
				news("headman.fence")
			if posts in [20, 40]:
				news("woody.fence")
		"craft":
			match item:
				"axe": _first("woody.axe")
				"campfire": _first("woody.fire")
				"wooden_chest":
					_first("woody.chest")
					_first("seongho.chest")
		"chop":
			_first("woody.chop")
			if detail == "master_axe":
				_first("woody.logging")
		"split": _first("woody.split")
		"place":
			if item == "sprinkler":
				_first("seongho.water")
			if item == "campfire":
				_first("pair.fire")
		"gather":
			var plant: Resource = bag.catalog.get(item)
			if plant is ForageItem and not plant.season.is_empty():
				_first("sundeok.gather/" + str(today / calendar.DAYS_PER_SEASON % 4))
		"sell", "buy":
			if not bag.catalog.has(item):
				return
			var total: int = history.count(action, item)
			if action == "buy" and total >= 20 and total - amount < 20:
				news("shopkeeper.seed")
			elif action == "sell" and bag.catalog[item].is_rare_produce:
				var rare := _add("rare_sales", amount)
				if rare == amount or (rare >= 5 and rare - amount < 5):
					news("shopkeeper.rare")
			elif detail == "harvested" and total >= 10 and total - amount < 10:
				news("shopkeeper.sold")

func meal_ready(meal: RefCounted) -> void:
	if meal.stage == meal.Stage.READY:
		_first("eunju.cook")
		if _add("meal/" + meal.food.id) == 5:
			news("eunju.dish")

func bargains_today() -> int:
	return _counts.get("daily_bargains", 0) if _dates.get("daily_bargains", -1) == today else 0

func bargain_adjustment() -> int:
	# 서먹함부터 각별함까지 -5, 0, +5, +10, +15%p. 다섯 번째부터 감점은 고정한다.
	return 5 * (affinity.level("shopkeeper") - 2) - 5 * mini(bargains_today(), 4)

func bargain_opening() -> String:
	var previous := bargains_today()
	var level := affinity.level("shopkeeper")
	if previous == 0:
		return Lines["offer." + str(level)]
	if level == 5 and previous >= 2:
		return Lines["regular." + str((previous - 2) % 3)]
	# 다섯 번째부터 두 대사를 번갈아 써서 화면을 다시 그려도 같은 말을 유지한다.
	var attempt := previous + 1 if previous < 4 else 5 + previous % 2
	return Lines["repeat." + str(attempt)]

func bargain(rate: int, won: bool) -> String:
	_counts["daily_bargains"] = bargains_today() + 1
	_dates["daily_bargains"] = today
	var attempts := _add("attempts")
	if attempts in [5, 20]:
		news("shopkeeper.haggle")
		news("pair.haggle")
	_counts["streak"] = _counts.get("streak", 0) + 1 if won else 0
	if _counts.streak == 3:
		news("shopkeeper.streak")
	_counts["high"] = _counts.get("high", 0) + 1 if rate >= 15 else 0
	if _counts.high == 3:
		news("shopkeeper.high")
	return Lines.get(("win." if won else "lose.") + str(affinity.level("shopkeeper")), "")

func reply(answer: String) -> void:
	var count := _add("reply/" + answer)
	if answer == "thanks" and count == 5 or answer == "complaint" and count == 3:
		news("shopkeeper." + answer)

func deliver(host: String, item: String) -> String:
	var id := "shopkeeper" if host == "shop" else host
	var n := _add("orders/" + id)
	if n == 1:
		_dates["first/" + id] = today
		if _add("hosts") == 3:
			news("headman.help")
	if n in [3, 10]:
		news(id + ".orders")
	if _add("orders") == 10:
		news("pair.help")
	if id == "eunju" and bag.catalog.has(item) and bag.catalog[item].kind == bag.catalog[item].Kind.CROP:
		news("pair.food")
	if id == "seongho" and item in ["wood", "wooden_chest", "wooden_fence"]:
		news("pair.project")
	affection.emit(affinity.daily(id, "board", today))
	return Lines["paid." + id + "." + str(affinity.level(id))]

func greet(id: String) -> String:
	var key := "hi." + id
	if id not in Affinity.RESIDENTS or not _ready(key) or affinity.level(id) < 3:
		return ""
	_dates[key] = today
	return Lines[key + "." + str(affinity.level(id))]

# 평소 말풍선에만 사용한다. 이미 들은 이야기는 저장을 불러와도 반복하지 않는다.
func seasonal_remark(id: String) -> String:
	if id == "headman":
		var first_day: int = today - today % calendar.DAYS_PER_TERM
		if _dates.get("term/headman", -1) < first_day:
			_dates["term/headman"] = today
			return Dialogue.HEADMAN_TERMS[calendar.TERMS[calendar.term_index]]
	elif id == "shopkeeper" and _ready("festival/shopkeeper") and calendar.day % calendar.DAYS_PER_TERM == 0:
		var tomorrow: String = calendar.TERMS[(calendar.term_index + 1) % calendar.TERMS.size()]
		if tomorrow in calendar.FESTIVAL_TERMS:
			_dates["festival/shopkeeper"] = today
			return Dialogue.SHOP_PREPARATIONS[tomorrow]
	return ""

func _memory(id: String) -> String:
	if affinity.level(id) < 3 or not _ready("memory/" + id, 2):
		return ""
	var choices: Array[String] = []
	for event in Memories[id]:
		var answer := affinity.answer_for(event)
		if Memories[id][event].has(answer):
			choices.append(Memories[id][event][answer])
	if id in ["seongho", "eunju"] and affinity.answered("couple_gift"):
		choices.append("meal")
	for topic in choices:
		var key := id + "." + topic
		if _ready(key, 7):
			_dates[key] = today
			_dates["memory/" + id] = today
			return key
	return ""

func _situation(id: String, level: int, inside: bool, rain: bool, tired: bool) -> String:
	if id == "woody" and inside and rain:
		return "woody.rain" + str(level)
	if level == 1:
		return id + ".1"
	if id != "sundeok":
		return ""
	if tired and _ready("tired"):
		_dates["tired"] = today
		return "sundeok.often" if _add("tired") >= 3 else "sundeok.tired"
	if inside and not _dates.has("home"):
		_dates["home"] = today
		return "sundeok.home"
	if not inside and _ready("bench"):
		_dates["bench"] = today
		if _add("bench") in [5, 15]:
			return "sundeok.bench"
	if level >= 3:
		if inside and rain:
			return "sundeok.rain"
		if calendar.season_id == "winter":
			return "sundeok.winter"
		if calendar.evening_or_night:
			return "sundeok.evening"
		if calendar.period == calendar.Period.MORNING:
			return "sundeok.morning"
		if calendar.period == calendar.Period.DAY:
			return "sundeok.noon"
	return ""

# 실제 평소 대화 진입에서만 호출한다. 번역·배율 변경으로 다시 그릴 때는 점수를 주지 않는다.
func talk(id: String, inside := false, rain := false, tired := false, priority := "") -> String:
	var before := affinity.level(id)
	var last := affinity.last_day(id, "talk")
	var changes := affinity.daily(id, "talk", today)
	if not changes.is_empty():
		affection.emit(changes)
	var level := 1 if before == 1 else affinity.level(id)
	if id == "headman":
		if today >= calendar.DAYS_PER_SEASON and today < 2 * calendar.DAYS_PER_SEASON:
			_first("headman.season")
		if today >= 4 * calendar.DAYS_PER_SEASON and today < 5 * calendar.DAYS_PER_SEASON:
			_first("headman.year")
		var close := 0
		for other in Affinity.RESIDENTS:
			if other != id and affinity.level(other) >= 4:
				close += 1
		if close >= 3:
			_first("headman.friends")
	if priority != "":
		if level >= 3 and priority == "rare_harvest":
			return Lines["headman.rare" + str(level)]
		if level >= 3 and priority.begins_with("farming_level_"):
			return Lines.get("headman.lv" + str(bag.progression.level("farming")), "")
		return ""
	if affinity.answered("house_done") and not _dates.has("house/" + id):
		_dates["house/" + id] = today
		return {
			"headman": "새집에 들었다지? 창가에 화분 하나 놓아 보게나. 아침마다 볼 맛이 난다네.",
			"woody": "……첫날밤은 잘 잤어? 문이 뻑뻑하면 말해.",
			"sundeok": "이젠 비 오는 날에도 따뜻하게 자겠구나.",
			"shopkeeper": "입주 축하해요! 첫 끼는 뭘 해 드실 거예요?",
			"eunju": "지붕 색 참 잘 골랐어요. 멀리서도 한눈에 보이던데요!",
			"seongho": "새집에서 처음 맡는 나무 냄새, 참 좋죠.",
		}[id]
	var key := _situation(id, level, inside, rain, tired)
	if level != 1 and key != "" and not _ready(key):
		key = ""
	if key == "" and last >= 0 and today - last >= 5 and id in ["sundeok", "eunju"]:
		key = id + ".away"
	if key == "":
		key = _recent(id)
	if key == "":
		key = _memory(id)
	if key == "":
		key = id + "." + str(level)
	if _last.get(id) == key or not Lines.has(key):
		_last[id] = ""
		return ""
	_last[id] = key
	_dates[key] = today
	return Lines[key]

func couple_story() -> Array:
	if not _ready("pair"):
		return []
	var e := affinity.level("eunju")
	var s := affinity.level("seongho")
	var key := _recent("pair")
	if key == "":
		var last := maxi(affinity.last_day("eunju", "talk"), affinity.last_day("seongho", "talk"))
		if last >= 0 and today - last >= 5:
			key = "pair.away"
		elif e >= 4 and s <= 2:
			key = "pair.eunju"
		elif s >= 4 and e <= 2:
			key = "pair.seongho"
		else:
			key = "pair." + str((e + s) / 2)
		if not _ready(key, 7):
			return []
	_dates["pair"] = today
	_dates[key] = today
	return [Couple.EUNJU, [Lines[key], Lines[key + "b"]]]
