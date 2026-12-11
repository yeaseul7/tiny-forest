extends ColorRect

signal conversation_closed
signal wood_accepted
signal order_filled

const ShopOrder := preload("res://features/greeting/shop_order.gd")
var first_order: ShopOrder

const MaterialList := preload("res://features/ui/material_list.gd")
const DialogueWrap := preload("res://features/ui/dialogue_wrap.gd")
const CATALOG = preload("res://config/shop/farm_shop.tres")
const PORTRAITS = preload("res://assets/portraits/shopkeeper.png")
const SHOP_ICONS = {
	"lettuce_seed": preload("res://assets/items/shop/lettuce_seed.png"),
	"spinach_seed": preload("res://assets/items/shop/spinach_seed.png"),
	"minari_seed": preload("res://assets/items/shop/minari_seed.png"),
	"young_radish_seed": preload("res://assets/items/shop/young_radish_seed.png"),
	"pea_seed": preload("res://assets/items/shop/pea_seed.png"),
	"lettuce": preload("res://assets/items/shop/lettuce_produce.png"),
	"spinach": preload("res://assets/items/shop/spinach_produce.png"),
	"young_radish": preload("res://assets/items/shop/young_radish_produce.png"),
	"pea": preload("res://assets/items/shop/pea_produce.png"),
}
enum Page { CLOSED, ENTERING, TALK, BUY, SELL, LEAVING }
enum Mood { NEUTRAL, HAPPY, SURPRISED, WORRIED }
enum Conversation { GREETING, THANKS, HOE_LESSON, HOE_ACCEPTED, HOE_FOLLOWUP, HOE_REPORTED, WOOD_THANKS }
# 농사를 잘 모르는 상점 주인이 호미 이야기를 꺼내는 순서. 마지막 쪽에서 수락한다.
const HOE_LESSON_LINES := [
	"%s님, 사실 요즘 고민이 하나 있어요.",
	"손님들이 농기구를 자주 물어보시는데…\n저는 직접 농사를 지어 본 적이 별로 없거든요.",
	"얼마 전엔 호미로 거두면 뭐가 좋냐는 질문에\n얼마나 당황했는지 몰라요.",
	"호미로 작물 세 포기만 거둬 보시고\n어땠는지 알려주실래요?",
]
# 호미 사용감 선택지별 반응. 보상 차이는 없고 공통 마무리 대사가 뒤따른다.
const HOE_ANSWERS := ["흙을 풀어 주니 편했어요.", "손으로 뽑는 것보다 수월했어요.", "아직 손으로 거두는 게 더 익숙해요."]
const HOE_REACTIONS := ["흙을 풀어 준다… 잘 적어 둬야겠어요!", "수월하다… 손님들께 그대로 전할게요!", "그럴 수도 있군요! 손에 익은 게 제일이죠."]
# 납품 감사 인사를 읽을 시간. 이후 대화창이 저절로 닫힌다.
const THANKS_HOLD := 1.6
const WELCOME_LINE := "어서 오세요! 오늘은 어떤 걸 찾으세요?"
# 다시 찾아온 손님에게 하는 평소 이야기. 기본 인사와 함께 무작위로 고른다.
const DAILY_LINES := [
	"오늘은 손님보다 물건 정리하는 시간이 더 길었어요.",
	"이장님은 가게에 오시면 꼭 한참 이야기를 하다 가세요.",
	"새로 들어온 씨앗 봉투는 그림부터 예쁘지 않아요? 저도 모르게 자꾸 보게 돼요.",
]
const REPAIRED_DAILY_LINES := [
	"작업대가 튼튼해지니까 자꾸 물건을 더 올려놓고 싶어지네요. 참아야겠죠?",
]
const REPAIRED_BENCH_LINE := "저 작업대 보이세요? 아직도 아주 튼튼해요. 물론 이번엔 물건을 잔뜩 쌓아 두지 않았답니다!"

