extends CanvasLayer

signal finished
signal couple_line(left: bool)
signal intro_answered
signal gift_received(id: String)
signal choice_made(event: String, answer: String)
signal visit_finished
signal shop_page_changed
signal dinner_plan_changed
signal kimjang_changed
signal woody_changed
signal woody_visit_finished

# 저장에 진행 중인 단계만 기록한다. 이 필드가 없는 기존 농장은 인사를 마친 상태다.
enum Phase {
	DONE, APPROACH, NAME = 4, COMPLIMENT = 5, WORKBENCH_GIFT = 10, SEED_GIFT = 11, FIRST_CROP = 12,
	# 예전 저장의 2~3, 6~9는 기존 대화로 복원한다. 새 장면에는 새 번호를 쓴다.
	ARRIVAL = 13, REASON, CITY_LIFE, OWN_FARM, FRESH_START,
	EASY_LIFE, OWN_FARM_REPLY, CITY_REPLY, EASY_REPLY, CHAT, FOLLOW, GUIDE,
	FARM, UNTENDED, LOOK, SOIL, IMPRESSION, EAGER, EAGER_REPLY, UNSURE, UNSURE_REPLY,
	UNTIDY, UNTIDY_REPLY, REMEMBER, PRESENT, TASTE, THREE, LEAVE, GOODBYE, HOE_GIFT,
}
const INTRO_GIFTS := {Phase.HOE_GIFT: "hoe", Phase.SEED_GIFT: "spinach_seed", Phase.WORKBENCH_GIFT: "workbench"}
# 구버전 저장 판독 전용
enum Feast { NOT_OFFERED, ACTIVE, DELIVERED }
# 이장님의 김장 이벤트는 농사 경험치와 별도로 진행한다.
enum Kimjang { NOT_OFFERED, ACTIVE, DELIVERED }
enum ShopIntro { NOT_STARTED, EXPECTED, HELLO, MARKET, OFFER, SHORTAGE, REQUEST, DONE }
# 우디는 손도끼 제작 → 작은 나무 베기 → 목재 쓰임새 순으로 요령을 알려 준다.
# NONE: 소개 전, INTRODUCED: 소개를 들음, MET: 손도끼를 권함, AXE: 베는 요령을 들음, WOOD: 목재 쓰임새까지 들음.
enum Woody { NONE, INTRODUCED, MET, AXE, WOOD }
enum WoodyMood { NEUTRAL, HAPPY, SURPRISED, WORRIED, SHY }
const Portrait := preload("res://features/greeting/portrait_motion.gd")
const ResidentLines := preload("res://features/greeting/resident_lines.gd").TEXT
const Sundeok := preload("res://features/greeting/sundeok.gd")
const HEADMAN := preload("res://assets/portraits/village_headman.png")
const FARMER := preload("res://assets/portraits/farmer_thought.png")
enum HeadmanMood { NORMAL, LAUGH, PLAYFUL, SERIOUS, TUT }
enum FarmerMood { EAGER, HAPPY, CURIOUS, THOUGHT }
const WOODY_PORTRAITS := preload("res://assets/portraits/woody.png")
const WOODY_HELLO := "응? 새로 왔구나. 난 이 마을 목수 우디야."
const WOODY_HATCHET_HINT := "작은 나무부터 베어 봐. 다시 자라려면 오래 걸리니 필요한 만큼만 베고."
const ShopOrder := preload("res://features/greeting/shop_order.gd")
const DialogueWrap := preload("res://features/ui/dialogue_wrap.gd")
const UiScale := preload("res://features/ui/ui_scale.gd")
const Player := preload("res://features/player/player.gd")
# 과거 저장의 비료 수업 상태 번호를 보존한다.
enum Lesson { NONE, SOIL, OFFER, VINE, BENCH, ASSIGNED, COMPLETE, INVITED, PAST, TEA, CATCH_UP, HINT, READY }

const WOODY_YARD_LINES := [
	"오, 한 번에 쫙 갈라졌네!",
	"이 장작은 아랫집에 좀 갖다 줄까?",
	"이 나뭇결 좀 봐. 물결 같네.",
	"이만하면 됐어. 나머진 더 자라라.",
]
const WOODY_ROOM_LINES := [
	"강아지 집 문턱은 좀 더 낮춰야겠어.",
	"대팻밥이 꼭 사과 껍질 같네.",
	"이 자투리로 문손잡이나 만들까?",
	"빗소리에 대패 소리, 제법 잘 어울리네.",
]
const WOODY_REST_LINES := [
	"오늘은 도끼도 나도 쉬는 날이야.",
	"지붕이 튼튼하니 마음이 놓이네.",
	"이럴 땐 따뜻한 차 한 잔이지.",
]

const WOODY_DAILY_LINES := [
	"잔칫날엔 평상에 둘러앉아서 이야기 나누면 좋겠어.",
	"나무도 결을 보고 다뤄야 오래 써. 급할수록 한 번 더 들여다보는 게 좋아.",
	"비 오는 날엔 나무에 습기가 차. 그럴 땐 목공소 문을 열어 바람부터 들여.",
]
const WOODY_AXE_REACTION := "오, 벌써 손도끼가 있네!"
const WOODY_FIRST_CHOP := "벌써 나무도 베어 봤구나? 손이 제법 야무진데."
const WOODY_PRAISE := "제법인데? 목재는 도구에도, 가구에도 쓰여."
const Visits := preload("res://features/greeting/woody_visits.gd")
const WOODY_MOODS := {
	Visits.BLOCK_LINES[0]: WoodyMood.SURPRISED,
	Visits.FIRE_LINES[0]: WoodyMood.HAPPY,
	Visits.HOUSE_RAIN: WoodyMood.WORRIED,
	Visits.HOUSE_TENT: WoodyMood.WORRIED,
	Visits.HOUSE_DONE[0]: WoodyMood.HAPPY,
	Visits.HOUSE_DONE[-1]: WoodyMood.HAPPY,
	ResidentLines["woody.tent"]: WoodyMood.WORRIED,
	ResidentLines["woody.praise"]: WoodyMood.SHY,
	ResidentLines["woody.together"]: WoodyMood.HAPPY,
	WOODY_HELLO: WoodyMood.HAPPY,
	WOODY_AXE_REACTION: WoodyMood.SURPRISED,
	WOODY_FIRST_CHOP: WoodyMood.SURPRISED,
	WOODY_PRAISE: WoodyMood.HAPPY,
}

const REMARK_LINES := {
	"farming_level": "요새 자네 밭 구경하는 재미가 쏠쏠하다네. 제법 농부 티가 나더구먼.",
	"rare_harvest": "귀한 놈을 거뒀다면서? 자네 손끝에 복이 있나 보구먼.",
	"shop_order": "상점 주인이 자네 작물 칭찬을 어찌나 하던지. 내 어깨가 다 으쓱하더군.",
	"farm_expanded": "밭을 넓혔구먼. 너무 무리하지는 말게나.",
}
const HEADMAN_YARD_LINES := [
	"허허, 밭 한 바퀴 돌면 밥맛이 난다네.",
	"새싹이 날 땐 나도 매일 들여다봤지.",
	"흙 묻은 장화가 제일 편하구먼.",
	"밭일은 둘이 하면 금세라네.",
]
const HEADMAN_ROOM_LINES := [
	"허허, 차를 두 잔 우려 놓길 잘했구먼.",
	"저 찻잔도 나랑 나이가 비슷하다네.",
	"이 마루에 앉으면 옛날 생각이 난다네.",
	"나물은 여럿이 무쳐야 맛이 나지.",
]
const AMBIENT_SEASONS := {
	"spring": "봄나물 한 줌이면 밥 한 그릇 뚝딱이지.",
	"summer": "여름엔 오이 한 입이 참 시원하다네.",
	"autumn": "고구마 굽는 냄새가 그리운 계절이구먼.",
	"winter": "겨울 밭도 봄을 준비하고 있다네.",
}

