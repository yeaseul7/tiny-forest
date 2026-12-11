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

# 저장에 진행 중인 단계만 기록한다. 이 필드가 없는 기존 농장은 인사를 마친 상태다.
enum Phase { DONE, APPROACH, ARRIVAL, WELCOME, NAME, COMPLIMENT, HOUSE, HOUSE_STATE, VILLAGE, GIFT, ASK_WORKBENCH }
enum Feast { NOT_OFFERED, ACTIVE, DELIVERED }
# 농사 Lv.3에 이장님이 김장 쪽파를 부탁한다. 다시 자라는 작물을 거둬 전달하면 농사 Lv.4에 도달한다.
enum Kimjang { NOT_OFFERED, ACTIVE, DELIVERED }
enum ShopIntro { NOT_STARTED, EXPECTED, HELLO, MARKET, OFFER, SHORTAGE, REQUEST, DONE }
const SeedShop := preload("res://features/shop/seed_shop.gd")
const ShopOrder := preload("res://features/greeting/shop_order.gd")
const Seasons := preload("res://config/season_catalog.gd")
const DialogueWrap := preload("res://features/ui/dialogue_wrap.gd")
# 상점 주인: 밝고 붙임성이 좋지만 장사에 진심이다. 농사는 잘 몰라 농부에게 묻는다.
const SHOP_LINES := [
	"실례합니다! 혹시 여기가 %s님 농장인가요? 이장님이 새 농부님 솜씨가 좋다고 어찌나 자랑하시던지요!",
	"작은 가게를 운영하고 있어요. 앞으로 자주 뵙겠네요!",
	"빈손으로 오기는 뭐해서… %s 씨앗을 가져왔어요. %s에 심기 딱 좋답니다. 마음에 드셨으면 좋겠어요!",
	"참! 온 김에 부탁 하나만 드려도 될까요? 아침에 %s 주문이 들어왔는데 재고가 모자라거든요.",
	"수확하시면 %s만 가게로 가져다주세요. 첫 거래니까 값은 섭섭하지 않게 쳐 드릴게요!",
]
# 호미 사용감은 가게에서 듣는다. 농장에서는 작업대 사고만 털어놓고 목재를 부탁한다.
const WOOD_LINES := [
	"%s님! 호미로 거둬 보셨다면서요? 어땠는지는 가게에서 꼭 자세히 들려주세요.",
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
const FEAST_QUANTITY := 5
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
@export_range(1, 9999) var feast_delivery_reward := 29
@export var kimjang_difficulty: RequestRewards.Difficulty = RequestRewards.Difficulty.HARD

var player_name := ""
var actors_focus := Vector2.ZERO
@onready var name_field: LineEdit = %PlayerName

var phase := Phase.DONE
var ui_scale := 1.0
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
	return can_report_request(inventory) or (feast == Feast.DELIVERED and (_teaching() or lesson == Lesson.INVITED)) or can_offer_kimjang(inventory)

# 비료 의뢰까지 마친 농사 Lv.3 농부에게만 김장 부탁을 꺼낸다.
func can_offer_kimjang(inventory: RefCounted) -> bool:
	return kimjang == Kimjang.NOT_OFFERED and lesson == Lesson.COMPLETE and inventory.progression.level("farming") >= KIMJANG_LEVEL

func can_report_request(inventory: RefCounted) -> bool:
	match feast:
		Feast.NOT_OFFERED: return inventory.progression.history.count("place", FarmGrid.BENCH_ITEM) > 0
		Feast.ACTIVE: return not inventory.harvest_for_delivery(FEAST_CROP.id, FEAST_QUANTITY).is_empty()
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
		states["farming_deliver_lettuce"] = FEAST_QUANTITY if feast == Feast.DELIVERED else 0
	if lesson != Lesson.NONE:
		states[VISIT_MISSION] = int(lesson in VISITED_LESSONS)
	if lesson in [Lesson.ASSIGNED, Lesson.COMPLETE]:
		states[FERTILIZER_MISSION] = int(lesson == Lesson.COMPLETE)
	var delivered: bool = inventory.paid_request_amount(ShopOrder.RECEIPT) > 0
	if shop_order.accepted or delivered:
		states[ShopOrder.RECEIPT] = int(delivered)
	if shop_order.hoe_harvests >= 0:
		states[ShopOrder.HOE_MISSION] = shop_order.hoe_harvests
	if shop_order.wood == ShopOrder.Wood.ACCEPTED:
		states[ShopOrder.WOOD_MISSION] = int(shop_order.wood_delivered(inventory))
	if kimjang != Kimjang.NOT_OFFERED:
		states[KIMJANG_MISSION] = KIMJANG_QUANTITY if kimjang == Kimjang.DELIVERED else 0
	return states

## 받은 의뢰를 지금 해야 할 행동으로 풀어 쓴 성장 목표 문구.
func growth_goal_captions(inventory: RefCounted) -> Dictionary[String, String]:
	var captions: Dictionary[String, String] = {}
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

func visit(headman: Node2D, inventory: RefCounted, at_home := false) -> void:
	_headman = headman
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
				_visit_lines.append("자네가 직접 기른 시금치를 한번 맛보고 싶구먼.")
				if has_house:
					_visit_lines.append("시금치 다섯 포기를 수확하면 우리 집으로 가져다주겠나?")
				else:
					_visit_lines.append("시금치 다섯 포기를 수확하면 가져다주겠나?")
				_visit_lines.append("물론, 정성껏 기른 작물이니 값은 제대로 쳐주겠네!")
			else:
				_visit_lines.append("제작대는 놓았나?\n밭 밖에 두 칸이 나란히 빈 자리를 골라 보게.")
		Feast.ACTIVE:
			if inventory.deliver_harvest(FEAST_CROP.id, FEAST_QUANTITY, "headman"):
				feast = Feast.DELIVERED
				lesson = Lesson.INVITED
				_visit_lines.append_array(FEAST_THANKS_LINES)
				feast_changed.emit()
			else:
				_visit_lines.append("시금치는 다 거뒀나?\n자네 밭에서 다섯 포기를 거둬 오면 된다네.")
		Feast.DELIVERED:
			if lesson == Lesson.INVITED:
				# 다시 말을 걸면 차 한잔 권하는 인사로 농사 비법 이야기를 시작한다.
				lesson = Lesson.TEA
				lesson_changed.emit()
			elif lesson == Lesson.ASSIGNED:
				_visit_lines.append(FERTILIZER_REMINDER)
			elif not _teaching():
				_visit_kimjang(inventory)
	_show_line()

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
	var logical_width := screen.size.x / ui_scale
	var compact := logical_width < 560
	var inset := Vector2(8, 8) if compact else Vector2(18, 15)
	var panel: Control = $Dialogue
	panel.scale = Vector2.ONE * ui_scale
	panel.size = Vector2(minf(526, logical_width - inset.x * 2), 142 if compact else 132)
	if talking_to_shopkeeper and compact:
		panel.size.y = 168
	panel.position = Vector2(screen.get_center().x - panel.size.x * ui_scale * 0.5, screen.end.y - panel.size.y * ui_scale - inset.y).round()
	actors_focus = Vector2(screen.get_center().x, lerpf(screen.position.y, panel.position.y, 0.8)).round()
	var left := 100 if compact else 138
	$Dialogue/Portrait.position = Vector2(8, 37) if compact else Vector2(19, 7)
	$Dialogue/Portrait.scale = Vector2.ONE * (0.66 if compact else 0.84)
	$Dialogue/Nameplate.position.x = left - 5
	$Dialogue/Speech.offset_left = left
	if talking_to_shopkeeper:
		$Dialogue/Speech.offset_bottom = panel.size.y - 40
	%NameRow.offset_left = left
	%Confirm.custom_minimum_size.x = 56 if compact else 80
	if $Dialogue.visible:
		_present_speech()

func _show_line() -> void:
	if not talking_to_shopkeeper:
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
		%Next.text = tr("닫기") if last_line else tr("다음")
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
		line = tr(WOOD_LINES[_wood_line])
	elif talking_to_shopkeeper:
		line = tr(SHOP_LINES[shop_intro - ShopIntro.HELLO])
		match shop_intro:
			ShopIntro.HELLO:
				if player_name.is_empty():
					line = tr("실례합니다! 이장님이 새 농부님 솜씨가 좋다고 어찌나 자랑하시던지요!")
			ShopIntro.OFFER:
				var crop: Resource = _shop_inventory.catalog[shop_order.seed_id()].crop
				line = line % [tr(crop.display_name), Seasons.label_for(shop_order.season)]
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

func _input(event: InputEvent) -> void:
	# 글자·커서·한글 조합 확정은 LineEdit의 GUI 입력 경로에서 처리한다.
	if phase == Phase.NAME:
		return
	# 다음 버튼 위의 마우스 입력은 버튼이 받아 호버·누름을 표시하고 pressed로 한 번만 넘긴다.
	var mouse := event as InputEventMouse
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
			# 납품할 수량만큼 씨앗을 건네 바로 심어 키울 수 있게 한다.
			var waiting: int = _shop_inventory.grant_reward(seed.id, ShopOrder.QUANTITY)
			shop_gift_given.emit(seed.icon, ShopOrder.QUANTITY, waiting > 0)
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
		$RoomRequestCorner.visible = lesson in [Lesson.INVITED, Lesson.ASSIGNED] or kimjang == Kimjang.ACTIVE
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