var inventory: RefCounted
var player: Node2D
var page := Page.CLOSED
var visited := false
var _customer_name := ""
var _conversation := Conversation.GREETING
var _hoe_page := 0
var _hoe_answer := 0
var _bench_greeting := false
var _daily_line := WELCOME_LINE
var category: int = -1
var selected := ""
var amount := 1
var selling_all := false
var next_trade_ms := 0
var coin_tween: Tween
var slots: Dictionary[String, Button]:
	get:
		return catalog_view.slots

@onready var header = %Header
@onready var trade_tabs = %Header.get_node("%TradeTabs")
@onready var catalog_view = %Catalog
@onready var detail_view = %ProductDetail
@onready var controls = %Actions
@onready var greeting_center_y: float = %GreetingBubble.get_rect().get_center().y

func configure(model: RefCounted, actor: Node2D, request: ShopOrder) -> void:
	first_order = request
	resized.connect(_fit_dialogue)
	_fit_dialogue()
	%WoodRequest.pressed.connect(_wood_request_pressed)
	%DeliverOrder.pressed.connect(_deliver_order)
	%HoeLesson.pressed.connect(_hear_hoe_lesson)
	%AcceptHoeLesson.pressed.connect(_accept_hoe_lesson)
	for answer in HOE_ANSWERS.size():
		_hoe_answer_button(answer).pressed.connect(_answer_hoe.bind(answer))
	inventory = model
	player = actor
	catalog_view.offer_selected.connect(_select)
	catalog_view.get_node("%ListScroll").get_v_scroll_bar().custom_minimum_size.x = 10
	%DetailScroll.get_v_scroll_bar().custom_minimum_size.x = 8
	%BuyMenu.pressed.connect(_open_trade.bind(Page.BUY))
	%SellMenu.pressed.connect(_open_trade.bind(Page.SELL))
	trade_tabs.get_node("%BuyTab").pressed.connect(_open_trade.bind(Page.BUY))
	trade_tabs.get_node("%SellTab").pressed.connect(_open_trade.bind(Page.SELL))
	%ReturnToBuy.pressed.connect(_open_trade.bind(Page.BUY))
	%Leave.pressed.connect(_leave)
	header.get_node("%Close").pressed.connect(_back)
	controls.get_node("%Quantity/%Less").pressed.connect(_adjust.bind(-1))
	controls.get_node("%Quantity/%More").pressed.connect(_adjust.bind(1))
	controls.get_node("%Quantity/%Max").pressed.connect(_set_max)
	controls.get_node("%SellAll").pressed.connect(_toggle_sell_all)
	controls.get_node("%Submit").pressed.connect(_submit)
	inventory.changed.connect(_inventory_changed)
	inventory.progression.changed.connect(_inventory_changed)
	var categories = catalog_view.get_node("%Tabs")
	categories.add_theme_constant_override("h_separation", 1)
	categories.configure(CATALOG.buy_categories, &"RecipeTab")
	categories.category_chosen.connect(_choose_category)

func _notification(what: int) -> void:
	if what != NOTIFICATION_TRANSLATION_CHANGED or not is_node_ready():
		return
	if page in [Page.BUY, Page.SELL]:
		_refresh()
	elif page == Page.TALK:
		_greeting()

func _input(event: InputEvent) -> void:
	if player == null or event.is_echo():
		return
	if page != Page.CLOSED and event.is_action_pressed("cancel_work"):
		get_viewport().set_input_as_handled()
		if page in [Page.BUY, Page.SELL]:
			_back()
		elif page == Page.TALK:
			_leave()

var ui_scale := 1.0

func _fit_dialogue() -> void:
	var dialogue: Control = %Dialogue
	var width := minf(526, (size.x - 24) / ui_scale)
	var height := 214 if width < 450 else 138
	dialogue.scale = Vector2.ONE * ui_scale
	dialogue.offset_left = (size.x - width * ui_scale) * 0.5
	dialogue.offset_right = dialogue.offset_left + width - size.x
	dialogue.offset_top = -12 - height * ui_scale
	dialogue.offset_bottom = dialogue.offset_top + height
	if page == Page.TALK:
		_greeting()