const IDLE_LINES := [
	"밭을 돌보는 것도 좋지만 너무 무리하지는 말게. 농사는 하루 이틀 하고 말 일이 아니니 말일세.",
	"비 온 다음 날 흙 냄새가 참 좋다네. 그런 날은 일 안 해도 밭에 나가고 싶어지지.",
	"급할 것 없네. 작물도 사람도 제 속도로 크는 법이지.",
]
# 계절 이야기는 평소 이야기에 더해 그 계절에만 섞는다.
const SEASON_IDLE_LINES := {
	"spring": [
		"어디선가 꽃향기가 나는구먼. 산책하기 참 좋은 날일세.",
		"이맘때 내리는 비는 한 방울도 아깝지 않다네. 땅이 잘 받아 먹거든.",
	],
	"summer": [
		"한낮에는 그늘에서 쉬어 가게. 작물도 농부도 더위에는 약하니 말이야.",
		"여름 소나기는 금방 그친다네. 처마 밑에서 잠깐 쉬었다 가게나.",
	],
	"autumn": [
		"찬바람이 불면 김장 준비를 해야지. 쪽파가 좋으면 양념 맛도 살아난다네.",
		"가을에는 바구니가 아무리 많아도 모자란다네.",
		"해가 많이 짧아졌구먼. 해 지기 전에 밭을 한 번 더 둘러보게나.",
	],
	"winter": [
		"겨울에는 이웃과 김치를 나눠 먹는 재미가 있다네. 김장할 때가 되면 쪽파부터 챙기게 되지.",
		"이런 날에는 따뜻한 차 한잔이 제일이지.",
		"땅도 겨울에는 쉬어야 봄에 힘을 쓴다네. 자네도 좀 쉬어 가게.",
	],
}
const FarmGrid := preload("res://features/farm/farm_grid.gd")
const RequestRewards := preload("res://config/request_rewards.gd")
const KIMJANG_CROP := preload("res://config/crops/scallion.tres")
const KIMJANG_QUANTITY := 6
const KIMJANG_REWARD := "headman_deliver_scallion"
const KIMJANG_THANKS := "허허, 향 한번 좋구먼! 올해 김치는 자네 덕에 맛있겠어."
const LOOK_SECONDS := 2.0
const LINES := {
	Phase.ARRIVAL: "어이쿠, 자네가 오늘 이사 온다는 사람이구먼!",
	Phase.NAME: "난 이 마을 이장일세. 자네 이름은 뭔가?",
	Phase.COMPLIMENT: "%s 씨라… 좋은 이름이구먼.",
	Phase.REASON: "괜찮다면 우리 마을에 오게 된 사연을 좀 들려주겠나?",
	Phase.OWN_FARM: "허허, 요즘 보기 드문 젊은이로군!",
	Phase.OWN_FARM_REPLY: "우리 마을에 제대로 찾아왔네.",
	Phase.CITY_LIFE: "그랬구먼. 여긴 하루가 제법 느리게 흘러간다네.",
	Phase.CITY_REPLY: "지내다 보면 마음도 한결 편해질 걸세.",
	Phase.EASY_LIFE: "허허, 자네도 나처럼 농사일을 만만히 봤구먼.",
	Phase.EASY_REPLY: "나도 막상 호미를 쥐어 보니 해가 짧더군.",
	Phase.CHAT: "내 정신 좀 보게. 짐도 못 푼 사람을 붙잡고 있었구먼.",
	Phase.FOLLOW: "자, 자네가 지낼 곳부터 보여 주겠네. 따라오게나.",
	Phase.FARM: "자, 여기가 앞으로 자네가 지낼 곳일세.",
	Phase.UNTENDED: "좀 어수선하지? 한동안 주인이 없었거든.",
	Phase.SOIL: "그래도 흙 하나는 기가 막히게 좋다네.",
	Phase.IMPRESSION: "어떤가, 마음에 드는가?",
	Phase.EAGER: "허허, 시작부터 기운이 좋구먼.",
	Phase.EAGER_REPLY: "나도 자네 밭이 어떻게 변할지 기대되는걸.",
	Phase.UNSURE: "처음부터 잘하는 사람이 어디 있겠나.",
	Phase.UNSURE_REPLY: "모르는 게 있으면 이 늙은이를 찾아오게나.",
	Phase.UNTIDY: "허허, 요즘 젊은이들은 참 편하게 시작하려는구먼.",
	Phase.UNTIDY_REPLY: "그래도 한 고랑씩 손을 보다 보면 금세 정이 들 걸세.",
	Phase.REMEMBER: "아차, 내 정신 좀 보게.",
	Phase.PRESENT: "자네 주려고 챙겨 온 게 있다네.",
	Phase.FIRST_CROP: "시금치는 처음 농사짓는 사람도 기르기 수월하다네.",
	Phase.LEAVE: "그럼 난 이만 가 보겠네.",
	Phase.GOODBYE: "필요한 게 있으면 언제든 찾아오게나.",
	# 예전에 새 출발을 골랐던 저장의 답변은 유지한다.
	Phase.FRESH_START: "새로운 시작이라… 나도 그런 시절이 있었지. 좋은 선택이었으면 좋겠구먼.",
}



var life: RefCounted
var player_name := ""
var actors_focus := Vector2.ZERO
var guide_area := Rect2()
var _return_to_headman := false
@onready var name_field: LineEdit = %PlayerName

var phase := Phase.DONE
var ui_scale := 1.0

var _dinner_question := false
var dinner_gift_planned := false:
	set(value):
		if dinner_gift_planned != value:
			dinner_gift_planned = value
			dinner_plan_changed.emit()
var _gift_question := false
var _planning_gift := false
var _guest_continues := false
var _guest_gift: Resource
var _gift_count := 1
var _gift_waiting := 0
var _tent_question := false
var _shop_question := false
var _poppy_question := ""
var met_at_tent := false
var _guest_done := Callable()
var _guest_speaker := ""
var _guest_other_speaker := ""
var kimjang := Kimjang.NOT_OFFERED
var _kimjang_payment := 0
var shop_intro := ShopIntro.NOT_STARTED
var shop_order := ShopOrder.new()
var _last_idle_line := ""
var farm_grid: RefCounted
var has_house := true
var _headman: Node2D
var _visitor: Node
var _farmer: Node2D
var _at_hall := false
var look_time := 0.0
var gift_settings: Resource
var _window_size := Vector2i.ZERO
var _visit_lines := PackedStringArray()
var _offering_kimjang := false
var _reply_mood := -1

