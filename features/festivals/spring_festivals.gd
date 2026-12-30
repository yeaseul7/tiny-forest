extends RefCounted

const Calendar := preload("res://game/game_calendar.gd")
const Inventory := preload("res://features/inventory/inventory.gd")
enum Event { PICNIC, FLOWERS, SEEDS }
const START := [16, 21, 26]
const TITLES := ["벚꽃 소풍", "마을 꽃단장", "새싹 교환회"]
const PLACES := ["회관 서쪽 담장", "상점 창가", "목공소 마당"]
const SEEDS := ["spinach_seed", "lettuce_seed", "young_radish_seed"]
const DAYS := Calendar.DAYS_PER_SEASON * 4
const STEPS := [["seat","greens","corners","assign","petal","done"], ["place","rows","done"], ["seed","sign","done"]]

var clock: Calendar
var bag: Inventory
var _years := {}
var _announced := -1
var _greeted := {}
var _paying := false

func setup(calendar: Calendar, inventory: Inventory) -> void:
	clock = calendar
	bag = inventory

static func event_at(calendar: Calendar) -> int:
	if calendar.season_id == "spring":
		for i in START.size():
			if calendar.day >= START[i] and calendar.day < START[i] + Calendar.FESTIVAL_DAYS:
				return i
	return -1

static func tomorrow(calendar: Calendar) -> int:
	return START.find(calendar.day + 1) if calendar.season_id == "spring" else -1

static func indoors(weather: Resource) -> bool:
	return weather != null and (weather.shelters_residents or weather.id in [&"rain", &"thunderstorm", &"typhoon"])

static func board_text(calendar: Calendar) -> String:
	var i := event_at(calendar)
	if i < 0:
		i = tomorrow(calendar)
	if i < 0:
		return ""
	return TranslationServer.translate("%s · 봄 %d~%d일") % [TranslationServer.translate(TITLES[i]), START[i], START[i] + 2]

func record(id: int, year := 0) -> Dictionary:
	return _years.get(clock.year if year == 0 else year, {}).get(id, {})

func latest(id: int, before := 0) -> int:
	var found := 0
	for year: int in _years:
		if (before == 0 or year < before) and year > found and record(id, year).has("done"):
			found = year
	return found

func can_begin(id: int) -> bool:
	if id < 0 or event_at(clock) != id or record(id).has("done"):
		return false
	var close := 20 if clock.day == START[id] + 2 else 18
	return clock.hour >= 10 and clock.hour < close

# 참여 이후에는 선택 화면에서 시간이 멈춘다. 나갔다가 재입장할 때만 기간을 다시 검사한다.
func begin(id: int) -> bool:
	if not can_begin(id):
		return false
	if not _years.has(clock.year):
		_years[clock.year] = {}
	if not _years[clock.year].has(id):
		_years[clock.year][id] = {"step": STEPS[id][0]}
	return true

func _hosts(r: Dictionary) -> Array:
	return ["headman","sundeok"] if r.seat == "left" or r.get("substitute",false) else ["eunju","seongho"]

func choose(id: int, action: String, name := "", dinner := false, indoor := false) -> bool:
	var r := record(id)
	if r.is_empty() or r.has("done") or not can_begin(id):
		return false
	match r.step:
		"seat":
			if action not in ["left","right"]: return false
			r.seat = action
			if action == "right" and dinner: r.substitute = true
			r.step = "greens" if action == "left" else "corners"
		"greens":
			if action not in ["leaf","root","purse"]: return false
			if action != "purse":
				r[action] = true
			else:
				r.step = "petal"
		"corners":
			if action not in ["left","right"] or r.has(action): return false
			r[action] = true
			if r.has("left") and r.has("right"):
				r.step = "assign"
		"assign":
			if action not in _hosts(r): return false
			r.left_host = action
			r.step = "petal"
		"petal":
			if action not in ["float","bookmark"]: return false
			r.petal = action
			_finish(r)
		"place","rows":
			if action == "place_again" and r.step == "rows":
				r.step = "place"
			elif action in ["hall","shop","wood"]:
				r.place = ["hall","shop","wood"].find(action)
				r.step = "rows"
			elif r.step == "rows" and action == "swap":
				r.tall = not r.get("tall", false)
			elif r.step == "rows" and action == "confirm":
				if indoor:
					r.pending_display = true
				_finish(r)
			else:
				return false
		"seed","sign":
			if action == "seed_again" and r.step == "sign":
				r.step = "seed"
			elif action in SEEDS:
				r.seed = action
				r.step = "sign"
			elif r.step == "sign" and action in ["named","anonymous"]:
				r.author = name if action == "named" else ""
				_finish(r)
			else:
				return false
		_:
			return false
	return true

func _finish(r: Dictionary) -> void:
	r.step = "done"
	r.done = clock.elapsed_days

