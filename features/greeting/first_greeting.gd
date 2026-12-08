extends CanvasLayer

signal finished
signal name_confirmed
signal visit_finished
signal shop_page_changed
signal shop_gift_given(icon: Texture2D, waiting: bool)
signal shop_visit_finished
signal feast_changed
signal kimjang_changed
signal lesson_changed
signal recipe_revealed

# 저장에 진행 중인 단계만 기록한다. 이 필드가 없는 기존 농장은 인사를 마친 상태다.
enum Phase { DONE, APPROACH, WELCOME, FARMING, NAME, COMPLIMENT, EXPLAIN, ASK_WORKBENCH }
enum Feast { NOT_OFFERED, ACTIVE, DELIVERED }
# 농사 Lv.3에 이장님이 김장 쪽파를 부탁한다. 다시 자라는 작물을 거둬 전달하면 농사 Lv.4에 도달한다.
enum Kimjang { NOT_OFFERED, ACTIVE, DELIVERED }
enum ShopIntro { NOT_STARTED, EXPECTED, HELLO, MARKET, OFFER, SHORTAGE, REQUEST, DONE }
const SeedShop := preload("res://features/shop/seed_shop.gd")
const ShopOrder := preload("res://features/greeting/shop_order.gd")
const Seasons := preload("res://config/season_catalog.gd")
const DialogueWrap := preload("res://features/ui/dialogue_wrap.gd")
const SHOP_LINES := [
	"혹시 %s님 맞으세요? 반가워요! 저는 마을 서쪽에서 상점을 하고 있어요.",
	"마을 분들이 기른 작물을 제가 사다가 가게에서 팔고 있거든요. 농사를 시작하셨다길래 인사하러 왔어요.",
	"마침 %s 씨앗이 새로 들어왔어요. %s에 심기 딱 좋은데, 한번 심어 보실래요? 자, 이건 첫인사 선물이에요.",
	"참, 오늘 아침에 주문이 들어왔는데 %s가 모자라요.",
	"%s만 저희 가게로 가져다주실래요? 서쪽 길 따라오시면 돼요. 값은 제가 두둑이 쳐 드릴게요!",
]
const WOOD_LINES := [
	"%s님, 호미로 거둬 보셨다면서요? 덕분에 손님들께 자신 있게 권할 수 있겠어요.",
	"그런데 큰일 났어요. 가게 작업대가 망가져서 장사를 제대로 할 수가 없어요.",
	"혹시 목재 5개만 가게로 가져다주실 수 있을까요? 나무는 손도끼로 베면 돼요.",
]
# 대화 도중 저장해도 읽던 대사와 실제 습득 시점이 일치하도록 순서대로 보관한다.
enum Lesson { NONE, THANKS, OFFER, VINE, BENCH, ASSIGNED, COMPLETE }
const LESSON_LINES := [
	"고맙네! 잎이 참 싱싱하구먼.\n덕분에 잔칫상에 맛있는 시금치나물을 올리겠어.",
	"빈손으로 돌려보낼 순 없지.\n자네 밭에 쓸 비료 만드는 법을 알려 주겠네.",
	"잡초 한 포기와 덩굴 한 줄기를 모아 오게.",
	"그걸로 제작대에서 소똥 비료 한 포대를 만들어 보게나. 밭에 잡초가 없으면 상점에서 하나 사도 좋고.",
]
const FERTILIZER_RECIPE := "recipe_fertilizer"
const FERTILIZER_MISSION := "farming_make_fertilizer"
const FarmGrid := preload("res://features/farm/farm_grid.gd")
const RequestRewards := preload("res://config/request_rewards.gd")
const FEAST_CROP := preload("res://config/crops/spinach.tres")
const FEAST_QUANTITY := 5
const KIMJANG_CROP := preload("res://config/crops/scallion.tres")
const KIMJANG_QUANTITY := 6
const KIMJANG_LEVEL := 3
const KIMJANG_MISSION := "farming_deliver_scallion"
const KIMJANG_REWARD := "headman_deliver_scallion"
const LINES := ["어서 오시게. 나는 이 마을 이장일세.", "이 마을에서 농사를 짓겠다고?", "당신 이름을 알려주겠나?",
	"멋진 이름이구만!", "%s, 농사를 지으려면 제작대가 필요하지!", "제작대를 설치해 보겠나?"]

@export var workbench_difficulty: RequestRewards.Difficulty = RequestRewards.Difficulty.EASY
@export_range(1, 9999) var feast_delivery_reward := 29
@export var kimjang_difficulty: RequestRewards.Difficulty = RequestRewards.Difficulty.HARD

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
@onready var _headman_portrait: Texture2D = $Dialogue/Portrait.texture

func _ready() -> void:
	set_process(false)
	set_process_input(false)
	name_field.text_changed.connect(_update_confirm)
	name_field.text_submitted.connect(_confirm_name)
	%Confirm.pressed.connect(func(): _confirm_name(name_field.text))

static func meeting_foot(grid: RefCounted) -> Vector2:
	return grid.cell_center(grid.boundary.gate_cell()) + Vector2(0.22, 0.19) * grid.tile_size

static func headman_foot(grid: RefCounted) -> Vector2:
	return meeting_foot(grid) + Vector2.LEFT * 1.125 * grid.tile_size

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