# 답변 ID, 선택지, 반응 대사, 해당 주민의 첫 반응 표정. 호감도 점수와는 별개다.
const REPLIES := {
	"poppy": [
		["kind", "괜찮아요. 뽀삐도 나물이 좋은가 봐요!", "아이고, 내 옆에서 나물 다듬는 걸 하도 봐서 그런가 봐. 허허.", Sundeok.Mood.WELCOME],
		["worried", "다음엔 작물도 먹을까 봐 걱정돼요.", "그렇지. 애써 키운 걸 한입에 꿀꺽하면 어쩐대.", Sundeok.Mood.WORRIED],
		["scold", "강아지 단속 좀 하세요.", "…그래. 내가 잘 살폈어야 했는데. 미안하구나.", Sundeok.Mood.WORRIED],
	],
	"poppy_fenced": [
		["kind", "뽀삐는 언제든 놀러 와도 돼요!", "그 말 들었니, 뽀삐야? 다음엔 할미랑 같이 오자꾸나.", Sundeok.Mood.WELCOME],
		["worried", "울타리를 세워 두길 잘했네요.", "그러게. 밭은 무사한데 울타리가 봉변을 당했네. 허허.", Sundeok.Mood.SMILE],
		["scold", "강아지 단속 좀 하세요.", "…그래. 내가 잘 살폈어야 했는데. 미안하구나.", Sundeok.Mood.WORRIED],
	],
	"kimjang": [
		["accept", "그럼요! 제가 준비할게요.", "허허, 자네가 있으니 한시름 놓이는구먼.", HeadmanMood.LAUGH],
		["hesitant", "조금 걸려도 해 볼게요.", "급할 것 없네. 김장이야 다 같이 하는 거지.", HeadmanMood.NORMAL],
		["decline", "이번에는 어려울 것 같아요.", "괜찮네. 자네 밭부터 잘 돌보게나.", HeadmanMood.NORMAL],
	],
	"house_offer": [
		["kind", "우디가 지어 줄 수 있어?", "……뭐, 그런 게 내 일이니까.", WoodyMood.SURPRISED],
		["wait", "아직은 텐트도 괜찮아.", "그래. 천천히 생각해 봐.", WoodyMood.NEUTRAL],
		["rude", "집 지으라고 영업하러 온 거야?", "……그냥 걱정돼서 온 건데.", WoodyMood.WORRIED],
	],
	"house_done": [
		["thanks", "정말 마음에 들어. 고마워!", "……그래? 다행이네.", WoodyMood.SHY],
		["home", "이제야 내 집이 생겼네.", "응. 이제 네 집이야.", WoodyMood.NEUTRAL],
		["rude", "생각보다 별거 없네.", "……나름 신경 썼는데.", WoodyMood.WORRIED],
	],
	"block_reply": [
		["praise", "우디는 정말 못 만드는 게 없네요!", "어? 뭐… 이 정도는 별거 아니야.", WoodyMood.SHY],
		["thanks", "고마워요. 잘 써 볼게요.", "응. 손 조심하고.", WoodyMood.NEUTRAL],
		["simple", "생각보다 간단하네요.", "…보기엔 그렇지.", WoodyMood.NEUTRAL],
	],
	"fire_reply": [
		["together", "그럼 다음에 같이 불멍해요!", "…그래. 장작은 내가 좀 가져올게.", WoodyMood.HAPPY],
		["curious", "우디도 불멍을 좋아하는군요?", "응. 가만히 보고 있으면 마음이 편해져.", WoodyMood.NEUTRAL],
		["alone", "저는 혼자 있는 게 더 좋아요.", "아… 그렇구나. 알겠어.", WoodyMood.WORRIED],
	],
}

var _visit_inventory: RefCounted
var woody := Woody.NONE
var has_woody := false
var talking_to_woody := false
var shopkeeper_returned := false
var visits := Visits.new()
var _last_woody_line := ""
# 이장님이 이미 이야기한 성과. 농사 레벨은 "farming_level_2"처럼 레벨마다 따로 기록한다.
var headman_remarks: Array[String] = []
@onready var _headman_portrait := Portrait.face(HEADMAN)

func _ready() -> void:
	$Dialogue/Portrait.texture = _headman_portrait
	set_process(false)
	set_process_input(false)
	name_field.text_changed.connect(_update_confirm)
	name_field.text_submitted.connect(_confirm_name)
	%Confirm.pressed.connect(func(): _confirm_name(name_field.text))
	%Regular.pressed.connect(_choose_shop_visit.bind("regular"))
	%Goods.pressed.connect(_choose_shop_visit.bind("goods"))
	%CraftOwn.pressed.connect(_choose_shop_visit.bind("craft"))
	%Kind.pressed.connect(_choose_tent.bind("kind"))
	%Sleep.pressed.connect(_choose_tent.bind("sleep"))
	%Small.pressed.connect(_choose_tent.bind("small"))
	%ThankHosts.pressed.connect(_choose_gift.bind(false))
	%PickGift.pressed.connect(_choose_gift.bind(true))
	for option: Button in [%ThankHosts, %PickGift]:
		var mood := FarmerMood.EAGER if option == %ThankHosts else FarmerMood.CURIOUS
		option.mouse_entered.connect(_gift_expression.bind(mood))
		option.focus_entered.connect(_gift_expression.bind(mood))
		option.mouse_exited.connect(_gift_expression.bind(FarmerMood.THOUGHT))
	%ThankHosts.button_down.connect(_gift_expression.bind(FarmerMood.HAPPY))
	%ThankHosts.button_up.connect(_gift_expression.bind(FarmerMood.EAGER))
	%JoinDinner.pressed.connect(_choose_dinner.bind("accept"))
	%HesitateDinner.pressed.connect(_choose_dinner.bind("hesitant"))
	%RestAlone.pressed.connect(_choose_dinner.bind("decline"))
	%CityLife.pressed.connect(_choose_reason.bind(Phase.CITY_LIFE))
	%OwnFarm.pressed.connect(_choose_reason.bind(Phase.OWN_FARM))
	%EasyLife.pressed.connect(_choose_reason.bind(Phase.EASY_LIFE))
	%Eager.pressed.connect(_choose_impression.bind(Phase.EAGER, "eager"))
	%Unsure.pressed.connect(_choose_impression.bind(Phase.UNSURE, "unsure"))
	%Untidy.pressed.connect(_choose_impression.bind(Phase.UNTIDY, "untidy"))
	%Next.pressed.connect(_advance)
	$RecipePopup.confirmed.connect(_confirm_reward)
	%AcceptOffer.pressed.connect(_answer_offer.bind(0))
	%CautiousOffer.pressed.connect(_answer_offer.bind(1))
	%SkipOffer.pressed.connect(_skip_visit_dialogue)
	%DeclineOffer.pressed.connect(_answer_offer.bind(2))
	$Dialogue.visibility_changed.connect(_stop_headman_motion_when_closed)

static func hall_foot(grid: RefCounted) -> Vector2:
	return grid.village_hall.door + Vector2(0.56, 1.65) * grid.tile_size

static func meeting_foot(grid: RefCounted) -> Vector2:
	return grid.cell_center(grid.boundary.gate_cell()) + Vector2(0.22, 0.19) * grid.tile_size

static func headman_foot(grid: RefCounted) -> Vector2:
	var offset := Vector2(-1.125, 0.4 if grid.boundary.east_gate else 0.0)
	return meeting_foot(grid) + offset * grid.tile_size

func begin(player: Node2D, headman: Node2D, from_phase: Phase, journey := {}, at_hall := false) -> void:
	# 예전 인사에서 이름을 묻기 전의 페이지와 선물 전의 마을 소개를 각각 이어 받는다.
	phase = Phase.FIRST_CROP if from_phase in [Phase.THREE, Phase.TASTE] else from_phase
	if phase > Phase.APPROACH and phase < Phase.NAME:
		phase = Phase.NAME
	elif phase > Phase.COMPLIMENT and phase < Phase.WORKBENCH_GIFT:
		phase = Phase.WORKBENCH_GIFT
	_headman = headman
	_visitor = headman.get_node("Visit")
	_farmer = player
	_at_hall = at_hall
	# 안내 도중이나 입구에서 저장한 경우 두 사람의 실제 위치를 이어받는다.
	if not journey.has("foot") or phase == Phase.APPROACH:
		player.position = hall_foot(player.grid) if at_hall else meeting_foot(player.grid)
	player.facing = Vector2i.DOWN if at_hall and phase == Phase.APPROACH else Vector2i.LEFT
	player.greeting_open = true
	player.refresh_visual()
	show()
	set_process_input(true)
	set_process(true)
	_fit_dialogue()
	if phase == Phase.APPROACH:
		if at_hall:
			var road: PackedVector2Array = player.grid.village_paths.hall
			var start: Vector2 = road[0] if not road.is_empty() else player.grid.village_hall.door + Vector2.DOWN * 2.25 * player.grid.tile_size
			_visitor.approach_from(start)
			_visitor.arrived.connect(func(_place):
				player.facing = Vector2i.LEFT
				player.refresh_visual()
			, CONNECT_ONE_SHOT)
		else:
			_visitor.come_to_farm()
		_visitor.restore_journey(journey)
	elif phase == Phase.GUIDE:
		_visitor.wait_at_field(journey.get("foot", headman_foot(player.grid)))
		_start_guide(journey)
	else:
		_visitor.wait_at_field(journey.get("foot", _visitor.meeting))
		player.face_guide(headman.position)
		if phase != Phase.LOOK:
			_show_line()

