extends RefCounted

enum Topic { INTRO, TEA, GARDEN, SUMMER, RAIN, WINDOW, AFTER_RAIN }

const PORTRAIT := preload("res://assets/portraits/farm_couple.png")
const SEONGHO := "성호"
const EUNJU := "은주"
const STORIES := {
	Topic.INTRO: [SEONGHO, [
		"안녕하세요. 서울에서 이사 온 성호예요. 저희는 베란다에 화분 두 개를 놓고 채소를 키웠어요.",
		"저는 은주예요. 그땐 상추 몇 잎 따서 저녁상을 차렸어요. 이젠 둘이 앉아 쉴 자리도 생겼네요.",
	]],
	Topic.TEA: [EUNJU, [
		"여보, 오늘은 내 찻잔까지 데워 놨네?",
		"네가 차 식으면 안 마시는 거, 이제야 외웠지.",
	]],
	Topic.GARDEN: [SEONGHO, [
		"아침에 쪽파가 안 보이길래 어찌나 놀랐는지요.",
		"여보가 어제 부침개에 넣었잖아.",
		"아, 그래서 맛있었구나.",
	]],
	Topic.SUMMER: [EUNJU, [
		"여보, 상추 한 접시만 따 오랬는데 소쿠리가 왜 꽉 찼어?",
		"따다 보니 옆집 생각도 나서. 두 접시에 나눠 담자.",
	]],
	Topic.RAIN: [EUNJU, [
		"비 오는 날엔 여기 창가가 제일 좋아요. 처마 끝에서 물 떨어지는 소리, 여기까지 들리죠?",
		"여보가 그 소리 듣는 동안, 난 차 한 잔 더 우리고 올게.",
	]],
	Topic.WINDOW: [SEONGHO, [
		"서울 살 땐 뭘 둘 자리가 없어서 창틀에 화분을 줄 세워 뒀어요.",
		"지금도 비슷해요. 여보가 창틀에 심을 날짜 적은 쪽지를 줄 세워 두거든요.",
	]],
	Topic.AFTER_RAIN: [SEONGHO, [
		"여보, 이쪽에 앉아. 햇볕 드는 쪽부터 말랐어.",
		"그럼 조금만 옆으로 가 봐. 거기 둘 다 앉을 수 있어.",
	]],
}

var met := false
var after_rain := false
var last_topic := -1

func next_topic(indoors: bool, season: String) -> int:
	if not met:
		return Topic.INTRO
	if not indoors and after_rain:
		after_rain = false
		last_topic = Topic.AFTER_RAIN
		return last_topic
	var choices := [Topic.RAIN, Topic.WINDOW] if indoors else [Topic.TEA, Topic.GARDEN]
	if not indoors and season == "summer":
		choices.append(Topic.SUMMER)
	last_topic = choices[(choices.find(last_topic) + 1) % choices.size()]
	return last_topic