func is_request_ready(inventory: RefCounted) -> bool:
	return can_report_request(inventory) or (feast == Feast.DELIVERED and _teaching()) or can_offer_kimjang(inventory)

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
	if lesson >= Lesson.ASSIGNED:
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
				_visit_lines.append("제작대를 잘 놓았구먼!")
				_visit_lines.append("오늘 마을 잔치에 쓸 시금치가 좀 필요하다네.")
				if has_house:
					_visit_lines.append("자네 밭에서 시금치 다섯 포기를 수확하면 밭 동쪽 우리 집으로 가져다주겠나?")
				else:
					_visit_lines.append("자네 밭에서 시금치 다섯 포기를 수확해 가져다주겠나?")
			else:
				_visit_lines.append("제작대는 놓았나?\n밭 밖에 두 칸이 나란히 빈 자리를 골라 보게.")
		Feast.ACTIVE:
			if inventory.deliver_harvest(FEAST_CROP.id, FEAST_QUANTITY, "headman"):
				feast = Feast.DELIVERED
				lesson = Lesson.THANKS
				feast_changed.emit()
			else:
				_visit_lines.append("잔치에 쓸 시금치는 다 거뒀나?\n자네 밭에서 다섯 포기를 거둬 오면 된다네.")
		Feast.DELIVERED:
			if lesson == Lesson.ASSIGNED:
				_visit_lines.append(LESSON_LINES.back())
			elif not _teaching():
				_visit_kimjang(inventory)
	_show_line()

func _visit_kimjang(inventory: RefCounted) -> void:
	match kimjang:
		Kimjang.NOT_OFFERED:
			_offering_kimjang = can_offer_kimjang(inventory)
			if not _offering_kimjang:
				_visit_lines.append("잔치에 쓸 시금치를 챙겨 줘서 고맙네.")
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
			_visit_lines.append("김장 쪽파 고마웠네.\n여러 번 거두는 작물도 잘 키워 보게.")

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
		phase = Phase.WELCOME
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
	if not talking_to_shopkeeper:
		_headman.stand()
	$Dialogue.show()
	var entering := phase == Phase.NAME
	%NameRow.visible = entering
	$Dialogue/Hint.visible = not entering
	$Dialogue/Speech.offset_top = 42 if entering else 49
	if not talking_to_shopkeeper:
		$Dialogue/Speech.offset_bottom = 83 if entering else 105
	_present_speech()
	if not entering:
		var last_line := phase == Phase.ASK_WORKBENCH or _visit_lines.size() == 1 or lesson == Lesson.BENCH
		if talking_to_shopkeeper:
			last_line = shop_intro == ShopIntro.REQUEST or _wood_line == WOOD_LINES.size() - 1
		$Dialogue/Hint.present(&"use_tool", "닫기" if last_line else "다음", true)
	if entering:
		_update_confirm(name_field.text)
		name_field.grab_focus()
		name_field.edit()

func _present_speech() -> void:
	if not talking_to_shopkeeper and phase < Phase.WELCOME and _visit_lines.is_empty() and not _teaching():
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
					line = tr("반가워요! 저는 마을 서쪽에서 상점을 하고 있어요.")
			ShopIntro.OFFER:
				var crop: Resource = _shop_inventory.catalog[shop_order.seed_id()].crop
				line = line % [tr(crop.display_name), Seasons.label_for(shop_order.season)]
			ShopIntro.SHORTAGE, ShopIntro.REQUEST:
				line = line % tr(shop_order.terms.portion)
	elif not _visit_lines.is_empty():
		line = tr(_visit_lines[0])
	elif _teaching():
		line = tr(LESSON_LINES[lesson - Lesson.THANKS])
	else:
		line = tr(LINES[phase - Phase.WELCOME])
	if line.contains("%s"):
		var segments := line.split("%s", true, 1)
		speech.add_text(segments[0])
		speech.push_color(Color("#395529"))
		speech.add_text(player_name)
		speech.pop()
		speech.add_text(segments[1])
	else:
		speech.add_text(line)
	_wrap_speech(line.replace("%s", player_name) if line.contains("%s") else line)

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
	get_viewport().set_input_as_handled()
	if phase == Phase.APPROACH or event.is_echo():
		return
	if $Interior.visible and not $Dialogue.visible:
		$Interior.interact(event)
		return
	var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	if not click and not event.is_action_pressed("ui_accept") and not event.is_action_pressed("use_tool"):
		return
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
			var waiting: int = _shop_inventory.grant_reward(seed.id, 1)
			shop_gift_given.emit(seed.icon, waiting > 0)
		if shop_intro == ShopIntro.DONE:
			shop_order.accepted = true
			_end_shop_talk()
		else:
			_show_line()
			shop_page_changed.emit()
		return
	if _teaching():
		lesson += 1
		if lesson == Lesson.VINE and _progression.learn_recipe(FERTILIZER_RECIPE):
			_show_recipe_effect()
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
	return lesson >= Lesson.THANKS and lesson <= Lesson.BENCH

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
		$RoomRequestCorner.visible = lesson == Lesson.ASSIGNED or kimjang == Kimjang.ACTIVE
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
