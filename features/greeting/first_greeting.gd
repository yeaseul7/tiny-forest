extends CanvasLayer

signal finished
signal name_confirmed
signal visit_finished
signal shop_page_changed
signal shop_gift_given(icon: Texture2D, amount: int, waiting: bool)
signal shop_visit_finished
signal feast_changed
signal kimjang_changed
signal lesson_changed
signal recipe_revealed
signal woody_changed
signal woody_visit_finished

# 저장에 진행 중인 단계만 기록한다. 이 필드가 없는 기존 농장은 인사를 마친 상태다.
enum Phase { DONE, APPROACH, ARRIVAL, WELCOME, NAME, COMPLIMENT, HOUSE, HOUSE_STATE, VILLAGE, GIFT, ASK_WORKBENCH }
enum Feast { NOT_OFFERED, ACTIVE, DELIVERED }
# 농사 Lv.3에 이장님이 김장 쪽파를 부탁한다. 다시 자라는 작물을 거둬 전달하면 농사 Lv.4에 도달한다.
enum Kimjang { NOT_OFFERED, ACTIVE, DELIVERED }
enum ShopIntro { NOT_STARTED, EXPECTED, HELLO, MARKET, OFFER, SHORTAGE, REQUEST, DONE }
# 시금치를 기다리는 동안 이장님이 목수 우디를 소개한다. 우디는 손도끼 제작 → 작은 나무 베기 → 목재 쓰임새 순으로 요령을 알려 준다.
# NONE: 소개 전, INTRODUCED: 소개를 들음, MET: 손도끼를 권함, AXE: 베는 요령을 들음, WOOD: 목재 쓰임새까지 들음.
enum Woody { NONE, INTRODUCED, MET, AXE, WOOD }
const WOODY_PORTRAIT := preload("res://assets/portraits/woody.png")
const WOODY_INTRO_LINES := [
	"이제 농장 생활에 조금씩 익숙해지는 모양이구먼. 농사를 짓다 보면 이것저것 필요한 물건이 많아질 걸세.",
	"참, 우리 마을에 나무를 다루는 솜씨가 좋은 젊은 친구가 있다네. 이름은 우디라고 하지.",
	"마을 목공소가 그 친구 집이라네. 통나무를 쌓아 둔 집이니 금방 알아볼 걸세.",
	"농장을 가꾸는 데 여러모로 도움이 될 테니 한번 만나 보게나.",
]
# 우디: 털털하고 친근한 젊은 목수. 반말 해체로 짧게 말한다.
const WOODY_MEET_LINES := [
	"응? 네가 새로 이사 왔다는 사람이구나. 이장님한테 얘기 들었어.",
	"난 우디야. 마을에서 목공 일을 하고 있어.",
	"농장은 좀 어때? 아직 필요한 게 많지?",
]
const WOODY_HATCHET_LINES := [
	"큰 나무는 지금 도끼로 베기엔 조금 힘들거든.",
	"그리고 나무는 필요한 만큼만 베어. 다시 자라는 데는 시간이 걸리니까.",
]
const WOODY_REPAIR_LINES := [
	"이 목재 네가 구한 거라며? 잘됐네. 이 정도면 튼튼하게 고칠 수 있겠어.",
	"됐다. 이제 한동안은 문제없을 거야.",
	"네가 벤 나무가 이렇게 쓰이는 거야. 나중에는 네 농장에 필요한 것도 같이 만들어 보자.",
]
const SeedShop := preload("res://features/shop/seed_shop.gd")
const ShopOrder := preload("res://features/greeting/shop_order.gd")
const Seasons := preload("res://config/season_catalog.gd")
const DialogueWrap := preload("res://features/ui/dialogue_wrap.gd")
# 상점 주인: 밝고 붙임성이 좋지만 장사에 진심이다. 농사는 잘 몰라 농부에게 묻는다.
const SHOP_LINES := [
	"실례합니다! 혹시 여기가 %s님 농장인가요? 이장님이 새 농부님 솜씨가 좋다고 어찌나 자랑하시던지요!",
	"작은 가게를 운영하고 있어요. 앞으로 자주 뵙겠네요!",
	"첫인사 선물로 %s 씨앗 %d개를 챙겨 왔어요. %s에 심기 딱 좋답니다!",
	"참! 온 김에 부탁 하나만 드려도 될까요? 아침에 %s 주문이 들어왔는데 재고가 모자라거든요.",
	"수확하시면 %s만 가게로 가져다주세요. 첫 거래니까 값은 섭섭하지 않게 쳐 드릴게요!",
]
# 호미 사용감은 가게에서 듣는다. 농장에서는 작업대 사고만 털어놓고 목재를 부탁한다.
const WOOD_LINES := [
	"%s님! 크, 큰일 났어요! 가게에서부터 한달음에 달려왔지 뭐예요.",
	"그런데 이번엔 조금 민망한 부탁이 있어서요…",
	"가게 작업대에 물건을 너무 많이 올려놨나 봐요. 어제 다리 하나가 우지끈 부러졌지 뭐예요.",
	"혹시 목재 다섯 개만 구해 주실 수 있을까요? 나무는 손도끼로 베면 돼요.",
	"다음부터는 물건을 조금씩만 올려놓으려고요. 하하…",
]
# 대화 도중 저장해도 읽던 대사와 실제 습득 시점이 일치하도록 순서대로 보관한다.
# 저장 값은 기존 번호를 유지하고, 새 단계(INVITED·PAST·TEA·CATCH_UP·HINT)는 뒤에 붙인다. 진행 순서는 LESSON_ORDER가 정한다.
# INVITED: 시금치를 건넨 뒤 '이장님의 농사 비법'을 듣기 전. VINE에서 제작법을 배운다.
enum Lesson { NONE, SOIL, OFFER, VINE, BENCH, ASSIGNED, COMPLETE, INVITED, PAST, TEA, CATCH_UP, HINT }
const LESSON_ORDER: Array[Lesson] = [Lesson.TEA, Lesson.CATCH_UP, Lesson.SOIL, Lesson.PAST, Lesson.OFFER, Lesson.VINE, Lesson.HINT, Lesson.BENCH]
# 이장님: 느긋하고 정이 많으며 소소한 농사 경험을 이야기한다.
const LESSON_LINES := [
	"오, %s 왔구먼! 마침 차를 한잔하려던 참일세.",
	"지난번 시금치 말일세, 어찌나 달던지 한 끼에 다 먹어 버렸지 뭔가. 허허.",
	"그건 그렇고, 자네 밭에 잡초가 나면 어떻게 하나?",
	"귀찮다고 버리지는 말게. 농사에는 쓸모없는 게 생각보다 많지 않거든.",
	"내 젊을 적에 자주 쓰던 방법인데, 자네에게도 알려주겠네.",
	"잡초 한 포기와 덩굴 한 줄기면 제작대에서 비료를 만들 수 있다네.",
	"밭에 잡초가 없으면 상점에서 구해도 되고. 급할 건 없으니 한번 만들어 보게나.",
	"잡초도 자네 밭에 보탬이 되는 날이 오는구먼. 허허!",
]
# 상점 첫 주문을 납품하면 이장님이 밭으로 찾아와 호미로 거두는 법을 알려 준다.
const HOE_OFFER_LINES := [
	"%s, 상점 주인 부탁을 잘 들어줬다며? 마을에 칭찬이 자자하구먼.",
	"그런데 자네, 아직 손으로만 거두고 있지 않나?",
	"호미로 흙을 살살 긁어 주면 뿌리째 쉽게 빠진다네. 품도 절반이면 되고.",
]
const HOE_CRAFT_HINT := "호미는 나뭇가지 두 개와 돌멩이 하나면 제작대에서 만들 수 있지."
const HOE_REQUEST_LINE := "호미로 거둔 작물을 아무거나 가져다주겠나? 내가 솜씨를 한번 봐 줌세."
const HOE_REMINDER := "호미로 거둔 작물은 챙겼나? 무엇이든 괜찮다네."
const HOE_THANKS_LINES := [
	"허허, 흙이 깔끔하게 털려 있구먼. 호미질이 제법일세.",
	"이제 수확이 한결 빨라질 걸세.",
]
const FERTILIZER_REMINDER := "비료는 만들어 보았나? 잡초 한 포기, 덩굴 한 줄기면 된다네. 천천히 하게."
# 의뢰가 없을 때 이장님은 아직 이야기하지 않은 최근 성과에 한 번씩 반응한다. 앞에 있을수록 먼저 말한다.
const REMARK_LINES := {
	"fertilizer": "오, 벌써 만들어 보았다고? 허허, 자네도 이제 제법 농부 티가 나는구먼!",
	"farming_level": "자네 밭이 날로 좋아지는구먼. 지나가다 보면 내 다 보인다네.",
	"rare_harvest": "실한 놈을 거뒀다면서? 비료 덕을 봤나 보구먼. 허허.",
	"shop_order": "상점 주인이 자네 작물 칭찬을 어찌나 하던지. 내 어깨가 다 으쓱하더군.",
	"shop_repair": "상점 작업대를 고쳐 줬다며? 마을에 일손이 하나 늘었구먼.",
	"farm_expanded": "밭을 넓혔구먼. 너무 무리하지는 말게나.",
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
		"가을에는 바구니가 아무리 많아도 모자란다네.",
		"해가 많이 짧아졌구먼. 해 지기 전에 밭을 한 번 더 둘러보게나.",
	],
	"winter": [
		"이런 날에는 따뜻한 차 한잔이 제일이지.",
		"땅도 겨울에는 쉬어야 봄에 힘을 쓴다네. 자네도 좀 쉬어 가게.",
	],
}
const FEAST_THANKS_LINES := [
	"허허, 아주 싱싱한 시금치구먼!",
	"덕분에 오늘 저녁은 맛있게 먹겠어.",
	"약속한 시금치 값일세.",
	# 씨앗 다섯 개 중 남은 두 포기는 첫 판매로 이어지게 안내한다.
	"남은 시금치는 상점에 내다 팔아 보게나. 쏠쏠한 용돈이 될 걸세.",
	"앞으로 자네 농장에서 어떤 작물이 자랄지 기대되는군.",
	"참, 농사에 도움이 될 만한 이야기가 있다네. 시간 날 때 다시 찾아오게나.",
]
const FERTILIZER_RECIPE := "recipe_fertilizer"
const FERTILIZER_MISSION := "farming_make_fertilizer"
# 시금치를 전달한 뒤 다시 찾아가 비료 제작법을 배우는 의뢰. 제작법을 배우는 순간 완료한다.
const VISIT_MISSION := "farming_visit_headman"
const VISITED_LESSONS: Array[Lesson] = [Lesson.VINE, Lesson.HINT, Lesson.BENCH, Lesson.ASSIGNED, Lesson.COMPLETE]
const FarmGrid := preload("res://features/farm/farm_grid.gd")
const RequestRewards := preload("res://config/request_rewards.gd")
const FEAST_CROP := preload("res://config/crops/spinach.tres")
const FEAST_MISSION := "farming_deliver_lettuce"
const KIMJANG_CROP := preload("res://config/crops/scallion.tres")
const KIMJANG_QUANTITY := 6
const KIMJANG_LEVEL := 3
const KIMJANG_MISSION := "farming_deliver_scallion"
const KIMJANG_REWARD := "headman_deliver_scallion"
const LINES := [
	"오, 자네가 새로 온다는 주민인가?",
	"어서 오게. 나는 이 마을의 이장일세.",
	"자네 이름은 어떻게 되나?",
	"%s라… 앞으로 잘 부탁하네!",
	"여기 작은 집과 밭은 한동안 비어 있었다네.",
	"조금 낡긴 했지만, 지내기에는 괜찮을 걸세.",
	"필요한 물건은 마을 상점에서 구할 수 있고, 숲에서도 쓸 만한 재료를 찾을 수 있지.",
	"참, 쓰지 않는 제작대가 하나 있는데 자네에게 주겠네.",
	"마음에 드는 곳에 놓고 천천히 시작해 보게나.",
]