# 비 오는 날 확정한 꽃만 보류한다. 이미 내놓은 장식은 다음 비에도 남는다.
func flower_display(inside: bool) -> Dictionary:
	var year := latest(Event.FLOWERS)
	if year == 0:
		return {}
	var current := record(Event.FLOWERS,year)
	if current.has("pending_display"):
		if inside:
			return {}
		current.erase("pending_display")
	return current

func waiting() -> int:
	var first := 0
	for year: int in _years:
		var r := record(Event.SEEDS, year)
		if r.has("done") and clock.elapsed_days > r.done and not r.has("paid") and (first == 0 or year < first):
			first = year
	return first

func needs_swap(seed: String) -> bool:
	var crop = bag.catalog[seed].crop
	return clock.season_id not in crop.seasons or bag.progression.level("farming") < crop.planting_level

func claim(year: int, swap: bool) -> bool:
	if _paying or year <= 0 or year != waiting():
		return false
	var r := record(Event.SEEDS, year)
	# 가방이 가득 차도 선택한 봉투는 다음 방문까지 보관한다.
	if not r.has("reward"):
		if swap and not needs_swap(r.seed):
			return false
		r.reward = SEEDS[0] if swap else r.seed
	_paying = true
	if bag.add_item(r.reward, 1):
		r.paid = true
	_paying = false
	return r.has("paid")

func announcement(id: String, rain: bool) -> String:
	var i := event_at(clock)
	if i >= 0 and clock.day == START[i] and clock.period == Calendar.Period.MORNING and _announced != clock.elapsed_days:
		_announced = clock.elapsed_days
		var spot := tr("상점 안") if rain else tr("회관 앞")
		var phrase := "오늘은 %s 날이라네. %s에서 만나세." if id == "headman" else "오늘은 %s 날이에요! %s에서 만나요."
		return tr(phrase) % [tr(TITLES[i]), spot]
	var picnic := record(Event.PICNIC)
	if clock.season_id == "spring" and picnic.has("done") and _greeted.get(id) != clock.year:
		if id in _hosts(picnic):
			_greeted[id] = clock.year
			return "자네 자리, 또 비워 뒀다네." if id == "headman" else "소풍 때 그 자리, 또 비워 뒀어요."
	return ""

func snapshot() -> Dictionary:
	return {"years": _years.duplicate(true), "announced": _announced, "greeted": _greeted.duplicate()}

func restore(data: Variant, day: int) -> bool:
	if not data is Dictionary: return false
	var years = data.get("years", {})
	var announced = data.get("announced", -1)
	var greeted = data.get("greeted", {})
	if not years is Dictionary or not greeted is Dictionary or not announced is int or announced < -1 or announced > day:
		return false
	for speaker in greeted:
		if speaker not in ["headman","sundeok","eunju","seongho"] or not greeted[speaker] is int or greeted[speaker] < 1 or greeted[speaker] > day / DAYS + 1:
			return false
	for year in years:
		if not year is int or year < 1 or year > day / DAYS + 1 or not years[year] is Dictionary:
			return false
		for id in years[year]:
			if not id is int or id < 0 or id >= START.size(): return false
			var r = years[year][id]
			var start: int = (year - 1) * DAYS + START[id] - 1
			if start > day or not r is Dictionary or r.get("step") not in STEPS[id]: return false
			if (r.step == "done") != r.has("done"): return false
			if r.has("done") and (not r.done is int or r.done < start or r.done > mini(day, start + 2)): return false
			if id == Event.PICNIC:
				if r.step != "seat" and r.get("seat") not in ["left","right"]: return false
				if r.step == "corners" and r.has("left") and r.has("right"): return false
				if r.step == "assign" and not r.has_all(["left","right"]): return false
				if r.step in ["corners","assign"] and r.seat != "right": return false
				if r.step == "greens" and r.seat != "left": return false
				if not r.get("substitute",false) is bool: return false
				if r.step in ["petal","done"] and r.seat == "right" and r.get("left_host") not in _hosts(r): return false
				if r.has("done") and r.get("petal") not in ["float","bookmark"]: return false
			elif id == Event.FLOWERS:
				if r.step != "place" and (not r.get("place") is int or r.place < 0 or r.place >= PLACES.size()): return false
				if not r.get("tall",false) is bool or not r.get("pending_display",false) is bool: return false
			else:
				if r.step != "seed" and r.get("seed") not in SEEDS: return false
				if r.has("done") and not r.get("author") is String: return false
				if r.has("reward") and (not r.has("done") or r.reward not in [SEEDS[0], r.seed] or day <= r.done): return false
				if r.has("paid") and (not r.has("reward") or r.paid != true): return false
	_years = years.duplicate(true)
	_announced = announced
	_greeted = greeted.duplicate()
	return true
