extends CanvasLayer

signal festival_weather_changed
signal festival_announced_now
signal finished
signal name_confirmed
signal visit_finished
signal shop_page_changed
signal feast_changed
signal kimjang_changed
signal recipe_revealed
signal woody_changed
signal woody_visit_finished

# 저장에 진행 중인 단계만 기록한다. 이 필드가 없는 기존 농장은 인사를 마친 상태다.
enum Phase { DONE, APPROACH, NAME = 4, COMPLIMENT = 5, GIFT = 10 }
enum Feast { NOT_OFFERED, ACTIVE, DELIVERED }
# 이장님의 김장 준비 의뢰 상태. 숙련도는 쪽파 수확 미션에서 올린다.
enum Kimjang { NOT_OFFERED, ACTIVE, DELIVERED }
enum ShopIntro { NOT_STARTED, EXPECTED, HELLO, MARKET, OFFER, SHORTAGE, REQUEST, DONE }
# 시금치를 기다리는 동안 이장님이 목수 우디를 소개한다. 우디는 손도끼 제작 → 작은 나무 베기 → 목재 쓰임새 순으로 요령을 알려 준다.
# NONE: 소개 전, INTRODUCED: 소개를 들음, MET: 손도끼를 권함, AXE: 베는 요령을 들음, WOOD: 목재 쓰임새까지 들음.
enum Woody { NONE, INTRODUCED, MET, AXE, WOOD }
const WOODY_PORTRAIT := preload("res://assets/portraits/woody.png")
const WOODY_INTRO := [
	"마을 위쪽에 우디라는 목수가 살고 있다네.",
	"가면 도움이 될걸세 한번 들러 보게.",
]
const WOODY_HELLO := "응? 새로 왔구나. 난 이 마을 목수 우디야."
const WOODY_HATCHET_HINT := "작은 나무부터 베어 봐. 다시 자라려면 오래 걸리니 필요한 만큼만 베고."
const WOODY_REPAIR_REQUEST := "목재를 구해다줄래? %d개가 모이면 나한테 가져다줘."
const ShopOrder := preload("res://features/greeting/shop_order.gd")
const DialogueWrap := preload("res://features/ui/dialogue_wrap.gd")
# 과거 저장의 비료 수업 상태 번호를 보존한다.
enum Lesson { NONE, SOIL, OFFER, VINE, BENCH, ASSIGNED, COMPLETE, INVITED, PAST, TEA, CATCH_UP, HINT }

const HOE_OFFER := "아이고, 내 호미가 어디 갔는지 통 안 보이는구먼."
const HOE_FEAST_LINE := "잔칫상에 올릴 나물을 뿌리째 캐야 하는데 말일세."
const HOE_CRAFT_HINT := "호미는 제작대에서 나뭇가지 두 개와 돌멩이 하나로 만들 수 있지."
const HOE_REQUEST_LINE := "자네 호미로 나물 하나만 캐다 주겠나?"
const HOE_REMINDER := "호미로 뿌리 밑 흙을 살짝 들어 보게. 어떤 작물이든 좋다네."
const HOE_THANKS := "뿌리가 실하구먼! 내 호미는… 허허, 창고에 있었다네."
const FEAST_IDLE := "잔치에 쓸 깨를 볶았더니 온 집에 고소한 냄새가 가득하구먼."
const WOODY_DAILY_LINES := [
	"잔칫날엔 평상에 둘러앉아서 이야기 나누면 좋겠어.",
	"나무도 결을 보고 다뤄야 오래 써. 급할수록 한 번 더 들여다보는 게 좋아.",
	"비 오는 날엔 나무에 습기가 차. 그럴 땐 목공소 문을 열어 바람부터 들여.",
]
const WOODY_BENCH_HINT := "마을회관 평상이 부러졌더라. 잔치 전에 고쳐야겠어."