@export var workbench_difficulty: RequestRewards.Difficulty = RequestRewards.Difficulty.EASY
@export_range(1, 9999) var feast_delivery_reward := 30
@export var kimjang_difficulty: RequestRewards.Difficulty = RequestRewards.Difficulty.HARD

static var feast_quantity: int = preload("res://config/progression/farming.tres").mission_goal(FEAST_MISSION)

var player_name := ""
var actors_focus := Vector2.ZERO
@onready var name_field: LineEdit = %PlayerName

var phase := Phase.DONE
var feast := Feast.NOT_OFFERED
var kimjang := Kimjang.NOT_OFFERED
var shop_intro := ShopIntro.NOT_STARTED
var shop_order := ShopOrder.new()
var _shop_inventory: RefCounted
var _shop_grid: RefCounted
var _last_idle_line := ""
var _notice_effect: Tween
var talking_to_shopkeeper := false
var _wood_line := -1
var lesson := Lesson.NONE
var _progression: RefCounted
var has_house := true
var _headman: Node2D
var _visitor: Node
var _window_size := Vector2i.ZERO
var _visit_lines := PackedStringArray()
var _offering_feast := false
var _offering_kimjang := false
var _offering_hoe := false
var _visit_inventory: RefCounted
var woody := Woody.NONE
var has_woody := false
var woody_repair_remarked := false
var talking_to_woody := false
var _introducing_woody := false
var _offering_hatchet := false
# 이장님이 이미 이야기한 성과. 농사 레벨은 "farming_level_2"처럼 레벨마다 따로 기록한다.
var headman_remarks: Array[String] = []
@onready var _headman_portrait: Texture2D = $Dialogue/Portrait.texture