func _say(line: String, face: Mood) -> void:
	var label: Label = %Speech
	var bubble: Control = label.get_parent()
	label.language = DialogueWrap.language()
	label.text = line
	var padding := Vector2(label.offset_left - label.offset_right, label.offset_top - label.offset_bottom)
	var panel_width: float = %Dialogue.size.x
	var right_margin := 32 if panel_width < 550 else 246
	var room := panel_width - bubble.position.x - right_margin
	# 줄 수를 유지하는 가장 좁은 폭으로 말풍선을 맞춰 마지막 줄에 몇 글자만 남지 않게 한다.
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	var text_width := DialogueWrap.balanced_width(line, font, font_size, room - padding.x - 1)
	bubble.size.x = minf(room, text_width + padding.x + 1)
	# 라벨 폭이 아직 갱신되지 않았을 수 있으므로 실제 줄 수로 높이를 직접 계산한다.
	var lines := DialogueWrap.line_count(line, font, font_size, bubble.size.x - padding.x)
	var spacing := label.get_theme_constant("line_spacing")
	bubble.size.y = ceilf(lines * (font.get_height(font_size) + spacing) - spacing) + padding.y
	# 이전 대사의 최소 높이가 남아 라벨이 말풍선 밖으로 늘어나지 않도록 새 대사 기준으로 다시 맞춘다.
	label.set_deferred("size", bubble.size - padding)
	bubble.position.y = maxf(12, roundf(greeting_center_y - bubble.size.y / 2.0))
	%Portrait.texture = portrait_for(face)

static func portrait_for(face: Mood) -> AtlasTexture:
	var sheet: Texture2D = PORTRAITS
	var region := AtlasTexture.new()
	region.atlas = sheet
	var frame_width := sheet.get_width() / 4
	region.region = Rect2(face * frame_width, 0, frame_width, sheet.get_height())
	return region

func _choices(enabled: bool) -> void:
	var confirming := _conversation in [Conversation.HOE_LESSON, Conversation.HOE_FOLLOWUP]
	var answering := _conversation == Conversation.HOE_FOLLOWUP
	%AcceptHoeLesson.text = tr("네, 써 볼게요.") if _hoe_page == HOE_LESSON_LINES.size() - 1 else tr("다음")
	for answer in HOE_ANSWERS.size():
		var button := _hoe_answer_button(answer)
		button.text = tr(HOE_ANSWERS[answer])
		button.visible = enabled and answering
	# 호미 사용감 대답 세 줄은 구매·판매 줄까지 내려 쌓고, 닫기 단추와 겹치지 않게 그동안 숨긴다. Esc로는 나갈 수 있다.
	%Requests.offset_bottom = -14.0 if answering else -44.0
	%Requests.offset_top = %Requests.offset_bottom - 24.0
	%Choices.visible = enabled and not answering
	%BuyMenu.visible = not confirming
	%SellMenu.visible = not confirming
	%AcceptHoeLesson.visible = confirming and not answering
	%Leave.visible = enabled and not answering
	%DeliverOrder.visible = enabled and not confirming and (first_order.active(inventory) or first_order.wood_active(inventory))
	%HoeLesson.visible = enabled and not confirming and first_order.can_offer_hoe_lesson(inventory)
	var overlap := first_order.active(inventory) and first_order.wood_active(inventory)
	%WoodRequest.visible = enabled and not confirming and (overlap or first_order.can_accept_at_counter(inventory))
	%WoodRequest.text = tr("목재 %d개 건네기") % ShopOrder.WOOD_GOAL if overlap else tr("작업대 수리 맡기")
	%WoodRequest.disabled = overlap and first_order.wood_in_bag(inventory) < ShopOrder.WOOD_GOAL
	if %DeliverOrder.visible:
		_present_order() if first_order.active(inventory) else _present_wood_order()
	if enabled and answering:
		%HoeAnswerSoil.grab_focus()
	elif enabled and confirming:
		%AcceptHoeLesson.grab_focus()
	elif %HoeLesson.visible:
		%HoeLesson.grab_focus()
	elif enabled:
		%BuyMenu.grab_focus()