func _start_guide(journey := {}) -> void:
	phase = Phase.GUIDE
	_return_to_headman = false
	_at_hall = false
	$Dialogue.hide()
	$GuideGoal.show()
	_farmer.face_guide(_headman.position)
	_farmer.following_headman = true
	_visitor.guide_to_farm(headman_foot(farm_grid), journey)

func _position_guide_key(offset: Vector2) -> void:
	var key: Label = $GuideGoal/MoveKey
	var arrow: Label = key.get_node("Arrow")
	var body: Sprite2D = _headman.get_node("Art/Body")
	var head := body.get_global_transform_with_canvas() * Vector2(0, body.get_rect().position.y)
	var screen := UiScale.safe_area(get_viewport(), get_window())
	var aim := head + Vector2.UP * 42.0 * ui_scale
	# 화면을 벗어난 이장님은 가장자리에서 진행 방향을 가리킨다.
	var bounds := screen.grow_individual(-56 * ui_scale, -32 * ui_scale, -56 * ui_scale, -100 * ui_scale)
	var point := aim.clamp(bounds.position, bounds.end)
	var direction := aim - point
	if _return_to_headman and not direction.is_zero_approx():
		direction = offset
	arrow.position = Vector2(0, 20)
	arrow.text = "▼"
	if absf(direction.x) > absf(direction.y):
		arrow.text = "◀" if direction.x < 0 else "▶"
		arrow.position = Vector2(signf(direction.x) * 47, 3)
	elif direction.y < 0:
		arrow.text = "▲"
		arrow.position.y = -15
	key.position = ((point - $GuideGoal.position) / ui_scale - key.size * 0.5).round()
	# 두 사람이 세로로 붙어 걸을 때 농부를 가리는 동안만 안내를 접는다.
	var visual: AnimatedSprite2D = _farmer.get_node("Visual")
	var size := visual.sprite_frames.get_frame_texture(visual.animation, visual.frame).get_size()
	var farmer := visual.get_global_transform_with_canvas() * Rect2(visual.offset - size * 0.5, size)
	key.visible = not farmer.intersects(key.get_global_rect().merge(arrow.get_global_rect()))

func _check_gate() -> void:
	var gate := meeting_foot(farm_grid)
	var tile: float = farm_grid.tile_size
	var offset := _headman.position - _farmer.position
	# 평소 세 칸 앞에서 기다릴 때는 목표를 유지하고, 길을 벗어나면 복귀 방향을 안내한다.
	if offset.length() > tile * 3.5:
		_return_to_headman = true
	elif offset.length() <= tile * 2.0:
		_return_to_headman = false
	_position_guide_key(offset)
	if _return_to_headman:
		var direction := "←" if offset.x < 0 else "→"
		if absf(offset.y) > absf(offset.x):
			direction = "↑" if offset.y < 0 else "↓"
		$GuideGoal.text = tr("%s  이장님이 기다리고 있어요.") % direction
	else:
		$GuideGoal.text = tr("이장님을 따라 농장으로 가 볼까요?")
	# 회관에서 바로 걸어온 농부가 입구를 지나치기 전에 두 사람이 모두 도착했는지 판정한다.
	if _farmer.position.distance_to(gate) > tile * 1.75 or offset.length() > tile * 2.65:
		return
	var remaining := _headman.position.distance_to(headman_foot(farm_grid))
	if remaining > tile * 1.45 or (remaining > tile * 0.65 and _farmer.position.y < gate.y):
		return
	_visitor.wait_at_field(_headman.position)
	_farmer.following_headman = false
	_farmer.face_guide(_headman.position)
	$GuideGoal.hide()
	phase = Phase.FARM
	_show_line()
	intro_answered.emit()

func can_offer_shop_order(_inventory: RefCounted) -> bool:
	return shopkeeper_returned and not shop_order.accepted

func needs_first_workbench(inventory: RefCounted) -> bool:
	return phase == Phase.DONE and not player_name.is_empty() and inventory.quantity(FarmGrid.BENCH_ITEM) > 0 \
		and inventory.progression.history.count("place", FarmGrid.BENCH_ITEM) == 0

func ask_shop_visit(portrait: Texture2D, done: Callable) -> void:
	_shop_question = true
	guest_dialogue("상점 아저씨", portrait, PackedStringArray(["앞으로 농장을 가꾸시려면 필요한 게 참 많으시겠어요."]), done)

func _choose_shop_visit(answer: String) -> void:
	if not _shop_question:
		return
	_shop_question = false
	%ShopReplies.hide()
	_guest_done = _guest_done.bind(answer)
	_advance()

func ask_tent(done: Callable) -> void:
	_tent_question = true
	guest_dialogue("우디", woody_portrait(WoodyMood.NEUTRAL), PackedStringArray(["괜찮지?"]), done)

func _choose_tent(answer: String) -> void:
	if not _tent_question:
		return
	_tent_question = false
	%TentReplies.hide()
	_guest_done = _guest_done.bind(answer)
	_advance()

const Couple := preload("res://features/greeting/couple_dialogue.gd")

func ask_couple_dinner(saved_answer: String, done: Callable) -> void:
	# 답한 뒤 반응을 다 듣기 전에 저장했다면 두 사람의 대사만 이어서 보여 준다.
	_dinner_question = not Couple.DINNER_REPLIES.has(saved_answer)
	var intro: Array = Couple.STORIES[Couple.Topic.INTRO]
	var lines: Array = intro[1] if _dinner_question else Couple.DINNER_REPLIES[saved_answer]
	guest_dialogue(intro[0], Couple.PORTRAIT, PackedStringArray(lines), done, Couple.SEONGHO, saved_answer in ["accept", "hesitant"])

func _choose_dinner(answer: String) -> void:
	if not %DinnerReplies.is_visible_in_tree():
		return
	_dinner_question = false
	_guest_continues = answer != "decline"
	_visit_lines = PackedStringArray(Couple.DINNER_REPLIES[answer])
	choice_made.emit("couple_dinner", answer)
	_show_line()

func ask_poppy(grandma: Node, saved_answer: String, done: Callable, fenced := false) -> void:
	var topic := "poppy_fenced" if fenced else "poppy"
	_poppy_question = topic if saved_answer.is_empty() else ""
	var lines := PackedStringArray(["뽀삐야! 안 돼!", "집에선 풀 한 잎 안 먹더니 남의 마당에선 웬일이여!",
		"아이고, 미안해서 어쩌나. 우리 뽀삐가 사고를 쳤네."])
	if fenced:
		lines = PackedStringArray(["뽀삐야! 안 돼!", "아이고, 울타리를 벌써 세워 놨구먼!",
			"뽀삐야, 남의 집 울타리에 네 거라고 표시까지 해 놓으면 어쩌니!"])
	if not saved_answer.is_empty():
		for reply: Array in REPLIES[topic]:
			if reply[0] == saved_answer:
				lines = PackedStringArray([reply[2]])
				_reply_mood = reply[3]
				break
	guest_dialogue(grandma.SPEAKER, grandma.PORTRAIT, lines, done, "", true)

func _reply_event() -> String:
	if _visit_lines.size() != 1:
		return ""
	if not _poppy_question.is_empty():
		return _poppy_question
	if _offering_kimjang:
		return "kimjang"
	if talking_to_woody or visits.active():
		return visits.pending_reply
	return ""

func _has_three_replies() -> bool:
	return phase in [Phase.REASON, Phase.IMPRESSION] or _tent_question or _shop_question \
		or (_dinner_question and _visit_lines.size() == 1) or not _reply_event().is_empty()

func _gift_expression(mood: FarmerMood) -> void:
	if _planning_gift:
		$Dialogue/Portrait.texture = Portrait.face(FARMER, mood)

func ask_gift_plan(done: Callable) -> void:
	_planning_gift = true
	_gift_question = true
	%ThankHosts.text = tr("챙겨 간다")
	%PickGift.text = tr("빈손으로 간다")
	guest_dialogue(player_name if not player_name.is_empty() else "나", Portrait.face(FARMER, FarmerMood.THOUGHT), PackedStringArray([Couple.THOUGHT]), done)