func _ready() -> void:
	set_process(false)
	set_process_input(false)
	name_field.text_changed.connect(_update_confirm)
	name_field.text_submitted.connect(_confirm_name)
	%Confirm.pressed.connect(func(): _confirm_name(name_field.text))
	%Next.pressed.connect(_advance)

static func meeting_foot(grid: RefCounted) -> Vector2:
	return grid.cell_center(grid.boundary.gate_cell()) + Vector2(0.22, 0.19) * grid.tile_size

static func headman_foot(grid: RefCounted) -> Vector2:
	var offset := Vector2(-1.125, 0.4 if grid.boundary.east_gate else 0.0)
	return meeting_foot(grid) + offset * grid.tile_size

func begin(player: Node2D, headman: Node2D, from_phase: Phase, journey := {}) -> void:
	phase = from_phase
	_headman = headman
	_visitor = headman.get_node("Visit")
	player.position = meeting_foot(player.grid)
	player.facing = Vector2i.LEFT
	player.greeting_open = true
	player.refresh_visual()
	show()
	set_process_input(true)
	set_process(true)
	_fit_dialogue()
	if phase == Phase.APPROACH:
		_visitor.come_to_farm()
		_visitor.restore_journey(journey)
	else:
		_visitor.wait_at_field(headman_foot(player.grid))
		_show_line()

func has_pending_workbench_request(inventory: RefCounted) -> bool:
	return phase == Phase.DONE and not player_name.is_empty() \
		and feast == Feast.NOT_OFFERED and not is_request_ready(inventory)

# 제작대를 놓았지만 아직 이장님께 알리지 않은 상태. 잔치 부탁을 듣기 전 마지막 할 일로 표시한다.
func awaiting_workbench_report(inventory: RefCounted) -> bool:
	return phase == Phase.DONE and not player_name.is_empty() \
		and feast == Feast.NOT_OFFERED and can_report_request(inventory)

func is_request_ready(inventory: RefCounted) -> bool:
	return can_report_request(inventory) or (feast == Feast.DELIVERED and (_teaching() or lesson == Lesson.INVITED)) or can_offer_kimjang(inventory) \
		or shop_order.can_offer_hoe_lesson(inventory)

# 비료 의뢰까지 마친 농사 Lv.3 농부에게만 김장 부탁을 꺼낸다.
func can_offer_kimjang(inventory: RefCounted) -> bool:
	return kimjang == Kimjang.NOT_OFFERED and lesson == Lesson.COMPLETE and inventory.progression.level("farming") >= KIMJANG_LEVEL

func can_report_request(inventory: RefCounted) -> bool:
	match feast:
		Feast.NOT_OFFERED: return inventory.progression.history.count("place", FarmGrid.BENCH_ITEM) > 0
		Feast.ACTIVE: return not inventory.harvest_for_delivery(FEAST_CROP.id, feast_quantity).is_empty()
	if shop_order.can_deliver_hoe_crop(inventory):
		return true
	return kimjang == Kimjang.ACTIVE and not inventory.harvest_for_delivery(KIMJANG_CROP.id, KIMJANG_QUANTITY).is_empty()