func _present_order() -> void:
	var count := first_order.count_items(first_order.basket(inventory))
	var crop: Resource = inventory.catalog[first_order.seed_id()].crop
	var crop_name := tr(crop.display_name)
	%DeliverOrder.disabled = count < ShopOrder.QUANTITY
	if count == ShopOrder.QUANTITY:
		%DeliverOrder.text = tr(first_order.terms.handover) % ShopOrder.QUANTITY
		_say(tr("어머, 제가 부탁드린 거죠? 어디 한번 볼까요?"), Mood.HAPPY)
	else:
		%DeliverOrder.text = tr("%s 건네기 %d/%d") % [crop_name, count, ShopOrder.QUANTITY]
		var line := tr("이제 하나만 더 있으면 되겠네요! 거의 다 왔어요.") if count == ShopOrder.QUANTITY - 1 else tr("어서 오세요! 농사는 잘되어 가세요? 주문은 천천히 가져다주셔도 괜찮아요.")
		_say(line, Mood.NEUTRAL)

# 망가진 작업대를 고칠 목재 의뢰. 가방의 목재가 모자라면 다음 할 일을 안내하고 건네기를 막는다.
func _present_wood_order() -> void:
	var count := first_order.wood_in_bag(inventory)
	var ready := count == ShopOrder.WOOD_GOAL
	%DeliverOrder.disabled = not ready
	if ready:
		%DeliverOrder.text = tr("목재 %d개 건네기") % ShopOrder.WOOD_GOAL
		_say(tr("목재 가져오셨어요? 이거면 다리를 새로 달고도 남겠어요!"), Mood.HAPPY)
		return
	%DeliverOrder.text = tr("목재 건네기 %d/%d") % [count, ShopOrder.WOOD_GOAL]
	if not first_order.has_chopping_tool(inventory) and count == 0:
		_say(tr("나무는 손도끼로 베면 돼요. 손도끼는 나뭇가지랑 돌멩이로 만들 수 있대요!"), Mood.WORRIED)
	else:
		_say(tr("목재가 %d개 더 필요해요. 그동안 물건은 바닥에 내려놨으니 걱정 마세요!") % (ShopOrder.WOOD_GOAL - count), Mood.NEUTRAL)

func _customer() -> String:
	return _customer_name if not _customer_name.is_empty() else tr("농부")

func _wood_request_pressed() -> void:
	if page != Page.TALK:
		return
	if first_order.accept_at_counter(inventory):
		wood_accepted.emit()
		_choices(true)
		_say(tr("실은 가게 작업대 다리 하나가 우지끈 부러졌지 뭐예요. 혹시 목재 다섯 개만 구해 주실 수 있을까요?"), Mood.WORRIED)
	elif first_order.wood_active(inventory):
		_deliver_wood()

func _deliver_wood() -> void:
	if inventory.fulfill_wood_request(first_order) > 0:
		_conversation = Conversation.WOOD_THANKS
		_choices(true)
		_greeting()
		order_filled.emit()
		%Chime.play()

func _deliver_order() -> void:
	if page != Page.TALK:
		return
	if not first_order.active(inventory) and first_order.wood_active(inventory):
		_deliver_wood()
		return
	if inventory.fulfill_shop_order(first_order) > 0:
		# 감사 인사만 하고 대화를 닫는다. 다음 부탁은 머리 위 느낌표를 보고 다시 말을 걸면 듣는다.
		_conversation = Conversation.THANKS
		_greeting()
		order_filled.emit()
		%Chime.play()
		_close(THANKS_HOLD)

func _hear_hoe_lesson() -> void:
	if page == Page.TALK and first_order.can_offer_hoe_lesson(inventory):
		_conversation = Conversation.HOE_LESSON
		_hoe_page = 0
		_greeting()
		_choices(true)

func _accept_hoe_lesson() -> void:
	if page != Page.TALK:
		return
	match _conversation:
		Conversation.HOE_LESSON:
			if _hoe_page < HOE_LESSON_LINES.size() - 1:
				_hoe_page += 1
			elif not first_order.start_hoe_lesson(inventory):
				return
			else:
				_conversation = Conversation.HOE_ACCEPTED
		_:
			return
	_greeting()
	_choices(true)

