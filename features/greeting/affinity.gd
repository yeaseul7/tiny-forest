extends RefCounted

# 대사 번역이나 버튼 순서가 바뀌어도 이벤트와 답변 ID는 유지한다.
const CHOICES := {
	"poppy": {"kind": {"sundeok": 2}, "worried": {"sundeok": 1}, "scold": {"sundeok": -1}},
	"new_regular": {"regular": {"shopkeeper": 2}, "goods": {}, "craft": {"shopkeeper": -1}},
	"small_home": {"kind": {"woody": 2}, "sleep": {}, "small": {"woody": -1}},
	"arrival_reason": {
		"city_life": {}, "own_farm": {"headman": 2}, "easy_life": {"headman": -1},
	},
	"farm_impression": {
		"eager": {"headman": 2}, "unsure": {}, "untidy": {"headman": -1},
	},
	"couple_dinner": {
		"accept": {"eunju": 2, "seongho": 2},
		"hesitant": {},
		"decline": {"eunju": -1, "seongho": -1},
	},
	"couple_gift": {
		"rare_crop": {"eunju": 3, "seongho": 3},
		"crop": {"eunju": 2, "seongho": 2},
		"installation": {"eunju": 2, "seongho": 2},
		"none": {},
	},
	"kimjang": {"accept": {"headman": 1}, "hesitant": {}, "decline": {}},
	"first_order": {"accept": {"shopkeeper": 1}, "hesitant": {}, "decline": {}},
	"house_offer": {"kind": {"woody": 2}, "wait": {}, "rude": {"woody": -1}},
	"house_done": {"thanks": {"woody": 3}, "home": {}, "rude": {"woody": -2}},
	"block_reply": {"praise": {"woody": 2}, "thanks": {"woody": 1}, "simple": {}},
	"fire_reply": {"together": {"woody": 2}, "curious": {"woody": 1}, "alone": {"woody": -1}},
}

const BARGAIN_REPLIES := {
	"thanks": {"shopkeeper": 1},
	"neutral": {},
	"complaint": {"shopkeeper": -1},
}

const DELIVERY_REWARDS := {
	"field_first": {"field_plaid": 1, "field_hat": 1},
	"field_last": {"field_plaid": 1, "field_hat": 1},
	"poppy": {"sundeok": 1},
	"first_order": {"shopkeeper": 2},
	"kimjang": {"headman": 2},
}

const RESIDENTS := ["headman", "woody", "shopkeeper", "sundeok", "eunju", "seongho"]
var _daily := {}
var _scores := {}
var _answers := {}
var _deliveries := {}
var _bargain_reply_count := 0

func score(resident: String) -> int:
	return _scores.get(resident, 0)

func level(resident: String) -> int:
	var points := score(resident)
	if points < 0:
		return 1
	if points < 5:
		return 2
	if points < 15:
		return 3
	return 4 if points < 30 else 5

func last_day(resident: String, kind: String) -> int:
	return _daily.get(resident, {}).get(kind, -1)

func days(resident: String, kind: String) -> int:
	return _daily.get(resident, {}).get(kind + "_days", 0)

# 평소 인사와 게시판 납품은 각각 하루 한 번. 자동 말풍선은 포함하지 않는다.
func daily(resident: String, kind: String, today: int) -> Dictionary:
	if resident not in RESIDENTS or kind not in ["talk", "board"] or today <= last_day(resident, kind):
		return {}
	var row: Dictionary = _daily.get_or_add(resident, {})
	row[kind] = today
	row[kind + "_days"] = days(resident, kind) + 1
	return _apply({resident: 1})

func answer_for(event: String) -> String:
	return _answers.get(event, "")

func answered(event: String) -> bool:
	return _answers.has(event)

func choose(event: String, answer: String) -> Dictionary:
	if answered(event) or not CHOICES.get(event, {}).has(answer):
		return {}
	_answers[event] = answer
	return _apply(CHOICES[event][answer])

func rewarded(event: String) -> bool:
	return _deliveries.has(event)

# 첫 답변이 거절이었어도 실제 전달은 별도로 한 번 기록한다.
func complete_delivery(event: String) -> Dictionary:
	if rewarded(event) or not DELIVERY_REWARDS.has(event):
		return {}
	_deliveries[event] = true
	return _apply(DELIVERY_REWARDS[event])