func request_reward_amounts() -> Dictionary[String, int]:
	return {
		"headman_workbench": RequestRewards.PAYOUT[workbench_difficulty],
		RequestRewards.FEAST_DELIVERY: feast_delivery_reward,
		KIMJANG_REWARD: RequestRewards.PAYOUT[kimjang_difficulty],
	}

func growth_goal_states(inventory: RefCounted) -> Dictionary[String, int]:
	var states: Dictionary[String, int] = {}
	var installed: bool = inventory.progression.history.count("place", FarmGrid.BENCH_ITEM) > 0
	if (phase == Phase.DONE and not player_name.is_empty()) or installed or feast != Feast.NOT_OFFERED:
		states["farming_place_workbench"] = int(installed or feast != Feast.NOT_OFFERED)
	if feast != Feast.NOT_OFFERED:
		states[FEAST_MISSION] = feast_quantity if feast == Feast.DELIVERED else 0
	if lesson != Lesson.NONE:
		states[VISIT_MISSION] = int(lesson in VISITED_LESSONS)
	if lesson in [Lesson.ASSIGNED, Lesson.COMPLETE]:
		states[FERTILIZER_MISSION] = int(lesson == Lesson.COMPLETE)
	var delivered: bool = inventory.paid_request_amount(ShopOrder.RECEIPT) > 0
	if shop_order.accepted or delivered:
		states[ShopOrder.RECEIPT] = int(delivered)
	if shop_order.hoe_harvests >= 0:
		states[ShopOrder.HOE_MISSION] = int(shop_order.hoe_delivered)
	if shop_order.wood == ShopOrder.Wood.ACCEPTED:
		states[ShopOrder.WOOD_MISSION] = int(shop_order.wood_delivered(inventory))
	if kimjang != Kimjang.NOT_OFFERED:
		states[KIMJANG_MISSION] = KIMJANG_QUANTITY if kimjang == Kimjang.DELIVERED else 0
	return states

## 받은 의뢰를 지금 해야 할 행동으로 풀어 쓴 성장 목표 문구.
func growth_goal_captions(inventory: RefCounted) -> Dictionary[String, String]:
	var captions: Dictionary[String, String] = {}
	if shop_order.hoe_lesson_open():
		if shop_order.hoe_harvests < ShopOrder.HOE_GOAL:
			captions[ShopOrder.HOE_MISSION] = tr("호미로 작물 수확하기 %d/%d") % [shop_order.hoe_harvests, ShopOrder.HOE_GOAL]
		else:
			captions[ShopOrder.HOE_MISSION] = hoe_delivery_task()
	if shop_order.wood_active(inventory):
		var wood := shop_order.wood_in_bag(inventory)
		if wood < ShopOrder.WOOD_GOAL:
			captions[ShopOrder.WOOD_MISSION] = tr("작업대 수리용 목재 모으기  %d/%d") % [wood, ShopOrder.WOOD_GOAL]
		else:
			captions[ShopOrder.WOOD_MISSION] = tr("상점 주인에게 목재 전달하기")
	return captions

# 이전 상추 의뢰에서 이미 지급한 보상도 같은 단계로 인정하도록 저장 키를 유지한다.
func earned_request_rewards(inventory: RefCounted) -> Dictionary[String, int]:
	if phase != Phase.DONE:
		return {}
	if feast == Feast.NOT_OFFERED and (player_name.is_empty() or not is_request_ready(inventory)):
		return {}
	var earned := request_reward_amounts()
	if feast != Feast.DELIVERED:
		earned.erase(RequestRewards.FEAST_DELIVERY)
	if kimjang != Kimjang.DELIVERED:
		earned.erase(KIMJANG_REWARD)
	return earned

## 호미 수업을 마무리할 때 할 일 문구. 이장님 댁이 없는 농장은 밭에서 건넨다.
func hoe_delivery_task() -> String:
	return tr("이장님 댁에 호미로 거둔 작물 전달") if has_house else tr("이장님께 호미로 거둔 작물 전달")

func visit(headman: Node2D, inventory: RefCounted, at_home := false) -> void:
	_headman = headman
	_visit_inventory = inventory
	_progression = inventory.progression
	$RoomRequestCorner.hide()
	var entering: bool = at_home and not $Interior.visible
	if at_home:
		$Interior.face_host()
	show()
	set_process_input(true)
	set_process(true)
	_fit_dialogue()
	if entering and can_report_request(inventory):
		$Dialogue.hide()
		return
	match feast:
		Feast.NOT_OFFERED:
			_offering_feast = is_request_ready(inventory)
			if _offering_feast:
				_visit_lines.append("오호, 제작대를 잘 놓았구먼!")
				_visit_lines.append("이제 이곳도 조금씩 농장다운 모습을 갖추겠군.")
				_visit_lines.append("마침 오늘 저녁에 시금치나물을 해 먹을까 생각 중이었다네.")
				_visit_lines.append("처음에 챙겨 준 시금치 씨앗이 다섯 개였지?")
				if has_house:
					_visit_lines.append("자네 밭에서 기른 시금치 세 포기만 우리 집으로 가져다주겠나?")
				else:
					_visit_lines.append("자네 밭에서 기른 시금치 세 포기만 가져다주겠나?")
				_visit_lines.append("물론, 정성껏 기른 작물이니 값은 제대로 쳐주겠네!")
				_introduce_woody()
			else:
				_visit_lines.append("제작대는 놓았나?\n밭 밖에 두 칸이 나란히 빈 자리를 골라 보게.")
		Feast.ACTIVE:
			if inventory.deliver_harvest(FEAST_CROP.id, feast_quantity, "headman"):
				feast = Feast.DELIVERED
				lesson = Lesson.INVITED
				_visit_lines.append_array(FEAST_THANKS_LINES)
				feast_changed.emit()
			else:
				_visit_lines.append("시금치는 다 거뒀나?\n자네 밭에서 세 포기만 거둬 오면 된다네.")
				_introduce_woody()
		Feast.DELIVERED:
			if lesson == Lesson.INVITED:
				# 다시 말을 걸면 차 한잔 권하는 인사로 농사 비법 이야기를 시작한다.
				lesson = Lesson.TEA
				lesson_changed.emit()
			elif _visit_hoe(inventory):
				if lesson == Lesson.ASSIGNED and not _offering_hoe:
					_visit_lines.append(FERTILIZER_REMINDER)
			elif lesson == Lesson.ASSIGNED:
				_visit_lines.append(FERTILIZER_REMINDER)
			elif not _teaching():
				_visit_kimjang(inventory)
	_show_line()