func _hoe_answer_button(answer: int) -> Button:
	return [%HoeAnswerSoil, %HoeAnswerEasier, %HoeAnswerHand][answer]

func _answer_hoe(answer: int) -> void:
	if page != Page.TALK or _conversation != Conversation.HOE_FOLLOWUP:
		return
	_hoe_answer = answer
	first_order.acknowledge_hoe_followup()
	_conversation = Conversation.HOE_REPORTED
	_greeting()
	_choices(true)

func _greeting() -> void:
	if _conversation == Conversation.THANKS:
		_say(tr("와, 정말 싱싱하네요! 앞으로 %s님 농장에 자주 부탁드려야겠어요.") % _customer(), Mood.HAPPY)
	elif _conversation == Conversation.HOE_LESSON:
		var line := tr(HOE_LESSON_LINES[_hoe_page])
		_say(line % _customer() if line.contains("%s") else line, Mood.SURPRISED if _hoe_page == 2 else Mood.NEUTRAL)
	elif _conversation == Conversation.HOE_ACCEPTED:
		var line := tr("역시 농부님께 직접 묻는 게 제일이네요!\n다음에 들르시면 꼭 이야기해 주세요.")
		if inventory.quantity("hoe") == 0:
			line += "\n" + tr("호미는 가게에도 있고,\n제작대에서 직접 만드셔도 돼요.")
		_say(line, Mood.HAPPY)
	elif _conversation == Conversation.HOE_FOLLOWUP:
		_say(tr("그래서 호미는 어떠셨어요?\n손으로 뽑을 때보다 편하던가요?"), Mood.NEUTRAL)
	elif _conversation == Conversation.HOE_REPORTED:
		_say(tr(HOE_REACTIONS[_hoe_answer]) + "\n" + tr("이제 손님이 물어보셔도\n모르는 척 안 해도 되겠네요. 헤헤."), Mood.HAPPY)
	elif _conversation == Conversation.WOOD_THANKS:
		_say(tr("덕분에 작업대를 버리지 않아도 되겠네요. 정말 고마워요, %s님!") % _customer(), Mood.HAPPY)
	elif first_order.active(inventory):
		_present_order()
	elif first_order.wood_active(inventory):
		_present_wood_order()
	elif _bench_greeting:
		_say(tr(REPAIRED_BENCH_LINE), Mood.HAPPY)
	elif visited:
		_say(tr(_daily_line), Mood.NEUTRAL if _daily_line == WELCOME_LINE else Mood.HAPPY)
	else:
		_say(tr("처음 뵙네요. 반가워요!\n이 마을에서 농사를 시작하셨나요?"), Mood.SURPRISED)

## 다시 찾아온 손님에게 하는 인사 후보. 작업대를 고친 뒤에는 수리 이야기도 섞는다.
static func revisit_lines(repaired: bool) -> Array:
	return [WELCOME_LINE] + DAILY_LINES + (REPAIRED_DAILY_LINES if repaired else [])

func _enter(customer_name := "") -> void:
	_customer_name = customer_name
	_conversation = Conversation.GREETING
	page = Page.ENTERING
	player.shop_open = true
	player.refresh_visual()
	%Trade.hide()
	%Dialogue.hide()
	_choices(false)
	show()
	color.a = 0
	var dim := create_tween()
	dim.tween_property(self, "color:a", 0.18, 0.25)
	await dim.finished
	if first_order.has_hoe_followup():
		_conversation = Conversation.HOE_FOLLOWUP
	# 고친 작업대는 수리 뒤 첫 방문에 꼭 자랑하고, 이후에는 가끔 인사에 섞는다.
	_bench_greeting = first_order.wood_delivered(inventory) and (not first_order.repair_remarked or randi() % 3 == 0)
	if _bench_greeting:
		first_order.repair_remarked = true
	# 크기·언어가 바뀌어 인사를 다시 그려도 같은 이야기가 남도록 들어올 때 정한다.
	var lines := revisit_lines(first_order.wood_delivered(inventory))
	lines.erase(_daily_line)
	_daily_line = lines.pick_random()
	_greeting()
	visited = true
	%Dialogue.show()
	%Dialogue.self_modulate.a = 0
	%Speech.modulate.a = 0
	%Portrait.modulate.a = 0
	var greet := create_tween()
	greet.tween_property(%Portrait, "modulate:a", 1.0, 0.16)
	greet.tween_property(%Dialogue, "self_modulate:a", 1.0, 0.12)
	greet.parallel().tween_property(%Speech, "modulate:a", 1.0, 0.12)
	await greet.finished
	page = Page.TALK
	_choices(true)