func ask_dinner_gift(done: Callable) -> void:
	%ThankHosts.text = tr("초대해 주셔서 감사해요.")
	%PickGift.text = tr("작은 선물을 준비했어요.")
	_gift_question = true
	guest_dialogue(Couple.EUNJU, Couple.PORTRAIT, PackedStringArray([Couple.WELCOME]), done)

func _choose_gift(second: bool) -> void:
	if not _gift_question:
		return
	_gift_question = false
	%GiftReplies.hide()
	_guest_done = _guest_done.bind(not second if _planning_gift else second)
	_planning_gift = false
	_advance()

func show_lunch(item: Resource, waiting: bool, done: Callable) -> void:
	_guest_gift = item
	_gift_count = 1
	_gift_waiting = int(waiting)
	guest_dialogue(Couple.SEONGHO, Couple.PORTRAIT, PackedStringArray([Couple.TAKE_HOME]), done)

func show_poppy_gift(grandma: Node, item: Resource, amount: int, waiting: int, done: Callable) -> void:
	_guest_gift = item
	_gift_count = amount
	_gift_waiting = waiting
	var line := "모자라면 목조 제작대에서 더 만들면 돼. 자, 뽀삐야! 집에 가자!"
	if item.id == "lunchbox":
		line = "밥은 꼭 챙겨 먹어야 혀. 뽀삐야, 우리도 집에 가자!"
	guest_dialogue(grandma.SPEAKER, grandma.PORTRAIT, PackedStringArray([line]), done)

func guest_dialogue(speaker: String, portrait: Texture2D, lines: PackedStringArray, done: Callable, other_speaker := "", continues := false) -> void:
	_guest_continues = continues
	_guest_done = done
	_guest_speaker = speaker
	_guest_other_speaker = other_speaker
	_visit_lines = lines
	$Dialogue/Portrait.texture = portrait
	show()
	set_process_input(true)
	set_process(true)
	_show_line(true)

func is_request_ready(inventory: RefCounted) -> bool:
	return can_report_request(inventory) or can_offer_kimjang(inventory)

## 쪽파를 기를 수 있게 된 농부에게 김장을 부탁한다.
func can_offer_kimjang(inventory: RefCounted) -> bool:
	return kimjang == Kimjang.NOT_OFFERED and (met_at_tent or woody != Woody.NONE) and inventory.progression.level("farming") >= 3 \
		and farm_grid != null and farm_grid.season_id in ["autumn", "winter"]

func can_report_request(inventory: RefCounted) -> bool:
	return kimjang == Kimjang.ACTIVE and not inventory.harvest_for_delivery(KIMJANG_CROP.id, KIMJANG_QUANTITY).is_empty()

func request_reward_amounts() -> Dictionary[String, int]:
	return {
		KIMJANG_REWARD: _kimjang_payment,
	}

func earned_request_rewards(_inventory: RefCounted) -> Dictionary[String, int]:
	var earned := request_reward_amounts()
	if kimjang != Kimjang.DELIVERED or _kimjang_payment == 0:
		earned.erase(KIMJANG_REWARD)
	return earned

func visit(headman: Node2D, inventory: RefCounted, at_home := false, board_ready := false) -> void:
	_headman = headman
	_visit_inventory = inventory
	$RoomRequestCorner.hide()
	var entering: bool = at_home and not $Interior.visible
	if at_home:
		$Interior.face_host()
	show()
	set_process_input(true)
	set_process(true)
	if entering and (board_ready or can_report_request(inventory)):
		_fit_dialogue()
		$Dialogue.hide()
		return
	_visit_kimjang(inventory)
	_fit_dialogue()
	_show_line()

func _visit_kimjang(inventory: RefCounted) -> void:
	match kimjang:
		Kimjang.NOT_OFFERED:
			_offering_kimjang = can_offer_kimjang(inventory)
			if not _offering_kimjang:
				_small_talk(inventory)
				return
			_visit_lines.append("올해도 이웃과 김장을 나눠 먹을 참이라네.")
			_visit_lines.append("이것저것 다 챙겼다 싶었더니 쪽파가 모자라지 뭔가.")
			_visit_lines.append("김장 양념에 송송 썰어 넣게, 자네 밭에서 쪽파 여섯 단만 길러 주겠나?")
		Kimjang.ACTIVE:
			# 가방에서 빠지기 전에 직접 기른 여섯 단의 실제 품질별 판매가를 확인한다.
			var items: Dictionary = inventory.harvest_for_delivery(KIMJANG_CROP.id, KIMJANG_QUANTITY)
			var payment := RequestRewards.delivery_price(inventory.sale_quote(items))
			if payment > 0 and inventory.deliver_harvest(KIMJANG_CROP.id, KIMJANG_QUANTITY, "headman"):
				_kimjang_payment = payment
				kimjang = Kimjang.DELIVERED
				_visit_lines.append(KIMJANG_THANKS)
				kimjang_changed.emit()
			else:
				_visit_lines.append("쪽파는 뿌리만 남겨 두면 또 올라온다네. 천천히 거두게나.")
		Kimjang.DELIVERED:
			_small_talk(inventory)

## 아직 이야기하지 않은 성과가 있으면 하나만 꺼내고, 없으면 평소 이야기를 고른다.
func _small_talk(inventory: RefCounted) -> void:
	for id in achieved_remarks(inventory):
		if not headman_remarks.has(id):
			headman_remarks.append(id)
			var specific: String = life.talk("headman", false, false, false, id) if life != null else ""
			_visit_lines.append(specific if specific != "" else REMARK_LINES["farming_level" if id.begins_with("farming_level") else id])
			return
	var daily: String = life.talk("headman") if life != null else ""
	if not daily.is_empty():
		_visit_lines.append(daily)
		return
	var lines := idle_lines(farm_grid.season_id if farm_grid != null else "")
	# 바로 앞 평소 이야기는 되풀이하지 않는다.
	lines.erase(_last_idle_line)
	_last_idle_line = lines.pick_random()
	_visit_lines.append(_last_idle_line)

## 그 계절에 이장님이 할 수 있는 평소 이야기.
static func idle_lines(season: String) -> Array:
	return IDLE_LINES + SEASON_IDLE_LINES.get(season, [])

## 이장님이 반응할 수 있는 성과를 말하는 순서대로 돌려준다.
func achieved_remarks(inventory: RefCounted) -> Array[String]:
	var progress: RefCounted = inventory.progression
	var ids: Array[String] = []
	if progress.level("farming") >= 2:
		ids.append("farming_level_%d" % progress.level("farming"))
	for key: String in progress.history.records:
		var parts := key.split("/")
		if parts[0] == "harvest" and parts.size() > 2 and inventory.catalog.has(parts[2]) and inventory.catalog[parts[2]].is_rare_produce:
			ids.append("rare_harvest")
			break
	if inventory.paid_request_amount(ShopOrder.RECEIPT) > 0:
		ids.append("shop_order")
	if progress.history.count("expand") > 0:
		ids.append("farm_expanded")
	return ids

func finish_house_transition() -> void:
	if $Interior.visible and not $Dialogue.visible:
		$Interior.explore()

func _process(delta: float) -> void:
	if phase == Phase.GUIDE:
		_check_gate()
	elif phase == Phase.LOOK:
		look_time += delta
		if look_time >= LOOK_SECONDS:
			phase = Phase.SOIL
			_show_line()
	if _window_size != get_window().size:
		_fit_dialogue()

func visitor_arrived(place: int) -> void:
	if phase == Phase.APPROACH and place == _visitor.Place.FARM:
		phase = Phase.ARRIVAL
		_show_line()