## 호미 수업을 권하거나, 호미로 거둔 작물을 받거나, 남은 할 일을 일러 준다. 이야기할 것이 없으면 false다.
func _visit_hoe(inventory: RefCounted) -> bool:
	if shop_order.can_offer_hoe_lesson(inventory):
		_visit_lines.append_array(HOE_OFFER_LINES)
		if inventory.quantity("hoe") == 0:
			_visit_lines.append(HOE_CRAFT_HINT)
		_visit_lines.append(HOE_REQUEST_LINE)
		_offering_hoe = true
		return true
	if not shop_order.hoe_lesson_open():
		return false
	if shop_order.deliver_hoe_crop(inventory):
		_visit_lines.append_array(HOE_THANKS_LINES)
	else:
		_visit_lines.append(HOE_REMINDER)
	return true

## 시금치가 자라는 동안 들를 곳으로 우디를 소개한다. 한 번만 이야기한다.
func _introduce_woody() -> void:
	if not has_woody or woody != Woody.NONE:
		return
	_visit_lines.append_array(WOODY_INTRO_LINES)
	_introducing_woody = true

func _visit_kimjang(inventory: RefCounted) -> void:
	match kimjang:
		Kimjang.NOT_OFFERED:
			_offering_kimjang = can_offer_kimjang(inventory)
			if not _offering_kimjang:
				_small_talk(inventory)
				return
			_visit_lines.append("자네 요즘 밭 솜씨가 제법이구먼.")
			_visit_lines.append("쪽파는 베어 내도 뿌리가 남아 다시 자란다네.\n한 번 심어 여러 번 거두는 게지.")
			if has_house:
				_visit_lines.append("김장 양념에 쓸 쪽파 여섯 단을 거둬 우리 집으로 가져다주겠나?")
			else:
				_visit_lines.append("김장 양념에 쓸 쪽파 여섯 단을 거둬 가져다주겠나?")
		Kimjang.ACTIVE:
			if inventory.deliver_harvest(KIMJANG_CROP.id, KIMJANG_QUANTITY, "headman"):
				kimjang = Kimjang.DELIVERED
				_visit_lines.append("이렇게 실한 쪽파라니, 올 김장은 든든하겠구먼!")
				_visit_lines.append("이제 미나리처럼 여러 번 거두는 작물도 키워 볼 만하겠어.\n상점 주인에게도 씨앗을 들여 달라고 일러 두겠네.")
				kimjang_changed.emit()
			else:
				_visit_lines.append("김장에 쓸 쪽파는 다 거뒀나?\n한 포기를 여러 번 베어 거두면 금방 모일 걸세.")
		Kimjang.DELIVERED:
			_small_talk(inventory)

## 아직 이야기하지 않은 성과가 있으면 하나만 꺼내고, 없으면 평소 이야기를 고른다.
func _small_talk(inventory: RefCounted) -> void:
	for id in achieved_remarks(inventory):
		if not headman_remarks.has(id):
			headman_remarks.append(id)
			_visit_lines.append(REMARK_LINES["farming_level" if id.begins_with("farming_level") else id])
			return
	var lines := idle_lines(_shop_grid.season_id if _shop_grid != null else "")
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
	if lesson == Lesson.COMPLETE:
		ids.append("fertilizer")
	if progress.level("farming") >= 2:
		ids.append("farming_level_%d" % progress.level("farming"))
	for key: String in progress.history.records:
		var parts := key.split("/")
		if parts[0] == "harvest" and parts.size() > 2 and inventory.catalog.has(parts[2]) and inventory.catalog[parts[2]].is_rare_produce:
			ids.append("rare_harvest")
			break
	if inventory.paid_request_amount(ShopOrder.RECEIPT) > 0:
		ids.append("shop_order")
	if shop_order.wood_delivered(inventory):
		ids.append("shop_repair")
	if progress.history.count("expand") > 0:
		ids.append("farm_expanded")
	return ids

func finish_house_transition() -> void:
	if $Interior.visible and not $Dialogue.visible:
		$Interior.explore()

func shopkeeper_visiting_farm() -> bool:
	return shop_intro in range(ShopIntro.EXPECTED, ShopIntro.DONE) or shop_order.wood == ShopOrder.Wood.EXPECTED

func greet_from_shop(inventory: RefCounted, grid: RefCounted) -> void:
	_shop_inventory = inventory
	_shop_grid = grid
	talking_to_shopkeeper = true
	if shop_intro == ShopIntro.EXPECTED:
		shop_intro = ShopIntro.HELLO
	elif shop_order.wood == ShopOrder.Wood.EXPECTED:
		_wood_line = 0
	$Dialogue/Portrait.texture = SeedShop.portrait_for(SeedShop.Mood.HAPPY)
	$Dialogue/Nameplate/Speaker.text = "상점 주인"
	show()
	set_process_input(true)
	set_process(true)
	_fit_dialogue()
	_show_line()
	shop_page_changed.emit()