func _leave() -> void:
	if page != Page.TALK:
		return
	_say(tr("다음에 또 들러 주세요!"), Mood.HAPPY)
	await _close(0.5)

## 마지막 대사를 hold초 보여 준 뒤 대화창을 닫는다. 닫히는 동안에는 선택지를 숨기고 입력을 받지 않는다.
func _close(hold: float) -> void:
	page = Page.LEAVING
	_choices(false)
	var fade := create_tween()
	fade.tween_interval(hold)
	fade.tween_property(self, "modulate:a", 0.0, 0.25)
	await fade.finished
	hide()
	modulate.a = 1
	page = Page.CLOSED
	player.shop_open = false
	player.refresh_visual()
	conversation_closed.emit()

func _back() -> void:
	if page not in [Page.BUY, Page.SELL]:
		return
	selling_all = false
	_conversation = Conversation.GREETING
	page = Page.TALK
	color.a = 0.18
	%Trade.hide()
	%Dialogue.show()
	_greeting()
	_choices(true)

func _open_trade(target: Page) -> void:
	if page not in [Page.TALK, Page.BUY, Page.SELL]:
		return
	trade_tabs.get_node("%BuyTab").set_pressed_no_signal(target == Page.BUY)
	trade_tabs.get_node("%SellTab").set_pressed_no_signal(target == Page.SELL)
	if page == target:
		return
	page = target
	color.a = 0.30
	%Dialogue.hide()
	%Trade.show()
	catalog_view.get_node("%Tabs").visible = page == Page.BUY
	_choose_category(category if CATALOG.buy_categories.has(category) else CATALOG.buy_categories.keys()[0])
	if page == Page.BUY:
		trade_tabs.get_node("%BuyTab").grab_focus()
	elif selected.is_empty():
		%ReturnToBuy.grab_focus()
	else:
		trade_tabs.get_node("%SellTab").grab_focus()

func _choose_category(kind: int) -> void:
	category = kind
	catalog_view.get_node("%ListScroll").scroll_vertical = 0
	selected = ""
	amount = 1
	selling_all = false
	catalog_view.get_node("%Tabs").select(kind)
	_refresh()

func _inventory_changed() -> void:
	if page == Page.TALK and first_order.active(inventory):
		_present_order()
	if page in [Page.BUY, Page.SELL]:
		_refresh()

func refresh_seed_order(_season: String) -> void:
	if page == Page.BUY and category == CATALOG.Item.Kind.SEED:
		_refresh()

func _refresh() -> void:
	var available: Array[String] = []
	for id: String in inventory.catalog:
		var item: Resource = inventory.catalog[id]
		if page == Page.BUY and CATALOG.category_for(item) == category and CATALOG.offers(item):
			available.append(id)
		elif page == Page.SELL and inventory.quantity(id) > 0 and CATALOG.accepts_sale(item):
			available.append(id)
	if page == Page.BUY and category == CATALOG.RECIPES:
		for recipe in inventory.progression.recipes.values():
			if recipe.listed_in_shop and (recipe.available or inventory.progression.learned.has(recipe.id)):
				available.append(recipe.id)
	if page == Page.BUY and category == CATALOG.Item.Kind.SEED:
		var preferred: PackedStringArray = CATALOG.seasonal_seed_order.get(player.grid.season_id, PackedStringArray())
		for i in range(preferred.size() - 1, -1, -1):
			if available.has(preferred[i]):
				available.erase(preferred[i])
				available.push_front(preferred[i])
	if selected not in available:
		selling_all = false
		selected = available[0] if not available.is_empty() else ""
		amount = 1
	catalog_view.show_offers(available, inventory, page == Page.BUY, SHOP_ICONS)
	%Empty.visible = available.is_empty() and page == Page.SELL
	%Details.visible = not available.is_empty()
	%Divider.visible = not available.is_empty()
	%Content.visible = not %Empty.visible
	%Actions.visible = not %Empty.visible
	%ReturnToBuy.visible = page == Page.SELL
	%EmptyHint.text = tr("판매할 수 있는 물건이 없습니다.") if page == Page.SELL else tr("구매할 수 있는 품목이 없습니다.")
	_show_details()

