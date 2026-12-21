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
	"block_reply": {"praise": {"woody": 2}, "thanks": {"woody": 1}, "simple": {}},
	"fire_reply": {"together": {"woody": 2}, "curious": {"woody": 1}, "alone": {"woody": -1}},
}

const BARGAIN_REPLIES := {
	"thanks": {"shopkeeper": 1},
	"neutral": {},
	"complaint": {"shopkeeper": -1},
}

const DELIVERY_REWARDS := {
	"poppy": {"sundeok": 1},
	"first_order": {"shopkeeper": 2},
	"kimjang": {"headman": 2},
}

var _scores := {}
var _answers := {}
var _deliveries := {}
var _bargain_reply_count := 0

func score(resident: String) -> int:
	return _scores.get(resident, 0)

func answer_for(event: String) -> String:
	return _answers.get(event, "")

func answered(event: String) -> bool:
	return _answers.has(event)

func choose(event: String, answer: String) -> Dictionary:
	if answered(event) or not CHOICES.get(event, {}).has(answer):
		return {}
	_answers[event] = answer
	return _apply(CHOICES[event][answer])

# 첫 답변이 거절이었어도 실제 전달은 별도로 한 번 기록한다.
func complete_delivery(event: String) -> Dictionary:
	if _deliveries.has(event) or not DELIVERY_REWARDS.has(event):
		return {}
	_deliveries[event] = true
	return _apply(DELIVERY_REWARDS[event])

# 일회성 이벤트와 달리 거래마다 답변을 받는다. 저장에는 횟수와 누적 점수만 남긴다.
func reply_to_bargain(answer: String) -> Dictionary:
	if not BARGAIN_REPLIES.has(answer):
		return {}
	_bargain_reply_count += 1
	return _apply(BARGAIN_REPLIES[answer])

func _apply(changes: Dictionary) -> Dictionary:
	for resident in changes:
		_scores[resident] = score(resident) + changes[resident]
	return changes

func snapshot() -> Dictionary:
	var data := {"scores": _scores.duplicate(), "answers": _answers.duplicate()}
	if _bargain_reply_count:
		data["bargain_reply_count"] = _bargain_reply_count
	if not _deliveries.is_empty():
		data["deliveries"] = _deliveries.duplicate()
	return data

# 수치 조정 후에도 이미 저장한 주민 관계는 그대로 유지한다.
func restore(data: Variant) -> bool:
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
	for id in scores:
		var limit := answers.size()
		for event in deliveries:
			limit += DELIVERY_REWARDS[event].get(id, 0)
		if id == "shopkeeper":
			limit += replies + int(answers.has("new_regular"))
		if id == "sundeok":
			limit += int(answers.has("poppy"))
		if id == "woody":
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
		if not id is String or not scores[id] is int or absi(scores[id]) > limit:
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
	_bargain_reply_count = replies
	_scores = scores.duplicate()
	_answers = answers.duplicate()
	_deliveries = deliveries.duplicate()
	return true