func _process(_delta: float) -> void:
	if _window_size != get_window().size:
		_fit_dialogue()

func visitor_arrived(place: int) -> void:
	if phase == Phase.APPROACH and place == _visitor.Place.FARM:
		phase = Phase.ARRIVAL
		_show_line()

func _fit_dialogue() -> void:
	_window_size = get_window().size
	var screen := get_viewport().get_visible_rect().intersection(get_viewport().get_final_transform().affine_inverse() * Rect2(Vector2.ZERO, _window_size))
	if $Interior.visible:
		$Interior.fit(screen)
	var compact := screen.size.x < 560
	var inset := Vector2(8, 8) if compact else Vector2(18, 15)
	var panel: Control = $Dialogue
	panel.size = Vector2(screen.size.x - inset.x * 2, 155 if compact else 148)
	if talking_to_shopkeeper and compact:
		panel.size.y = 168
	panel.position = Vector2(screen.position.x + inset.x, screen.end.y - panel.size.y - inset.y).round()
	actors_focus = Vector2(screen.get_center().x, lerpf(screen.position.y, panel.position.y, 0.8)).round()
	var left := 100 if compact else 165
	$Dialogue/Portrait.position = Vector2(8, 37) if compact else Vector2(19, 7)
	$Dialogue/Portrait.scale = Vector2(0.66, 0.66) if compact else Vector2.ONE
	$Dialogue/Nameplate.position.x = left - 5
	$Dialogue/Speech.offset_left = left
	if talking_to_shopkeeper:
		$Dialogue/Speech.offset_bottom = panel.size.y - 40
	%NameRow.offset_left = left
	%Confirm.custom_minimum_size.x = 56 if compact else 80
	if $Dialogue.visible:
		_present_speech()

func _show_line() -> void:
	if not talking_to_shopkeeper and not talking_to_woody:
		_headman.stand()
	$Dialogue.show()
	var entering := phase == Phase.NAME
	%NameRow.visible = entering
	%Next.visible = not entering
	$Dialogue/Speech.offset_top = 42 if entering else 49
	if not talking_to_shopkeeper:
		$Dialogue/Speech.offset_bottom = 83 if entering else 105
	_present_speech()
	if not entering:
		var last_line := phase == Phase.ASK_WORKBENCH or _visit_lines.size() == 1 or lesson == Lesson.BENCH
		if talking_to_shopkeeper:
			last_line = shop_intro == ShopIntro.REQUEST or _wood_line == WOOD_LINES.size() - 1
		%Next.text = tr(_closing_caption() if last_line else "다음")
	if entering:
		_update_confirm(name_field.text)
		name_field.grab_focus()
		name_field.edit()

func _present_speech() -> void:
	if not talking_to_shopkeeper and phase < Phase.ARRIVAL and _visit_lines.is_empty() and not _teaching():
		return
	var speech: RichTextLabel = $Dialogue/Speech
	speech.clear()
	speech.add_theme_font_override("normal_font", speech.get_theme_font("font", "PageTitle"))
	speech.add_theme_font_size_override("normal_font_size", speech.get_theme_font_size("font_size", "PageTitle"))
	name_field.add_theme_font_size_override("font_size", speech.get_theme_font_size("font_size", "PageTitle"))
	var line: String
	if talking_to_shopkeeper and _wood_line >= 0:
		line = tr(_wood_request_line(_wood_line))
	elif talking_to_shopkeeper:
		line = tr(SHOP_LINES[shop_intro - ShopIntro.HELLO])
		match shop_intro:
			ShopIntro.HELLO:
				if player_name.is_empty():
					line = tr("실례합니다! 이장님이 새 농부님 솜씨가 좋다고 어찌나 자랑하시던지요!")
			ShopIntro.OFFER:
				var crop: Resource = _shop_inventory.catalog[shop_order.seed_id()].crop
				line = line % [tr(crop.display_name), ShopOrder.GIFT_SEEDS, Seasons.label_for(shop_order.season)]
			ShopIntro.SHORTAGE, ShopIntro.REQUEST:
				line = line % tr(shop_order.terms.portion)
	elif not _visit_lines.is_empty():
		line = tr(_visit_lines[0])
	elif _teaching():
		line = tr(LESSON_LINES[LESSON_ORDER.find(lesson)])
	else:
		line = tr(LINES[phase - Phase.ARRIVAL])
	var shown := line
	if line.contains("%s"):
		var segments := line.split("%s", true, 1)
		segments[1] = _with_copula(segments[1])
		shown = segments[0] + player_name + segments[1]
		speech.add_text(segments[0])
		speech.push_color(Color("#395529"))
		speech.add_text(player_name)
		speech.pop()
		speech.add_text(segments[1])
	else:
		speech.add_text(line)
	_wrap_speech(shown)

# 한국어 원문의 "%s라"는 이름 끝 글자에 받침이 있으면 "이라"로 읽는다.
func _with_copula(rest: String) -> String:
	# 번역 대상 문구가 아닌 조사 글자이므로 문자 코드로 둔다(라 U+B77C, 이 U+C774).
	if not rest.begins_with(String.chr(0xB77C)) or player_name.is_empty():
		return rest
	var last := player_name.unicode_at(player_name.length() - 1)
	return String.chr(0xC774) + rest if last >= 0xAC00 and last <= 0xD7A3 and (last - 0xAC00) % 28 != 0 else rest

# 언어별 규칙으로 줄을 나누고, 줄 수를 유지하는 가장 좁은 폭으로 줄 길이를 고르게 맞춘다.
func _wrap_speech(text: String) -> void:
	var speech: RichTextLabel = $Dialogue/Speech
	speech.language = DialogueWrap.language()
	var margin := 20.0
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
	name_confirmed.emit()