func _fit_dialogue() -> void:
	_window_size = get_window().size
	var screen := UiScale.safe_area(get_viewport(), get_window())
	if $Interior.visible:
		$Interior.fit(screen)
	$GuideGoal.position = Vector2(screen.get_center().x - 146 * ui_scale, screen.end.y - 60 * ui_scale).round()
	$GuideGoal.scale = Vector2.ONE * ui_scale
	# 위쪽은 이동 키와 화살표, 아래쪽은 안내판과 발밑 여백을 비운다.
	guide_area = screen.grow_individual(0, -64 * ui_scale, 0, -72 * ui_scale)
	var logical_width := screen.size.x / ui_scale
	var compact := logical_width < 560
	var inset := Vector2(8, 8) if compact else Vector2(18, 15)
	var panel: Control = $Dialogue
	panel.scale = Vector2.ONE * ui_scale
	# 첫인사 내내 세 답변이 들어갈 높이를 유지해 대화 도중 카메라가 움직이지 않게 한다.
	var height := 155 if compact else 148
	if phase != Phase.DONE or _dinner_question or _tent_question or _shop_question or not _poppy_question.is_empty() \
			or talking_to_woody or visits.active() or _offering_kimjang:
		height = 180 if compact else 168
	panel.size = Vector2(minf(526, logical_width - inset.x * 2), height)
	panel.position = Vector2(screen.get_center().x - panel.size.x * ui_scale * 0.5, screen.end.y - panel.size.y * ui_scale - inset.y).round()
	actors_focus = Vector2(screen.get_center().x, lerpf(screen.position.y, panel.position.y, 0.8)).round()
	# 두 사람이 함께 나온 초상화에만 가로 여백을 더 준다.
	var portrait: TextureRect = $Dialogue/Portrait
	var paired := portrait.texture != null and portrait.texture.get_width() > portrait.texture.get_height()
	var width := (94 if compact else 144) if paired else (84 if compact else 116)
	$Dialogue/PortraitWell.offset_right = 10 + width
	var aspect := portrait.texture.get_size().aspect() if paired else 1.0
	var portrait_height := minf(floorf((width - 6) / aspect), panel.size.y - 48)
	portrait.position = Vector2(13, panel.size.y - 36 - portrait_height)
	portrait.size = Vector2(width - 6, portrait_height)
	$Dialogue/Nameplate.size.x = width - 8
	$Dialogue/Page.offset_left = width + 16
	var left := width + 30
	$Dialogue/Speech.offset_left = left
	UiScale.center($RecipePopup/Frame, screen, ui_scale)
	%NameRow.offset_left = left
	%Reasons.offset_left = left
	%Impressions.offset_left = left
	%DinnerReplies.offset_left = left
	%TentReplies.offset_left = left
	%ShopReplies.offset_left = left
	%GiftReplies.offset_left = left
	%OfferReplies.offset_left = left
	%Confirm.custom_minimum_size.x = 56 if compact else 80
	if $Dialogue.visible:
		_present_speech()

func _headman_mood() -> HeadmanMood:
	if not _visit_lines.is_empty():
		var line := _visit_lines[0]
		if line in [ResidentLines["headman.rare"], ResidentLines["headman.lv5"], ResidentLines["headman.untidy"]]:
			return HeadmanMood.PLAYFUL
		if line in [KIMJANG_THANKS, ResidentLines["headman.kimjang"], ResidentLines["headman.lv4"], ResidentLines["headman.expand"]]:
			return HeadmanMood.LAUGH
		return HeadmanMood.NORMAL
	match phase:
		Phase.OWN_FARM, Phase.EAGER, Phase.COMPLIMENT:
			return HeadmanMood.LAUGH
		Phase.EASY_LIFE, Phase.UNTIDY:
			return HeadmanMood.TUT
		Phase.REMEMBER:
			return HeadmanMood.PLAYFUL
		Phase.UNTENDED:
			return HeadmanMood.SERIOUS
	return HeadmanMood.NORMAL

func _confirm_reward() -> void:
	if _guest_gift != null:
		# 선물 확인 뒤에는 아직 읽지 않은 작별 인사를 먼저 보여 준다.
		_guest_gift = null
		_show_line(true)
		return
	_advance()

func _show_line(fit_dialogue := false) -> void:
	if _guest_gift != null and _guest_speaker == Sundeok.SPEAKER:
		$Dialogue.hide()
		_fit_dialogue()
		$RecipePopup.present_gift(_guest_gift, _gift_count, _gift_waiting)
		return
	if phase in INTRO_GIFTS and gift_settings != null:
		var id: String = INTRO_GIFTS[phase]
		$Dialogue.hide()
		$RecipePopup.present_gift(_farmer.inventory.catalog[id], gift_settings.initial_quantities[id])
		return
	if not _visit_lines.is_empty() and _visit_lines[0] == Visits.BLOCK_LINES[3]:
		if visits.teach_block():
			woody_changed.emit()
		$Dialogue.hide()
		$RecipePopup.present(visits.inventory.progression.recipes[Visits.BLOCK])
		return
	if talking_to_woody or visits.step == Visits.Step.TALK:
		var mood: int = _reply_mood if _reply_mood >= 0 else WOODY_MOODS.get(_visit_lines[0], WoodyMood.NEUTRAL)
		$Dialogue/Portrait.texture = woody_portrait(mood)
	elif not _planning_gift and _guest_speaker == Sundeok.SPEAKER:
		var mood := _reply_mood if _reply_mood >= 0 else Sundeok.mood_for(_visit_lines[0])
		$Dialogue/Portrait.texture = Portrait.face(Sundeok.PORTRAIT, mood)
	elif not _planning_gift and _guest_speaker in [Couple.EUNJU, Couple.SEONGHO]:
		$Dialogue/Portrait.speaking_left = _guest_speaker == Couple.SEONGHO
		couple_line.emit(_guest_speaker == Couple.SEONGHO)
		var face := Couple.portrait_for(_visit_lines[0], _guest_speaker)
		# 단독 초상화와 두 사람의 표정이 바뀌면 본문과 선택지의 시작점도 맞춘다.
		fit_dialogue = fit_dialogue or $Dialogue/Portrait.texture.get_size() != face.get_size()
		$Dialogue/Portrait.texture = face
	elif not _guest_done.is_valid():
		$Dialogue/Portrait.texture = Portrait.face(HEADMAN, _reply_mood if _reply_mood >= 0 else _headman_mood())
		var body = $Interior.host if $Interior.visible else _headman.get_node("Art/Body")
		if phase != Phase.DONE:
			body.start_talking(_farmer)
		else:
			body.start_front_talking()
	if fit_dialogue:
		_fit_dialogue()
	$Dialogue.show()
	var entering := phase == Phase.NAME
	var asking := _has_three_replies()
	var offer := _has_quest_offer()
	var topic := _reply_event()
	var replying := not topic.is_empty()
	%NameRow.visible = entering
	%Next.visible = not entering and not asking and not _gift_question
	%Reasons.visible = phase == Phase.REASON
	%Impressions.visible = phase == Phase.IMPRESSION
	%DinnerReplies.visible = _dinner_question and asking
	%TentReplies.visible = _tent_question
	%ShopReplies.visible = _shop_question
	%SkipOffer.visible = offer and _visit_lines.size() > 1
	%GiftReplies.visible = _gift_question
	%OfferReplies.visible = replying
	%Next.focus_mode = Control.FOCUS_ALL if offer else Control.FOCUS_NONE
	$Dialogue/Page/Rule.visible = not entering
	var rule_top := -94 if asking else -40
	if _gift_question:
		rule_top = -66
	$Dialogue/Page/Rule.offset_top = rule_top
	$Dialogue/Page/Rule.offset_bottom = rule_top + 2
	_present_speech()
	if _gift_question:
		%ThankHosts.grab_focus()
		# 선택지를 처음 열 때 자동 포커스만으로 기대 표정이 되지 않게 한다.
		_gift_expression(FarmerMood.THOUGHT)
	elif _shop_question:
		%Regular.grab_focus()
	elif _tent_question:
		%Kind.grab_focus()
	elif %DinnerReplies.visible:
		%JoinDinner.grab_focus()
	elif phase == Phase.REASON:
		%OwnFarm.grab_focus()
	elif phase == Phase.IMPRESSION:
		%Eager.grab_focus()
	elif entering:
		_update_confirm(name_field.text)
		name_field.grab_focus()
		name_field.edit()
	elif replying:
		var buttons := [%AcceptOffer, %CautiousOffer, %DeclineOffer]
		for index in buttons.size():
			buttons[index].text = tr(REPLIES[topic][index][1])
		%AcceptOffer.grab_focus()
	else:
		var last_line := phase == Phase.GOODBYE or (_visit_lines.size() == 1 and not _guest_continues)
		%Next.text = tr("닫기") if last_line else tr("다음")