const REMARK_LINES := {
	"fertilizer": "오, 벌써 만들어 보았다고? 허허, 자네도 이제 제법 농부 티가 나는구먼!",
	"farming_level": "자네 밭이 날로 좋아지는구먼. 지나가다 보면 내 다 보인다네.",
	"rare_harvest": "실한 놈을 거뒀다면서? 비료 덕을 봤나 보구먼. 허허.",
	"shop_order": "상점 주인이 자네 작물 칭찬을 어찌나 하던지. 내 어깨가 다 으쓱하더군.",
	"shop_repair": "마을회관 평상 고치는 데 목재를 보탰다며? 덕분에 잔치 준비가 한결 수월하겠구먼.",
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
const FEAST_THANKS_LINES := [
	"고맙네! 자네가 기른 시금치를 맛보게 되는구먼.",
	"참, 비료는 써 봤나?",
	"목조 제작대에서 잡초 한 포기와 덩굴 한 줄기를 섞으면 소똥 비료를 만들 수 있다네.",
	"다음에 씨앗을 심거든 한 번 써 보게나.",
]

const FERTILIZER_RECIPE := "recipe_fertilizer"
const FarmGrid := preload("res://features/farm/farm_grid.gd")
const RequestRewards := preload("res://config/request_rewards.gd")
const FEAST_CROP := preload("res://config/crops/spinach.tres")
const KIMJANG_CROP := preload("res://config/crops/scallion.tres")
const KIMJANG_QUANTITY := 6
const KIMJANG_REWARD := "headman_deliver_scallion"
const LINES := {
	Phase.NAME: "어서 오게. 난 이 마을 이장일세. 자네 이름은 뭔가?",
	Phase.COMPLIMENT: "%s라… 반갑네! 마침 곧 마을 잔치라네.",
	Phase.GIFT: "이 제작대는 내 선물일세. 시금치 씨앗도 한 봉 더 챙겼네.",
}

@export_range(1, 9999) var feast_delivery_reward := 30
@export var kimjang_difficulty: RequestRewards.Difficulty = RequestRewards.Difficulty.HARD

const feast_quantity := 3
const HOE_REWARD := "headman_rooted_greens"

var player_name := ""
var actors_focus := Vector2.ZERO
@onready var name_field: LineEdit = %PlayerName

var phase := Phase.DONE
var ui_scale := 1.0
const FESTIVAL_ANNOUNCEMENT := "준비가 다 됐구먼. 마을 사람들 모이라고 하겠네. 이장님 댁 앞 깃발 옆으로 오게나."
const FESTIVAL_GUIDE := "깃발 옆 마당을 비워 뒀다네. 준비되면 그리 오게나."
const FESTIVAL_WEATHER := "비 맞으며 잔치를 할 수는 없지. 날이 개면 하세."

var feast_held := false
var festival_rain := false
var _announcing_festival := false
var _guest_done := Callable()
var _guest_speaker := ""
var _guest_other_speaker := ""
var feast := Feast.NOT_OFFERED
var kimjang := Kimjang.NOT_OFFERED
var shop_intro := ShopIntro.NOT_STARTED
var shop_order := ShopOrder.new()
var _last_idle_line := ""
var _notice_effect: Tween
var farm_grid: RefCounted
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
var _offering_repair := false
var _last_woody_line := ""
# 이장님이 이미 이야기한 성과. 농사 레벨은 "farming_level_2"처럼 레벨마다 따로 기록한다.
var headman_remarks: Array[String] = []
@onready var _headman_portrait: Texture2D = $Dialogue/Portrait.texture
@onready var _portrait_size: Vector2 = $Dialogue/Portrait.size

func _ready() -> void:
	set_process(false)
	set_process_input(false)
	name_field.text_changed.connect(_update_confirm)
	name_field.text_submitted.connect(_confirm_name)
	%Confirm.pressed.connect(func(): _confirm_name(name_field.text))
	%Next.pressed.connect(_advance)
	$Dialogue.visibility_changed.connect(_stop_headman_motion_when_closed)

static func meeting_foot(grid: RefCounted) -> Vector2:
	return grid.cell_center(grid.boundary.gate_cell()) + Vector2(0.22, 0.19) * grid.tile_size

static func headman_foot(grid: RefCounted) -> Vector2:
	var offset := Vector2(-1.125, 0.4 if grid.boundary.east_gate else 0.0)
	return meeting_foot(grid) + offset * grid.tile_size

func begin(player: Node2D, headman: Node2D, from_phase: Phase, journey := {}) -> void:
	# 예전 인사에서 이름을 묻기 전의 페이지와 선물 전의 마을 소개를 각각 이어 받는다.
	phase = from_phase
	if phase > Phase.APPROACH and phase < Phase.NAME:
		phase = Phase.NAME
	elif phase > Phase.COMPLIMENT:
		phase = Phase.GIFT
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

func can_offer_shop_order(inventory: RefCounted) -> bool:
	return feast == Feast.DELIVERED and not shop_order.accepted and inventory.progression.learned.has(FERTILIZER_RECIPE)

func can_offer_feast() -> bool:
	return phase == Phase.DONE and not player_name.is_empty() and feast == Feast.NOT_OFFERED

func update_festival_weather(raining: bool) -> void:
	if festival_rain != raining:
		festival_rain = raining
		festival_weather_changed.emit()

func festival_ready(inventory: RefCounted) -> bool:
	return has_house and feast == Feast.DELIVERED and inventory.paid_request_amount(ShopOrder.RECEIPT) > 0 \
		and shop_order.hoe_delivered and shop_order.wood_delivered(inventory)

func festival_announced() -> bool:
	return "village_feast_announced" in headman_remarks

func can_announce_festival(inventory: RefCounted) -> bool:
	return not feast_held and not festival_announced() and festival_ready(inventory)

func guest_dialogue(speaker: String, portrait: Texture2D, lines: PackedStringArray, done: Callable, other_speaker := "") -> void:
	_guest_done = done
	_guest_speaker = speaker
	_guest_other_speaker = other_speaker
	_visit_lines = lines
	$Dialogue/Portrait.texture = portrait
	show()
	set_process_input(true)
	set_process(true)
	_fit_dialogue()
	_show_line()

func is_request_ready(inventory: RefCounted) -> bool:
	return can_announce_festival(inventory) or can_offer_feast() or can_report_request(inventory) or can_offer_kimjang(inventory) \
		or shop_order.can_offer_hoe_lesson(inventory)

## 김장은 비료를 만들어 본 뒤 부탁한다. 숙련도는 쪽파 씨앗 해금에 쓰인다.
func can_offer_kimjang(inventory: RefCounted) -> bool:
	return kimjang == Kimjang.NOT_OFFERED and feast == Feast.DELIVERED and (lesson == Lesson.COMPLETE \
		or inventory.progression.history.count("craft", "fertilizer") > 0)

func can_report_request(inventory: RefCounted) -> bool:
	if feast == Feast.ACTIVE:
		return not inventory.harvest_for_delivery(FEAST_CROP.id, feast_quantity).is_empty()
	if shop_order.can_deliver_hoe_crop(inventory):
		return true
	return kimjang == Kimjang.ACTIVE and not inventory.harvest_for_delivery(KIMJANG_CROP.id, KIMJANG_QUANTITY).is_empty()

func request_reward_amounts() -> Dictionary[String, int]:
	return {
		RequestRewards.FEAST_DELIVERY: feast_delivery_reward,
		KIMJANG_REWARD: RequestRewards.PAYOUT[kimjang_difficulty],
	}

func earned_request_rewards(_inventory: RefCounted) -> Dictionary[String, int]:
	var earned := request_reward_amounts()
	if feast != Feast.DELIVERED:
		earned.erase(RequestRewards.FEAST_DELIVERY)
	if kimjang != Kimjang.DELIVERED:
		earned.erase(KIMJANG_REWARD)
	return earned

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
			_offering_feast = true
			_visit_lines.append("첫 농사는 시금치로 시작해 보는 게 어떻겠나?")
			_visit_lines.append("정성껏 길러서 다 자라면 내게도 좀 나눠 주게나. 허허.")
			_introduce_woody()
		Feast.ACTIVE:
			if inventory.deliver_harvest(FEAST_CROP.id, feast_quantity, "headman"):
				feast = Feast.DELIVERED
				lesson = Lesson.ASSIGNED
				_visit_lines.append_array(FEAST_THANKS_LINES)
				if _progression.learn_recipe(FERTILIZER_RECIPE):
					_show_recipe_effect()
				feast_changed.emit()
			else:
				_visit_lines.append("시금치는 다 거뒀나? 농사가 생각처럼 쉽지는 않다네.")
				_introduce_woody()
		Feast.DELIVERED:
			if can_announce_festival(inventory):
				_announcing_festival = true
				_visit_lines.append(FESTIVAL_ANNOUNCEMENT)
				if festival_rain:
					_visit_lines.append(FESTIVAL_WEATHER)
			elif festival_announced() and not feast_held:
				_visit_lines.append(FESTIVAL_WEATHER if festival_rain else FESTIVAL_GUIDE)
			elif not _visit_hoe(inventory):
				_visit_kimjang(inventory)
	_show_line()

## 호미 수업을 권하거나, 호미로 거둔 작물을 받거나, 남은 할 일을 일러 준다. 이야기할 것이 없으면 false다.
func _visit_hoe(inventory: RefCounted) -> bool:
	if shop_order.can_offer_hoe_lesson(inventory):
		_visit_lines.append(HOE_OFFER)
		_visit_lines.append(HOE_FEAST_LINE)
		_visit_lines.append(HOE_REQUEST_LINE)
		_offering_hoe = true
		return true
	if not shop_order.hoe_lesson_open():
		return false
	if shop_order.deliver_hoe_crop(inventory):
		_visit_lines.append(HOE_THANKS)
	elif can_offer_kimjang(inventory) or (kimjang == Kimjang.ACTIVE and not inventory.harvest_for_delivery(KIMJANG_CROP.id, KIMJANG_QUANTITY).is_empty()):
		# 호미 수확물이 없어도 김장 의뢰는 받고 준비한 쪽파도 건넬 수 있다.
		return false
	else:
		_visit_lines.append(HOE_CRAFT_HINT if inventory.quantity("hoe") == 0 else HOE_REMINDER)
	return true

## 시금치가 자라는 동안 들를 곳으로 우디를 소개한다. 한 번만 이야기한다.
func _introduce_woody() -> void:
	if not has_woody or woody != Woody.NONE:
		return
	_visit_lines.append_array(WOODY_INTRO)
	_introducing_woody = true

func _visit_kimjang(inventory: RefCounted) -> void:
	match kimjang:
		Kimjang.NOT_OFFERED:
			_offering_kimjang = can_offer_kimjang(inventory)
			if not _offering_kimjang:
				_small_talk(inventory)
				return
			_visit_lines.append("올해도 이웃과 김장을 나눠 먹을 참이라네.")
			_visit_lines.append("쪽파는 베어 내도 뿌리가 남아 다시 자란다네.")
			_visit_lines.append("김장 양념에 쓸 쪽파를 좀 길러 주겠나?")
		Kimjang.ACTIVE:
			if inventory.deliver_harvest(KIMJANG_CROP.id, KIMJANG_QUANTITY, "headman"):
				kimjang = Kimjang.DELIVERED
				_visit_lines.append("이렇게 실한 쪽파라니, 올 김장은 든든하겠구먼!")
				kimjang_changed.emit()
			else:
				_visit_lines.append("김장에 쓸 쪽파는 다 거뒀나? 한 포기에서 여러 번 거둘 수 있다네.")
		Kimjang.DELIVERED:
			_small_talk(inventory)

## 아직 이야기하지 않은 성과가 있으면 하나만 꺼내고, 없으면 평소 이야기를 고른다.
func _small_talk(inventory: RefCounted) -> void:
	for id in achieved_remarks(inventory):
		if not headman_remarks.has(id):
			headman_remarks.append(id)
			_visit_lines.append(REMARK_LINES["farming_level" if id.begins_with("farming_level") else id])
			return
	var lines := idle_lines(farm_grid.season_id if farm_grid != null else "")
	if not feast_held:
		lines.append(FEAST_IDLE)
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
	if lesson == Lesson.COMPLETE or inventory.progression.history.count("craft", "fertilizer") > 0:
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

func _process(_delta: float) -> void:
	if _window_size != get_window().size:
		_fit_dialogue()

func visitor_arrived(place: int) -> void:
	if phase == Phase.APPROACH and place == _visitor.Place.FARM:
		phase = Phase.NAME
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
	panel.size = Vector2(minf(526, logical_width - inset.x * 2), 155 if compact else 148)
	panel.position = Vector2(screen.get_center().x - panel.size.x * ui_scale * 0.5, screen.end.y - panel.size.y * ui_scale - inset.y).round()
	actors_focus = Vector2(screen.get_center().x, lerpf(screen.position.y, panel.position.y, 0.8)).round()
	var left := 100 if compact else 138
	var portrait: TextureRect = $Dialogue/Portrait
	portrait.position = Vector2(8, 37) if compact else Vector2(19, 7)
	portrait.scale = Vector2.ONE * (0.66 if compact else 0.84)
	portrait.size = _portrait_size
	if portrait.texture and portrait.texture.get_width() > _portrait_size.x:
		portrait.size.x = portrait.texture.get_width()
		left = ceili(portrait.position.x + portrait.size.x * portrait.scale.x + 17)
	$Dialogue/Nameplate.position.x = left - 5
	$Dialogue/Speech.offset_left = left
	%NameRow.offset_left = left
	%Confirm.custom_minimum_size.x = 56 if compact else 80
	if $Dialogue.visible:
		_present_speech()

func _show_line() -> void:
	if not talking_to_woody and not _guest_done.is_valid():
		var body = $Interior.host if $Interior.visible else _headman.get_node("Art/Body")
		body.start_front_talking()
	$Dialogue.show()
	var entering := phase == Phase.NAME
	%NameRow.visible = entering
	%Next.visible = not entering
	$Dialogue/Speech.offset_top = 42 if entering else 49
	$Dialogue/Speech.offset_bottom = 83 if entering else 105
	_present_speech()
	if not entering:
		var last_line := phase == Phase.GIFT or _visit_lines.size() == 1
		%Next.text = tr(_closing_caption() if last_line else "다음")
	if entering:
		_update_confirm(name_field.text)
		name_field.grab_focus()
		name_field.edit()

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
	var speech: RichTextLabel = $Dialogue/Speech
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
			line = tr("반갑네! 마침 곧 마을 잔치라네.")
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
		return "수락" if _offering_repair else "닫기"
	var accepting := _offering_feast or _offering_kimjang or _offering_hoe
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
	if not _visit_lines.is_empty():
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
			_guest_speaker = ""
			_guest_other_speaker = ""
			$Dialogue.hide()
			$Dialogue/Portrait.texture = _headman_portrait
			$Dialogue/Nameplate/Speaker.text = "이장님"
			_close_visit()
			done.call()
			return
		if _announcing_festival:
			_announcing_festival = false
			headman_remarks.append("village_feast_announced")
			festival_announced_now.emit()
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
			if _offering_repair:
				shop_order.accept_at_woody(_visit_inventory)
			_end_woody_talk()
			return
		_finish_visit_dialogue()
	elif phase == Phase.COMPLIMENT:
		phase = Phase.GIFT
		_show_line()
	else:
		phase = Phase.DONE
		set_process_input(false)
		set_process(false)
		hide()
		finished.emit()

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
	if shop_order.can_offer_wood_request(inventory) or (shop_order.woody_active() and shop_order.wood_in_bag(inventory) == ShopOrder.WOOD_GOAL):
		return true
	match woody:
		Woody.NONE: return false
		Woody.INTRODUCED: return true
		Woody.MET: return has_hatchet(inventory) or has_chopped(inventory)
		Woody.AXE: return has_chopped(inventory)
	return shop_order.repair_finished(inventory) and not woody_repair_remarked

static func has_hatchet(inventory: RefCounted) -> bool:
	return ShopOrder.CHOPPING_TOOLS.any(func(id: String) -> bool: return inventory.quantity(id) > 0) \
		or inventory.progression.history.count("craft", "axe") > 0

static func has_chopped(inventory: RefCounted) -> bool:
	return inventory.progression.history.count("chop") > 0

## 필드에서 우디에게 말을 건다. 이미 손도끼를 만들었거나 나무를 벤 농부에게는 해당 요령을 건너뛴다.
func talk_to_woody(inventory: RefCounted) -> void:
	talking_to_woody = true
	_visit_inventory = inventory
	$Dialogue/Portrait.texture = WOODY_PORTRAIT
	$Dialogue/Nameplate/Speaker.text = "우디"
	var before := woody
	if shop_order.woody_active():
		if shop_order.hand_wood_to_woody(inventory):
			woody_repair_remarked = true
			_visit_lines.append("고마워! 이제 수리할 수 있겠어!")
		elif woody < Woody.WOOD:
			_woodcutting_advice(inventory)
		else:
			_visit_lines.append(tr("목재가 %d개 모이면 나한테 가져다줘.") % ShopOrder.WOOD_GOAL)
	elif shop_order.can_offer_wood_request(inventory):
		if woody < Woody.MET:
			_visit_lines.append(WOODY_HELLO)
		elif woody < Woody.WOOD and has_chopped(inventory):
			_visit_lines.append("제법인데? 목재는 도구에도, 가구에도 쓰여.")
		_visit_lines.append(WOODY_BENCH_HINT)
		_visit_lines.append(tr(WOODY_REPAIR_REQUEST) % ShopOrder.WOOD_GOAL)
		_offering_repair = true
		if has_chopped(inventory):
			woody = Woody.WOOD
		elif woody < Woody.MET:
			woody = Woody.MET
	elif woody < Woody.WOOD:
		_woodcutting_advice(inventory)
	elif shop_order.repair_finished(inventory) and not woody_repair_remarked:
		woody_repair_remarked = true
		_visit_lines.append("네가 가져온 목재로 평상을 고쳤어. 이젠 여럿이 앉아도 끄떡없어!")
	else:
		var lines := WOODY_DAILY_LINES.duplicate()
		if feast_held:
			lines.append("평상에 앉아 이야기 나누던 거 기억나? 다음 잔치에도 쓰자고 잘 닦아 놨어.")
		if not shop_order.repair_finished(inventory):
			lines.append(WOODY_BENCH_HINT)
		lines.erase(_last_woody_line)
		_last_woody_line = lines.pick_random()
		_visit_lines.append(_last_woody_line)
	show()
	set_process_input(true)
	set_process(true)
	_fit_dialogue()
	_show_line()
	if woody != before:
		woody_changed.emit()

func _woodcutting_advice(inventory: RefCounted) -> void:
	var meeting := woody < Woody.MET
	if meeting:
		_visit_lines.append(WOODY_HELLO)
	if has_chopped(inventory):
		_visit_lines.append("벌써 나무도 베어 봤구나? 손이 제법 야무진데." if meeting else "제법인데? 목재는 도구에도, 가구에도 쓰여.")
		if shop_order.wood == ShopOrder.Wood.NONE and not shop_order.repair_finished(inventory):
			_visit_lines.append(WOODY_BENCH_HINT)
		woody = Woody.WOOD
	elif has_hatchet(inventory):
		if woody < Woody.AXE:
			_visit_lines.append("오, 벌써 손도끼가 있네!")
		_visit_lines.append(WOODY_HATCHET_HINT)
		woody = Woody.AXE
	elif meeting:
		_visit_lines.append("농장에 쓸 나무가 필요하지? 손도끼부터 하나 만들어 보는 건 어때?")
		woody = Woody.MET
	else:
		_visit_lines.append("손도끼는 나뭇가지 두 개랑 돌멩이 두 개면 제작대에서 만들 수 있어.")

func _end_woody_talk() -> void:
	talking_to_woody = false
	_offering_repair = false
	$Dialogue.hide()
	$Dialogue/Portrait.texture = _headman_portrait
	$Dialogue/Nameplate/Speaker.text = "이장님"
	_close_visit()
	woody_visit_finished.emit()