## 마지막 대사의 버튼 문구. 새 의뢰를 받는 대화는 '수락', 그 밖에는 '닫기'다.
func _closing_caption() -> String:
	if talking_to_woody:
		return "수락" if _offering_hatchet else "닫기"
	var accepting := talking_to_shopkeeper or phase == Phase.ASK_WORKBENCH or _teaching() \
		or _offering_feast or _offering_kimjang or _offering_hoe or lesson == Lesson.INVITED
	return "수락" if accepting else "닫기"

func _input(event: InputEvent) -> void:
	# 글자·커서·한글 조합 확정은 LineEdit의 GUI 입력 경로에서 처리한다.
	if phase == Phase.NAME:
		return
	# 다음 버튼 위의 마우스 입력은 버튼이 받아 호버·누름을 표시하고 pressed로 한 번만 넘긴다.
	var mouse := event as InputEventMouse
	if mouse and $RoomRequestCorner/ActiveRequest.covers_pointer(mouse):
		return
	if mouse and %Next.is_visible_in_tree() and %Next.get_global_rect().has_point(mouse.position):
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
	if talking_to_shopkeeper and _wood_line >= 0:
		_wood_line += 1
		if _wood_line < WOOD_LINES.size():
			_show_line()
			shop_page_changed.emit()
			return
		_wood_line = -1
		shop_order.accept_wood_request()
		_end_shop_talk()
		return
	if talking_to_shopkeeper:
		shop_intro += 1
		if shop_intro == ShopIntro.OFFER:
			shop_order.season = _shop_grid.season_id
		elif shop_intro == ShopIntro.SHORTAGE:
			var seed: Resource = _shop_inventory.catalog[shop_order.seed_id()]
			var waiting: int = _shop_inventory.grant_reward(seed.id, ShopOrder.GIFT_SEEDS)
			shop_gift_given.emit(seed.icon, ShopOrder.GIFT_SEEDS, waiting > 0)
		if shop_intro == ShopIntro.DONE:
			shop_order.accepted = true
			_end_shop_talk()
		else:
			_show_line()
			shop_page_changed.emit()
		return
	if _teaching():
		var next := LESSON_ORDER.find(lesson) + 1
		lesson = LESSON_ORDER[next] if next < LESSON_ORDER.size() else Lesson.ASSIGNED
		if lesson == Lesson.VINE:
			if _progression.learn_recipe(FERTILIZER_RECIPE):
				_show_recipe_effect()
			_progression.complete_request(VISIT_MISSION)
		lesson_changed.emit()
		if lesson == Lesson.ASSIGNED:
			_finish_visit_dialogue()
		else:
			_show_line()
		return
	if not _visit_lines.is_empty():
		_visit_lines.remove_at(0)
		if not _visit_lines.is_empty():
			_show_line()
			return
		if _offering_feast:
			_offering_feast = false
			feast = Feast.ACTIVE
			feast_changed.emit()
		if _offering_kimjang:
			_offering_kimjang = false
			kimjang = Kimjang.ACTIVE
			kimjang_changed.emit()
		if _offering_hoe:
			_offering_hoe = false
			shop_order.start_hoe_lesson(_visit_inventory)
		if _introducing_woody:
			_introducing_woody = false
			woody = Woody.INTRODUCED
			woody_changed.emit()
		if talking_to_woody:
			_end_woody_talk()
			return
		_finish_visit_dialogue()
	elif phase < Phase.ASK_WORKBENCH:
		phase += 1
		_show_line()
	else:
		phase = Phase.DONE
		set_process_input(false)
		set_process(false)
		hide()
		finished.emit()

## 우디를 만난 농부에게는 작업대 수리를 우디에게 맡겼다고 말한다.
func _wood_request_line(index: int) -> String:
	if index == 2 and woody >= Woody.MET:
		return "어제 가게 작업대 다리가 우지끈 부러졌지 뭐예요. 우디에게 수리를 부탁했는데 목재가 필요하대요."
	if index == 3 and woody >= Woody.AXE:
		return "마침 우디에게 나무 베는 방법을 배우셨다면서요? 혹시 목재 다섯 개만 구해 주실 수 있을까요?"
	return WOOD_LINES[index]

func _end_shop_talk() -> void:
	talking_to_shopkeeper = false
	$Dialogue.hide()
	$Dialogue/Portrait.texture = _headman_portrait
	$Dialogue/Nameplate/Speaker.text = "이장님"
	_close_visit()
	shop_visit_finished.emit()

func _teaching() -> bool:
	return lesson in LESSON_ORDER