func _stop_headman_motion_when_closed() -> void:
	if $Dialogue.is_visible_in_tree():
		return
	$Interior.host.stop_talking()
	$Interior.host.stand()
	if is_instance_valid(_headman):
		_headman.get_node("Art/Body").stop_talking()

func _present_speech() -> void:
	if phase < Phase.NAME and _visit_lines.is_empty():
		return
	if _guest_done.is_valid():
		$Dialogue/Nameplate/Speaker.text = tr(_guest_speaker)
	$Dialogue/Gift.visible = _guest_gift != null
	if _guest_gift != null:
		%GiftIcon.texture = _guest_gift.icon
		%GiftCaption.text = tr(_guest_gift.display_name) + " · " + tr("수령 대기") if _gift_waiting > 0 else tr("%s %d개 획득") % [tr(_guest_gift.display_name), _gift_count]
	var speech: RichTextLabel = $Dialogue/Speech
	if _has_three_replies():
		speech.offset_bottom = %Reasons.position.y - 12
	elif _gift_question:
		speech.offset_bottom = %GiftReplies.position.y - 10
	elif phase == Phase.NAME:
		speech.offset_bottom = %NameRow.position.y - 6
	else:
		speech.offset_bottom = $Dialogue.size.y - 56 if phase != Phase.DONE else 92
	speech.clear()
	speech.add_theme_font_override("normal_font", speech.get_theme_font("font", "PageTitle"))
	speech.add_theme_font_size_override("normal_font_size", speech.get_theme_font_size("font_size", "PageTitle"))
	name_field.add_theme_font_size_override("font_size", speech.get_theme_font_size("font_size", "PageTitle"))
	var line: String
	if not _visit_lines.is_empty():
		line = tr(_visit_lines[0])
	else:
		line = tr(LINES[phase])
	# 긴 이름과 조사가 한 줄보다 길면 원래 이름은 저장하고 인사에서만 호칭을 생략한다.
	if phase == Phase.COMPLIMENT and _visit_lines.is_empty():
		var font := speech.get_theme_font("normal_font")
		var size := speech.get_theme_font_size("normal_font_size")
		if font.get_string_size(player_name, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > $Dialogue.size.x - speech.offset_left - 80:
			line = tr("좋은 이름이구먼.")
	var shown := line
	if line.contains("%s"):
		var segments := line.split("%s", true, 1)
		var name_in_dialogue := tr("농부") if player_name.length() > 8 and not _visit_lines.is_empty() else player_name
		shown = segments[0] + name_in_dialogue + segments[1]
		speech.add_text(segments[0])
		speech.push_color(Color("#395529"))
		speech.add_text(name_in_dialogue)
		speech.pop()
		speech.add_text(segments[1])
	else:
		speech.add_text(line)
	_wrap_speech(shown)

# 언어별 규칙으로 줄을 나누고, 줄 수를 유지하는 가장 좁은 폭으로 줄 길이를 고르게 맞춘다.
func _wrap_speech(text: String) -> void:
	var speech: RichTextLabel = $Dialogue/Speech
	speech.language = DialogueWrap.language()
	var margin := 24.0
	var room: float = $Dialogue.size.x - speech.offset_left - margin
	var frame := speech.get_theme_stylebox("normal").get_minimum_size().x + 2
	var width := DialogueWrap.balanced_width(text, speech.get_theme_font("normal_font"), speech.get_theme_font_size("normal_font_size"), room - frame)
	speech.offset_right = -margin - maxf(0, room - width - frame)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and $Dialogue.visible:
		_present_speech.call_deferred()

func _update_confirm(value: String) -> void:
	%Confirm.disabled = value.strip_edges().is_empty()

func _confirm_name(value: String) -> void:
	if phase != Phase.NAME or value.strip_edges().is_empty():
		return
	player_name = value.strip_edges()
	name_field.release_focus()
	phase = Phase.COMPLIMENT
	_show_line()
	intro_answered.emit()

func _choose_reason(reply: Phase) -> void:
	if phase != Phase.REASON:
		return
	var answers := {Phase.CITY_LIFE: "city_life", Phase.OWN_FARM: "own_farm", Phase.EASY_LIFE: "easy_life"}
	phase = reply
	choice_made.emit("arrival_reason", answers[reply])
	_show_line()
	intro_answered.emit()

func _choose_impression(reply: Phase, answer: String) -> void:
	if phase != Phase.IMPRESSION:
		return
	phase = reply
	choice_made.emit("farm_impression", answer)
	_show_line()
	intro_answered.emit()

func _has_quest_offer() -> bool:
	return _offering_kimjang

func _skip_visit_dialogue() -> void:
	if not %SkipOffer.is_visible_in_tree():
		return
	var last_line := _visit_lines[-1]
	_visit_lines = PackedStringArray([last_line])
	_show_line()

func _answer_offer(index: int) -> void:
	var topic := _reply_event()
	if topic.is_empty() or not %OfferReplies.is_visible_in_tree():
		return
	var reply: Array = REPLIES[topic][index]
	var answer: String = reply[0]
	if topic == _poppy_question:
		_poppy_question = ""
		topic = "poppy"
	elif topic == "kimjang":
		_offering_kimjang = false
		if answer != "decline":
			kimjang = Kimjang.ACTIVE
	else:
		visits.pending_reply = ""
	_visit_lines = PackedStringArray([reply[2]])
	_reply_mood = reply[3]
	if topic == "house_offer":
		_visit_lines.append("마음이 정해지면 목공소에 와. 내가 없어도 탁자에 도면을 펼쳐 둘게.")
	elif topic == "house_done":
		_visit_lines.append("살다가 불편한 거 있으면 말해. ……가끔 들를게.")
	choice_made.emit(topic, answer)
	if topic == "kimjang" and kimjang == Kimjang.ACTIVE:
		kimjang_changed.emit()
	_show_line()

func _input(event: InputEvent) -> void:
	if $RecipePopup.visible:
		$RecipePopup.handle_input(event)
		return
	# 글자·커서·한글 조합 확정은 LineEdit의 GUI 입력 경로에서 처리한다.
	if phase == Phase.NAME:
		return
	# 선택 중에는 버튼이 방향키와 확인 입력을 직접 받는다.
	if _gift_question or _has_three_replies() or %OfferReplies.is_visible_in_tree():
		if event.is_echo():
			get_viewport().set_input_as_handled()
		return
	if phase == Phase.GUIDE:
		for action in Player.MOVE_ACTIONS:
			if event.is_action(action):
				return
		get_viewport().set_input_as_handled()
		return
	if phase == Phase.LOOK:
		get_viewport().set_input_as_handled()
		return
	# 대화 버튼의 마우스 입력과 키보드 포커스 이동은 GUI에 맡긴다.
	var mouse := event as InputEventMouse
	if mouse and $RoomRequestCorner/ActiveRequest.covers_pointer(mouse):
		return
	for button: Button in [%Next, %SkipOffer]:
		if not button.is_visible_in_tree():
			continue
		if mouse and button.get_global_rect().has_point(mouse.position):
			return
		if button.has_focus() and event.is_action("ui_accept"):
			return
	if _has_quest_offer() and (event.is_action("ui_focus_next") or event.is_action("ui_focus_prev")):
		return
	get_viewport().set_input_as_handled()
	if phase == Phase.APPROACH or event.is_echo():
		return
	if $Interior.visible and not $Dialogue.visible:
		$Interior.interact(event)
		return
	var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	if not click and not event.is_action_pressed("ui_accept") and not event.is_action_pressed("use_tool"):
		return
	_advance()

func _advance() -> void:
	if not _reply_event().is_empty():
		return
	if not _visit_lines.is_empty():
		_reply_mood = -1
		_visit_lines.remove_at(0)
		if not _visit_lines.is_empty():
			if not _guest_other_speaker.is_empty():
				var previous := _guest_speaker
				_guest_speaker = _guest_other_speaker
				_guest_other_speaker = previous
			_show_line()
			return
		if _guest_done.is_valid():
			var done := _guest_done
			_guest_done = Callable()
			_guest_continues = false
			_guest_gift = null
			_guest_speaker = ""
			_guest_other_speaker = ""
			$Dialogue.hide()
			$Dialogue/Portrait.texture = _headman_portrait
			$Dialogue/Nameplate/Speaker.text = "이장님"
			_close_visit()
			done.call()
			return
		if talking_to_woody:
			_end_woody_talk()
			return
		_finish_visit_dialogue()
		return
	match phase:
		Phase.ARRIVAL:
			phase = Phase.NAME
		Phase.COMPLIMENT:
			phase = Phase.REASON
		Phase.OWN_FARM:
			phase = Phase.OWN_FARM_REPLY
		Phase.CITY_LIFE:
			phase = Phase.CITY_REPLY
		Phase.EASY_LIFE:
			phase = Phase.EASY_REPLY
		Phase.OWN_FARM_REPLY, Phase.CITY_REPLY, Phase.EASY_REPLY, Phase.FRESH_START:
			phase = Phase.CHAT if _at_hall else Phase.FARM
		Phase.CHAT:
			phase = Phase.FOLLOW
		Phase.FOLLOW:
			_start_guide()
			intro_answered.emit()
			return
		Phase.FARM:
			phase = Phase.UNTENDED
		Phase.UNTENDED:
			phase = Phase.LOOK
			look_time = 0.0
			$Dialogue.hide()
			return
		Phase.SOIL:
			phase = Phase.IMPRESSION
		Phase.EAGER:
			phase = Phase.EAGER_REPLY
		Phase.UNSURE:
			phase = Phase.UNSURE_REPLY
		Phase.UNTIDY:
			phase = Phase.UNTIDY_REPLY
		Phase.EAGER_REPLY, Phase.UNSURE_REPLY, Phase.UNTIDY_REPLY:
			phase = Phase.REMEMBER
		Phase.REMEMBER:
			phase = Phase.PRESENT
		Phase.PRESENT:
			phase = Phase.HOE_GIFT
		Phase.HOE_GIFT:
			phase = Phase.SEED_GIFT
		Phase.SEED_GIFT:
			# 이전 인사에서는 제작대를 씨앗보다 먼저 받았다.
			phase = Phase.FIRST_CROP if _farmer.inventory.quantity("workbench") else Phase.WORKBENCH_GIFT
		Phase.WORKBENCH_GIFT:
			phase = Phase.FIRST_CROP if _farmer.inventory.quantity("spinach_seed") else Phase.SEED_GIFT
		Phase.FIRST_CROP:
			phase = Phase.LEAVE
		Phase.LEAVE:
			phase = Phase.GOODBYE
		Phase.GOODBYE:
			_finish_intro()
			return
		_:
			return
	if phase in INTRO_GIFTS:
		gift_received.emit(INTRO_GIFTS[phase])
	_show_line()
	if phase in INTRO_GIFTS:
		intro_answered.emit()

func _finish_intro() -> void:
	phase = Phase.DONE
	set_process_input(false)
	set_process(false)
	hide()
	finished.emit()

func _finish_visit_dialogue() -> void:
	$Dialogue.hide()
	if $Interior.visible:
		$RoomRequestCorner.show()
		$Interior.explore()
		return
	_close_visit()
	visit_finished.emit()

func leave_house() -> void:
	$Interior.hide()
	_close_visit()

func _close_visit() -> void:
	hide()
	set_process_input(false)
	set_process(false)

## 우디에게 지금 들을 이야기가 있는지. 필드에서 우디 머리 위 느낌표로 알린다.
func woody_has_news(inventory: RefCounted) -> bool:
	if not has_woody or phase != Phase.DONE or player_name.is_empty():
		return false
	if met_at_tent:
		return not visits.pending_reply.is_empty() or visits.block_ready(inventory)
	match woody:
		Woody.NONE: return false
		Woody.INTRODUCED: return false
		Woody.MET: return has_hatchet(inventory) or has_chopped(inventory)
		Woody.AXE: return has_chopped(inventory)
	return false

static func has_hatchet(inventory: RefCounted) -> bool:
	return ShopOrder.CHOPPING_TOOLS.any(func(id: String) -> bool: return inventory.quantity(id) > 0) \
		or inventory.progression.history.count("craft", "axe") > 0

static func has_chopped(inventory: RefCounted) -> bool:
	return inventory.progression.history.count("chop") > 0

static func woody_portrait(mood: WoodyMood) -> AtlasTexture:
	return Portrait.face(WOODY_PORTRAITS, mood)

## 텐트 설치 후에는 장작 이야기와 일상 대화만 진행한다. 예전 농장은 기존 목공 안내를 이어 간다.
func talk_to_woody(inventory: RefCounted) -> void:
	talking_to_woody = true
	_visit_inventory = inventory
	$Dialogue/Nameplate/Speaker.text = "우디"
	var before := woody
	if not visits.pending_reply.is_empty():
		_visit_lines = PackedStringArray([visits.reply_prompt()])
	elif met_at_tent and visits.block_ready(inventory):
		_visit_lines = PackedStringArray(Visits.BLOCK_LINES)
		woody = Woody.WOOD
	else:
		_woody_visit(inventory)
	show()
	set_process_input(true)
	set_process(true)
	_fit_dialogue()
	_show_line()
	if woody != before:
		woody_changed.emit()

func _woody_visit(inventory: RefCounted) -> void:
	if not met_at_tent and woody < Woody.WOOD:
		_woodcutting_advice(inventory)
		return
	var daily: String = life.talk("woody", farm_grid.woody_indoors, farm_grid.raining) if life != null else ""
	if not daily.is_empty():
		_visit_lines.append(daily)
		return
	var lines := WOODY_DAILY_LINES.duplicate()
	lines.erase(_last_woody_line)
	_last_woody_line = lines.pick_random()
	_visit_lines.append(_last_woody_line)

func _woodcutting_advice(inventory: RefCounted) -> void:
	var meeting := woody < Woody.MET
	if meeting:
		_visit_lines.append(WOODY_HELLO)
	if has_chopped(inventory):
		_visit_lines.append(WOODY_FIRST_CHOP if meeting else WOODY_PRAISE)
		woody = Woody.WOOD
	elif has_hatchet(inventory):
		if woody < Woody.AXE:
			_visit_lines.append(WOODY_AXE_REACTION)
		_visit_lines.append(WOODY_HATCHET_HINT)
		woody = Woody.AXE
	else:
		var recipe: Resource = inventory.progression.recipes["recipe_axe"]
		_visit_lines.append(tr("손도끼엔 나뭇가지 %d개랑 돌멩이 %d개가 필요해. 풀밭에서 주워 와.") % [recipe.materials["twig"], recipe.materials["pebble"]])
		_visit_lines.append(tr("목조 제작대를 열고 ‘%s’에서 손도끼를 골라 만들어 봐.") % tr(preload("res://config/item_categories.gd").group(recipe.product)))
		if meeting:
			woody = Woody.MET

func _end_woody_talk() -> void:
	# 텐트가 없던 버전의 마을에서도 기존 목공 대화로 받침대를 배운다.
	if not met_at_tent and woody >= Woody.MET:
		_visit_inventory.progression.learn_recipe(Visits.BLOCK)
	talking_to_woody = false
	$Dialogue.hide()
	$Dialogue/Portrait.texture = _headman_portrait
	$Dialogue/Nameplate/Speaker.text = "이장님"
	_close_visit()
	woody_visit_finished.emit()
