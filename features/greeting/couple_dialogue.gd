extends RefCounted

enum Topic { INTRO, TEA, GARDEN, SUMMER, RAIN, WINDOW, AFTER_RAIN, WAITING }
enum EunjuMood { WELCOME, HAPPY, SAD, WINK }
enum SeonghoMood { SMILE, HAPPY, SHEEPISH, JOKING }
const Portrait := preload("res://features/greeting/portrait_motion.gd")
const Daily := preload("res://features/greeting/resident_lines.gd").TEXT

const PORTRAIT := preload("res://assets/portraits/farm_couple.png")
const EUNJU_PORTRAIT := preload("res://assets/portraits/eunju.png")
const SEONGHO_PORTRAIT := preload("res://assets/portraits/seongho.png")
const PLAYFUL_PORTRAIT := preload("res://assets/portraits/farm_couple_playful.png")
const HAPPY_PORTRAIT := preload("res://assets/portraits/farm_couple_happy.png")
const DISAPPOINTED_PORTRAIT := preload("res://assets/portraits/farm_couple_disappointed.png")
const SEONGHO := "성호"
const EUNJU := "은주"
const TEASE_EUNJU := "마침은 무슨. 새 이웃 온다고 낮부터 장을 봐 왔잖아."
const EUNJU_LAUGHS := "아, 당신은 참!"
const TOO_MUCH_FOOD := "오셔야 저도 좋죠. 안 그러면 저 많은 걸 제가 다 먹어야 해요."
const STORIES := {
	Topic.INTRO: [EUNJU, [
		"안녕하세요! 오늘 이사 오신 분이죠? 저희는 바로 근처에 살아요.",
		"낮부터 손님이 끊이질 않던데, 이제 좀 한숨 돌리셨어요?",
		"마침 저녁을 넉넉히 준비하는데, 같이 드실래요?",
		TEASE_EUNJU,
		EUNJU_LAUGHS,
	]],
	Topic.TEA: [EUNJU, [
		"여보, 오늘은 내 찻잔까지 데워 놨네?",
		"여보가 첫 모금 마실 땐 따뜻해야지.",
	]],
	Topic.GARDEN: [SEONGHO, [
		"아침에 쪽파가 안 보여서 깜짝 놀랐어.",
		"여보가 어제 부침개에 넣었잖아.",
		"아, 그래서 맛있었구나.",
	]],
	Topic.SUMMER: [EUNJU, [
		"여보, 상추 한 접시만 따 오랬는데 소쿠리가 왜 꽉 찼어?",
		"따다 보니 옆집 생각도 나서. 두 접시에 나눠 담자.",
	]],
	Topic.RAIN: [EUNJU, [
		"여보, 처마 끝에서 빗방울 떨어지는 소리 들려?",
		"여보가 그 소리 듣는 동안, 난 차 한 잔 더 우리고 올게.",
	]],
	Topic.WINDOW: [SEONGHO, [
		"서울에선 창틀에 화분을 줄 세워 뒀잖아.",
		"지금은 여보가 심을 날짜 적은 쪽지를 줄 세워 두잖아.",
	]],
	Topic.AFTER_RAIN: [SEONGHO, [
		"여보, 이쪽에 앉아. 햇볕 드는 쪽부터 말랐어.",
		"그럼 조금만 옆으로 가 봐. 거기 둘 다 앉을 수 있어.",
	]],
	Topic.WAITING: [EUNJU, [
		"여보, 잠깐 여기서 기다릴까?",
		"그래. 천천히 가도 돼.",
	]],
}

# 초대에 답하면 은주가 먼저 말하고 성호가 이어서 말한다.
const SEE_YOU := "그럼 저녁 여섯 시부터 편하게 오세요!"
const DINNER_REPLIES := {
	"accept": [
		"어머, 잘됐네요! 앞으로도 종종 같이 먹어요.",
		"그럼 오늘은 숟가락 하나 더 놓으면 되겠군요.",
		SEE_YOU,
	],
	"hesitant": [
		"폐라니요. 밥은 여럿이 먹어야 맛있는 거예요.",
		TOO_MUCH_FOOD,
		SEE_YOU,
	],
	"decline": [
		"하긴, 이사 첫날이니 많이 피곤하시겠어요.",
		"그럼 다음에 같이 먹어요. 가까이 있으니까요.",
	],
}

const PREPARING_DINNER := "아직 저녁 준비 중이에요. 여섯 시에 같이 먹어요!"
const THOUGHT := "식사에 초대받았는데 빈손으로 가긴 좀 그렇네. 작은 선물이라도 챙겨 갈까?"
const WELCOME := "어머, 오셨네요! 마침 음식이 다 됐어요."
const GIFT_REPLIES := {
	"rare_crop": [
		"어머, 이렇게 귀한 걸요? 여보, 이것 좀 봐요!",
		"우리 둘이 맛만 보기 아깝네요. 같이 나눠 먹어요!",
	],
	"crop": [
		"직접 기르신 거예요? 따뜻한 밥이랑 잘 어울리겠어요.",
		"여보, 우리도 다음에 밭에서 딴 거 좀 나눠 드리자.",
	],
	"installation": [
		"이걸 다 챙겨 오셨어요? 어디에 놓으면 좋을까요?",
		"여보, 밥 먹고 같이 자리 한번 보자. 잘 쓸게요!",
	],
	"none": ["감사하긴요. 앞으로 자주 볼 사이인데. 얼른 앉으세요. 음식 식겠어요."],
}
const PACK_LUNCH := "아, 잠깐만요. 혼자 지내면 밥 챙겨 먹는 것도 일이잖아요. 내일 드시라고 조금 싸 뒀어요."
const TAKE_HOME := "집에 가져가서 출출할 때 드세요. 빈 그릇은 나중에 놀러 오실 때 가져오시고요."
const DINNER := [
	"이 쪽파전도 한 장 드셔 보세요. 아침에 저희 밭에서 뽑은 쪽파예요.",
	"여보, 한 장 더 부칠까? 셋이서 먹으니 금세 한 접시가 비었네.",
	PACK_LUNCH,
]