func _select(id: String) -> void:
	%DetailScroll.scroll_vertical = 0
	selected = id
	amount = 1
	selling_all = false
	_show_details()

func _limit() -> int:
	if selected.is_empty():
		return 0
	if page == Page.SELL:
		return inventory.quantity(selected)
	if not inventory.can_purchase(selected):
		return 0
	if inventory.progression.recipes.has(selected):
		return 1
	var item: Resource = inventory.catalog[selected]
	return mini(inventory.available(selected), floori(float(inventory.money) / item.buy_price))

func _adjust(step: int) -> void:
	if page != Page.BUY:
		return
	amount = clampi(amount + step, 1, maxi(1, _limit()))
	_show_details()

func _set_max() -> void:
	if page != Page.BUY:
		return
	amount = maxi(1, _limit())
	_show_details()

func _show_details() -> void:
	var recipe: Resource = inventory.progression.recipes.get(selected)
	var item: Resource = recipe.product if recipe else inventory.catalog.get(selected)
	var limit := _limit()
	if page == Page.SELL:
		amount = limit if selling_all else 1
	else:
		amount = clampi(amount, 1, maxi(1, limit))
	header.get_node("%Funds").text = tr("%d원") % inventory.money
	for id in slots:
		slots[id].set_pressed_no_signal(selected == id)
	if item == null:
		return
	detail_view.show_item(item, inventory, SHOP_ICONS.get(item.id, item.icon), selected if page == Page.BUY else "")
	var learned: bool = recipe != null and inventory.progression.learned.has(selected)
	detail_view.show_recipe(recipe, inventory, learned)
	if recipe:
		MaterialList.populate(detail_view.get_node("%Ingredients"), inventory, recipe.materials, MaterialList.Mode.REQUIRED)
	var unit: int = recipe.price if recipe else (item.buy_price if page == Page.BUY else item.sell_price)
	var reason := ""
	if page == Page.BUY and not learned:
		reason = inventory.purchase_error(selected, amount)
	controls.present(page == Page.BUY, recipe != null, learned, selling_all, amount, limit, amount * unit, reason)

func _toggle_sell_all() -> void:
	if page == Page.SELL and not selected.is_empty():
		selling_all = not selling_all
		_show_details()

func _submit() -> void:
	if page not in [Page.BUY, Page.SELL] or selected.is_empty() or Time.get_ticks_msec() < next_trade_ms:
		return
	var buying := page == Page.BUY
	var success := false
	if buying:
		success = inventory.purchase(selected, amount)
	else:
		success = inventory.sell({selected: amount})
	if not success:
		_show_details()
		return
	next_trade_ms = Time.get_ticks_msec() + 300
	if page == Page.SELL and selected.is_empty():
		%ReturnToBuy.grab_focus()
	%Chime.play()
	if coin_tween:
		coin_tween.kill()
	header.get_node("%CoinEffect").show()
	header.get_node("%CoinEffect").position.y = 12
	header.get_node("%CoinEffect").modulate.a = 1.0
	coin_tween = create_tween()
	coin_tween.tween_property(header.get_node("%CoinEffect"), "position:y", 1, 0.3)
	coin_tween.parallel().tween_property(header.get_node("%CoinEffect"), "modulate:a", 0.0, 0.3)
	coin_tween.tween_callback(header.get_node("%CoinEffect").hide)