# 답변 횟수는 모두 기록한다. 첫 납품은 일반 판매의 하루 한 번 감사 보상과 별개다.
func reply_to_bargain(answer: String, today: int, first_delivery := false) -> Dictionary:
	if not BARGAIN_REPLIES.has(answer):
		return {}
	_bargain_reply_count += 1
	if answer == "thanks" and not first_delivery:
		if today <= last_day("shopkeeper", "thanks"):
			return {}
		var row: Dictionary = _daily.get_or_add("shopkeeper", {})
		row["thanks"] = today
	return _apply(BARGAIN_REPLIES[answer])

func _apply(changes: Dictionary) -> Dictionary:
	for resident in changes:
		_scores[resident] = score(resident) + changes[resident]
	return changes

func snapshot() -> Dictionary:
	var data := {"scores": _scores.duplicate(), "answers": _answers.duplicate()}
	if not _daily.is_empty():
		data.daily = _daily.duplicate(true)
	if _bargain_reply_count:
		data["bargain_reply_count"] = _bargain_reply_count
	if not _deliveries.is_empty():
		data["deliveries"] = _deliveries.duplicate()
	return data

# 수치 조정 후에도 이미 저장한 주민 관계는 그대로 유지한다.
func restore(data: Variant, today := 2147483647) -> bool:
	if not data is Dictionary or not data.get("scores", {}) is Dictionary or not data.get("answers", {}) is Dictionary:
		return false
	var scores: Dictionary = data.get("scores", {})
	var answers: Dictionary = data.get("answers", {})
	var deliveries: Variant = data.get("deliveries", {})
	var replies: Variant = data.get("bargain_reply_count", 0)
	if not replies is int or replies < 0 or not deliveries is Dictionary:
		return false
	for event in deliveries:
		if not DELIVERY_REWARDS.has(event) or not deliveries[event] is bool or not deliveries[event]:
			return false
	var daily_data: Variant = data.get("daily", {})
	if not daily_data is Dictionary:
		return false
	for id in daily_data:
		var row: Variant = daily_data[id]
		if id not in RESIDENTS or not row is Dictionary or not scores.has(id):
			return false
		if row.has("thanks") and (id != "shopkeeper" or replies == 0 or not row.thanks is int or row.thanks < 0 or row.thanks > today):
			return false
		for kind in ["talk", "board"]:
			var last: Variant = row.get(kind, -1)
			var count: Variant = row.get(kind + "_days", 0)
			if not last is int or not count is int or last < -1 or last > today or count < 0 or count > last + 1 or (last == -1) != (count == 0):
				return false
	for id in scores:
		var row: Dictionary = daily_data.get(id, {})
		var earned: int = row.get("talk_days", 0) + row.get("board_days", 0)
		var limit := answers.size()
		for event in deliveries:
			limit += DELIVERY_REWARDS[event].get(id, 0)
		if id == "shopkeeper":
			limit += replies + int(answers.has("new_regular"))
		if id == "sundeok":
			limit += int(answers.has("poppy"))
		if id == "woody":
			limit += int(answers.has("house_offer")) + 2 * int(answers.has("house_done"))
			limit += int(answers.has("block_reply")) + int(answers.has("fire_reply"))
			# 종료된 장작·모닥불 이벤트의 점수는 이전 저장을 읽을 때만 인정한다.
			limit += int(answers.has("small_home")) + int(answers.has("firewood_story"))
			limit += int(answers.has("campfire_story")) + int(answers.has("warm_night"))
		if id in ["eunju", "seongho"] and answers.has("couple_dinner"):
			limit += 1
		if id in ["eunju", "seongho"] and answers.has("couple_gift"):
			limit += 2
		if id == "headman":
			limit += int(answers.has("arrival_reason")) + int(answers.has("farm_impression"))
		if not id is String or not scores[id] is int or absi(scores[id] - earned) > limit:
			return false
	for event in answers:
		if event == "poppy" and not CHOICES.poppy.has(answers[event]):
			return false
		# 과거 선물은 이미 소비한 수량과 점수를 보존하고 식사만 이어 간다.
		if event == "couple_gift" and not CHOICES.couple_gift.has(answers[event]) \
				and answers[event] not in ["spinach", "wildflower", "snack", "twig"]:
			return false
		if not event is String or not answers[event] is String:
			return false
	_daily = daily_data.duplicate(true)
	_bargain_reply_count = replies
	_scores = scores.duplicate()
	_answers = answers.duplicate()
	_deliveries = deliveries.duplicate()
	return true