const OUTDOOR_GREETING := [
	[SEONGHO, ["텃밭은 잘돼 가요? 저는 아직 쪽파 심은 줄도 매번 헷갈려요."]],
	[EUNJU, ["잠깐 쉬었다 가요. 오늘은 평상에 햇볕이 잘 들어요."]],
]
const INDOOR_GREETING := [
	[EUNJU, ["비 오는 날엔 여기 창가가 제일 좋아요. 처마 끝에서 물 떨어지는 소리, 여기까지 들리죠?"]],
	[SEONGHO, ["서울 살 땐 뭘 둘 자리가 없어서 창틀에 화분을 줄 세워 뒀어요."]],
]
var met := false
var after_rain := false
var _last_topic := -1
var _last_waiting_topic := -1
var _visit_index := 0

static func portrait_for(line: String, speaker: String) -> Texture2D:
	# 두 사람의 장난스러운 초상화에서는 은주가 윙크한다. 성호의 농담은 단독 표정으로 보여 준다.
	if line == EUNJU_LAUGHS:
		return PLAYFUL_PORTRAIT
	if line == DINNER_REPLIES.hesitant[0]:
		return PORTRAIT
	if line in DINNER_REPLIES.accept:
		return HAPPY_PORTRAIT
	if line in DINNER_REPLIES.decline:
		return DISAPPOINTED_PORTRAIT
	if speaker == EUNJU:
		var mood := EunjuMood.WELCOME
		if line in [WELCOME, GIFT_REPLIES.crop[0], GIFT_REPLIES.rare_crop[0], GIFT_REPLIES.installation[0],
				Daily["eunju.crop"], Daily["eunju.rare_crop"]]:
			mood = EunjuMood.HAPPY
		elif line in [Daily["eunju.4"], Daily["eunju.away"], Daily["eunju.decline"]]:
			mood = EunjuMood.SAD
		elif line in [PACK_LUNCH, PREPARING_DINNER, Daily["eunju.lettuce"]]:
			mood = EunjuMood.WINK
		return Portrait.face(EUNJU_PORTRAIT, mood)
	if speaker == SEONGHO:
		var mood := SeonghoMood.SMILE
		if line in [TAKE_HOME, GIFT_REPLIES.crop[1], GIFT_REPLIES.rare_crop[1], GIFT_REPLIES.installation[1], Daily["seongho.harvest"]]:
			mood = SeonghoMood.HAPPY
		elif line in [OUTDOOR_GREETING[0][1][0], Daily["seongho.fence"], Daily["seongho.chest"], Daily["seongho.installation"]]:
			mood = SeonghoMood.SHEEPISH
		elif line in [TEASE_EUNJU, TOO_MUCH_FOOD, DINNER[1], Daily["seongho.4"], Daily["seongho.5"], Daily["seongho.water"]]:
			mood = SeonghoMood.JOKING
		return Portrait.face(SEONGHO_PORTRAIT, mood)
	return PORTRAIT

func _gift_kind(inventory: RefCounted, id: String) -> String:
	var item: Resource = inventory.catalog.get(id)
	if item == null or inventory.quantity(id) == 0:
		return ""
	if item.kind == item.Kind.CROP and inventory.harvested_quantity(id) > 0:
		return "rare_crop" if item.is_rare_produce else "crop"
	# 기본 제작대를 잃으면 다시 만들 수 없으므로 마지막 한 개는 남긴다.
	if id == "bouquet":
		return "installation"
	if item.placement != null and (item.kind != item.Kind.WORKBENCH or inventory.quantity(id) > 1):
		return "installation"
	return ""

func gift_items(inventory: RefCounted) -> PackedStringArray:
	var items := PackedStringArray()
	for id: String in inventory.catalog:
		if not _gift_kind(inventory, id).is_empty():
			items.append(id)
	return items

func give(inventory: RefCounted, id: String) -> String:
	if id == "none":
		return id
	var kind := _gift_kind(inventory, id)
	match kind:
		"crop", "rare_crop":
			return kind if inventory.deliver_selected_harvest(id, "couple") else ""
		"installation":
			return kind if inventory.remove_item(id, 1) else ""
	return ""

func next_greeting(indoors: bool) -> Array:
	var greetings := INDOOR_GREETING if indoors else OUTDOOR_GREETING
	var greeting: Array = greetings[_visit_index]
	_visit_index = (_visit_index + 1) % greetings.size()
	return greeting

func next_ambient_story(indoors: bool, season: String) -> Array:
	if not indoors and after_rain:
		after_rain = false
		_last_topic = Topic.AFTER_RAIN
		return STORIES[_last_topic]
	var choices := [Topic.RAIN, Topic.WINDOW] if indoors else [Topic.TEA, Topic.GARDEN]
	if not indoors and season == "summer":
		choices.append(Topic.SUMMER)
	_last_topic = choices[(choices.find(_last_topic) + 1) % choices.size()]
	return STORIES[_last_topic]

func next_waiting_story(season: String) -> Array:
	var choices := [Topic.WAITING, Topic.TEA, Topic.GARDEN]
	if season == "summer":
		choices.append(Topic.SUMMER)
	choices.erase(_last_waiting_topic)
	_last_waiting_topic = choices.pick_random()
	return STORIES[_last_waiting_topic]