func _show_recipe_effect() -> void:
	var notice: Control = %RecipeNotice
	var icon: TextureRect = %LearnedIcon
	icon.texture = _progression.recipes[FERTILIZER_RECIPE].product.icon
	if _notice_effect:
		_notice_effect.kill()
	notice.modulate.a = 1.0
	notice.show()
	_notice_effect = create_tween()
	icon.position.y = 7
	_notice_effect.tween_property(icon, "position:y", 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_notice_effect.tween_interval(1.8)
	_notice_effect.tween_property(notice, "modulate:a", 0.0, 0.25)
	_notice_effect.tween_callback(notice.hide)
	recipe_revealed.emit()

func _finish_visit_dialogue() -> void:
	$Dialogue.hide()
	%RecipeNotice.hide()
	if $Interior.visible:
		$RoomRequestCorner.show()
		$Interior.explore()
		return
	_close_visit()
	visit_finished.emit()

func workbench_crafted(item: Resource, _amount: int, progress: RefCounted) -> void:
	if lesson == Lesson.ASSIGNED and item.id == "fertilizer":
		lesson = Lesson.COMPLETE
		progress.complete_request(FERTILIZER_MISSION)
		lesson_changed.emit()

func leave_house() -> void:
	$Interior.hide()
	_close_visit()

func _close_visit() -> void:
	hide()
	set_process_input(false)
	set_process(false)

## 시작 밭에서 본 우디 목공소의 방향. 의뢰 패널에서 찾아갈 곳을 알려 준다.
static func woody_place(grid: RefCounted) -> String:
	var door: Vector2i = grid.cell_at(grid.woody_door)
	var bed: Rect2i = grid.bed_rect
	var x := -1 if door.x < bed.position.x else (1 if door.x >= bed.end.x else 0)
	var y := -1 if door.y < bed.position.y else (1 if door.y >= bed.end.y else 0)
	return {
		Vector2i(0, -1): "밭 북쪽", Vector2i(1, -1): "밭 북동쪽", Vector2i(1, 0): "밭 동쪽", Vector2i(1, 1): "밭 남동쪽",
		Vector2i(0, 1): "밭 남쪽", Vector2i(-1, 1): "밭 남서쪽", Vector2i(-1, 0): "밭 서쪽", Vector2i(-1, -1): "밭 북서쪽",
	}.get(Vector2i(x, y), "밭 북쪽")

## 우디에게 지금 들을 이야기가 있는지. 필드에서 우디 머리 위 느낌표로 알린다.
func woody_has_news(inventory: RefCounted) -> bool:
	if not has_woody or phase != Phase.DONE or player_name.is_empty():
		return false
	match woody:
		Woody.NONE: return false
		Woody.INTRODUCED: return true
		Woody.MET: return has_hatchet(inventory) or has_chopped(inventory)
		Woody.AXE: return has_chopped(inventory)
	return shop_order.wood_delivered(inventory) and not woody_repair_remarked

static func has_hatchet(inventory: RefCounted) -> bool:
	return ShopOrder.CHOPPING_TOOLS.any(func(id: String) -> bool: return inventory.quantity(id) > 0) \
		or inventory.progression.history.count("craft", "axe") > 0

static func has_chopped(inventory: RefCounted) -> bool:
	return inventory.progression.history.count("chop") > 0

## 필드에서 우디에게 말을 건다. 이미 손도끼를 만들었거나 나무를 벤 농부에게는 해당 요령을 건너뛴다.
func talk_to_woody(inventory: RefCounted) -> void:
	talking_to_woody = true
	_offering_hatchet = false
	$Dialogue/Portrait.texture = WOODY_PORTRAIT
	$Dialogue/Nameplate/Speaker.text = "우디"
	var chopped := has_chopped(inventory)
	var hatchet := has_hatchet(inventory)
	var before := woody
	if woody < Woody.MET:
		_visit_lines.append_array(WOODY_MEET_LINES)
		if chopped:
			_visit_lines.append("벌써 나무도 베어 봤구나? 손이 제법 야무진데.")
		elif hatchet:
			_visit_lines.append("벌써 손도끼가 있네? 그럼 바로 작은 나무부터 베어 보자.")
			_visit_lines.append_array(WOODY_HATCHET_LINES)
			woody = Woody.AXE
		else:
			_visit_lines.append("나무를 구할 수 있으면 웬만한 물건은 직접 만들 수 있어. 손도끼부터 하나 만들어 보는 건 어때?")
			_offering_hatchet = true
			woody = Woody.MET
	elif woody == Woody.MET and not chopped:
		if hatchet:
			_visit_lines.append("오, 벌써 만들었네. 처음에는 작은 나무부터 베어 보는 게 좋아.")
			_visit_lines.append_array(WOODY_HATCHET_LINES)
			woody = Woody.AXE
		else:
			_visit_lines.append("손도끼는 나뭇가지 두 개랑 돌멩이 두 개면 제작대에서 만들 수 있어.")
	elif woody == Woody.AXE and not chopped:
		_visit_lines.append("작은 나무부터 하나 베어 봐. 목재가 나오면 나한테도 보여 주고.")
	if chopped and woody < Woody.WOOD:
		if before >= Woody.MET:
			_visit_lines.append("제법인데? 목재는 도구를 만들 때도 쓰이고, 울타리나 가구를 만들 때도 필요해.")
		else:
			_visit_lines.append("목재는 도구를 만들 때도 쓰이고, 울타리나 가구를 만들 때도 필요해.")
		_visit_lines.append("남는 목재는 가게에 팔아도 되고.")
		if shop_order.wood == ShopOrder.Wood.NONE and not shop_order.wood_delivered(inventory):
			_visit_lines.append("아, 그러고 보니 가게 작업대가 요즘 좀 위태로워 보이던데. 조만간 목재가 필요할지도 모르겠네.")
		woody = Woody.WOOD
	elif woody == Woody.WOOD and before == Woody.WOOD:
		if shop_order.wood_delivered(inventory) and not woody_repair_remarked:
			woody_repair_remarked = true
			_visit_lines.append_array(WOODY_REPAIR_LINES)
		else:
			_visit_lines.append("필요한 게 생기면 언제든 말해. 같이 만들어 보자.")
	show()
	set_process_input(true)
	set_process(true)
	_fit_dialogue()
	_show_line()
	if woody != before:
		woody_changed.emit()

func _end_woody_talk() -> void:
	talking_to_woody = false
	_offering_hatchet = false
	$Dialogue.hide()
	$Dialogue/Portrait.texture = _headman_portrait
	$Dialogue/Nameplate/Speaker.text = "이장님"
	_close_visit()
	woody_visit_finished.emit()
