extends ColorRect

signal conversation_closed
signal workshop_closed
signal plans_requested
signal sale_settled
signal bargain_replied(answer: String, first_delivery: bool)
signal first_order_accepted(answer: String)
signal first_order_declined
signal order_filled(amount_paid: int)

const Portrait := preload("res://features/greeting/portrait_motion.gd")
const ShopOrder := preload("res://features/greeting/shop_order.gd")
var first_order: ShopOrder

const MaterialList := preload("res://features/ui/material_list.gd")
const UiScale := preload("res://features/ui/ui_scale.gd")
const DialogueWrap := preload("res://features/ui/dialogue_wrap.gd")
const CATALOG = preload("res://config/shop/farm_shop.tres")
const PORTRAITS = preload("res://assets/portraits/shopkeeper.png")
enum Page { CLOSED, ENTERING, TALK, BUY, SELL, LEAVING, BARGAIN, BARGAIN_REPLY, BARGAIN_FEEDBACK }
enum Mood { NEUTRAL, HAPPY, SURPRISED, WORRIED }
enum Conversation { GREETING, OFFER, DEFERRED, BOARD_GUIDE }
# 주문 수락 인사는 자동으로 닫고, 납품 후 안내는 직접 넘긴다.
const THANKS_HOLD := 3.0
const BOARD_GUIDE := [
	"싱싱하네요! 고마워요, %s님!",
	"참, 오른쪽 벽에 게시판 보이세요? 저도 거기서 제철 채소를 구해요.",
	"게시판 앞에서 Space를 눌러 보세요. 가게 안에선 B 키로도 열려요!",
]
const SUCCESS_LINES := [
	"좋아요, 그 값에 살게요!",
	"하하, 제가 졌어요! 그 값으로 하죠.",
	"이렇게 싱싱한데, 더 드려야죠!",
	"흥정도 잘하시네요! 그 값에 주세요.",
	"금방 다 팔리겠어요! 제가 살게요.",
]
const REFUSAL_LINES := [
	"아이고, 저도 좀 남겨야죠!",
	"그럼 제가 손해인데요!",
	"조금만 양보해 주세요!",
	"그 가격은 좀 어려워요.",
	"오늘은 이게 최선이에요!",
]
const ResidentLines := preload("res://features/greeting/resident_lines.gd").TEXT
const WELCOME_LINE := "어서 오세요! 오늘은 어떤 걸 찾으세요?"
# 다시 찾아온 손님에게 하는 평소 이야기. 기본 인사와 함께 무작위로 고른다.
const DAILY_LINES := [
	"오늘은 손님보다 물건 정리하는 시간이 더 길었어요.",
	"이장님은 가게에 오시면 꼭 한참 이야기를 하다 가세요.",
	"새로 들어온 씨앗 봉투는 그림부터 예쁘지 않아요? 저도 모르게 자꾸 보게 돼요.",
	"잎채소는 금세 시드니까 손님 눈에 먼저 띄는 자리에 둬요.",
]

var inventory: RefCounted
var player: Node2D
var page := Page.CLOSED
var _workshop := false
var _house_available := false
const Life := preload("res://config/progression/life_catalog.gd")
var visited := false
var _customer_name := ""
var calendar: RefCounted
var _talk_step := 0
var _basket: Dictionary
var _order_sale := false
var _offer_day := 0
var _result_line := ""
var _reply := ""
var _last_bargain_lines: Dictionary[bool, String] = {}
var _base_price := 0
var _offer_price := 0
var _offer_rates: Array[int] = []
var _conversation := Conversation.GREETING
var life: RefCounted
var _daily_line := WELCOME_LINE
const Categories := preload("res://config/item_categories.gd")
@onready var categories = %Categories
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
@onready var speech_padding := Vector2(%Speech.offset_left - %Speech.offset_right, %Speech.offset_top - %Speech.offset_bottom)

func configure(model: RefCounted, actor: Node2D, request: ShopOrder, game_calendar: RefCounted) -> void:
	calendar = game_calendar
	first_order = request
	%Dialogue.get_node("Nameplate/Speaker").text = "상점 주인"
	resized.connect(_fit_dialogue)
	_fit_dialogue()
	%OfferNext.pressed.connect(_advance_talk)
	%FirstOrder.pressed.connect(_accept_first_order.bind("accept"))
	%CautiousOrder.pressed.connect(_accept_first_order.bind("hesitant"))
	%PriceSlider.value_changed.connect(_adjust_offer)
	%CancelSale.pressed.connect(_cancel_sale)
	%AcceptPrice.pressed.connect(_confirm_sale)
	%ThanksReply.pressed.connect(_answer_bargain.bind("thanks"))
	%NeutralReply.pressed.connect(_answer_bargain.bind("neutral"))
	%ComplaintReply.pressed.connect(_answer_bargain.bind("complaint"))
	%DeclineOrder.pressed.connect(_decline_first_order)
	%ReviewOrder.pressed.connect(_review_first_order)
	%TradeMenu.pressed.connect(_open_trade.bind(Page.BUY))
	%DeliverOrder.pressed.connect(_deliver_order)
	inventory = model
	player = actor
	catalog_view.offer_selected.connect(_select)
	catalog_view.get_node("HousePlans").pressed.connect(_request_plans)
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
	controls.get_node("%Bargain").pressed.connect(_submit.bind(true))
	$RecipePopup.confirmed.connect(_resume_purchase)
	inventory.changed.connect(_inventory_changed)
	inventory.progression.changed.connect(_inventory_changed)
	var row: HBoxContainer = header.get_node("Padding/Row")
	row.add_theme_constant_override("separation", 6)
	categories.configure(row, Categories.BUY)
	row.move_child(categories.filter_menu, row.get_node("Wallet").get_index())
	row.pre_sort_children.connect(_fit_trade_header)
	categories.filter_changed.connect(_filter_changed)

func _fit_trade_header() -> void:
	# 잔액이나 번역이 길면 상점 이름만 접어 금액과 조작 영역을 보존한다.
	var title: Label = header.get_node("%Title")
	var row: HBoxContainer = title.get_parent()
	var needed: float = row.get_parent().get_combined_minimum_size().x
	if not title.visible:
		needed += title.get_combined_minimum_size().x + row.get_theme_constant("separation")
	title.visible = needed <= header.size.x

func _notification(what: int) -> void:
	if what != NOTIFICATION_TRANSLATION_CHANGED or not is_node_ready():
		return
	if page in [Page.BUY, Page.SELL]:
		_refresh()
	elif _showing_bargain():
		_show_price()
	elif page == Page.TALK:
		_greeting()

func _gui_input(event: InputEvent) -> void:
	if page != Page.TALK or _conversation != Conversation.BOARD_GUIDE:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and %Dialogue.get_rect().has_point(event.position):
		accept_event()
		_advance_talk()

func _input(event: InputEvent) -> void:
	if $RecipePopup.visible:
		$RecipePopup.handle_input(event)
		return
	if player == null or event.is_echo():
		return
	# 거래 버튼을 더블클릭해도 같은 위치에 나타난 답변을 선택하지 않는다.
	if page == Page.BARGAIN_REPLY and event is InputEventMouseButton and event.double_click:
		get_viewport().set_input_as_handled()
		return
	if page == Page.BARGAIN and event is InputEventKey and event.pressed and event.keycode in [KEY_LEFT, KEY_RIGHT]:
		get_viewport().set_input_as_handled()
		var step := 5 if event.shift_pressed else 1
		%PriceSlider.value += step if event.keycode == KEY_RIGHT else -step
		%AcceptPrice.grab_focus()
		return
	if page != Page.CLOSED and event.is_action_pressed("cancel_work"):
		get_viewport().set_input_as_handled()
		if page in [Page.BUY, Page.SELL]:
			_back()
		elif page == Page.BARGAIN:
			_cancel_sale()
		elif page == Page.TALK:
			_leave()

var ui_scale := 1.0

func _showing_bargain() -> bool:
	return page in [Page.BARGAIN, Page.BARGAIN_REPLY, Page.BARGAIN_FEEDBACK]

func _fit_dialogue() -> void:
	var dialogue: Control = %Dialogue
	var screen := UiScale.safe_area(get_viewport(), get_window())
	UiScale.center($RecipePopup/Frame, screen, ui_scale)
	%GreetingBubble.visible = not _showing_bargain()
	var width := minf(526, (screen.size.x - 24) / ui_scale)
	var height := 196 if width < 450 else 176
	dialogue.scale = Vector2.ONE * ui_scale
	dialogue.size = Vector2(width, height)
	%Portrait.offset_top = maxf(12, height - 36 - %Portrait.size.x)
	dialogue.global_position = Vector2(screen.get_center().x - width * ui_scale * 0.5, screen.end.y - 12 - height * ui_scale).round()
	if _showing_bargain():
		dialogue.get_node("Page/Rule").hide()
		_show_price()
	elif page == Page.TALK:
		_greeting()

func _say(line: String, face: Mood, closing := false) -> void:
	var label: Label = %Speech
	var bubble: Control = label.get_parent()
	label.language = DialogueWrap.language()
	label.text = line
	var panel_width: float = %Dialogue.size.x
	var right_margin := 46.0
	var room := panel_width - bubble.position.x - right_margin
	# 줄 수를 유지하는 가장 좁은 폭으로 본문을 맞춰 마지막 줄에 몇 글자만 남지 않게 한다.
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	var text_width := DialogueWrap.balanced_width(line, font, font_size, room - speech_padding.x - 1)
	bubble.size.x = minf(room, text_width + speech_padding.x + 1)
	# 라벨 폭이 아직 갱신되지 않았을 수 있으므로 실제 줄 수로 높이를 직접 계산한다.
	var lines := DialogueWrap.line_count(line, font, font_size, bubble.size.x - speech_padding.x)
	var spacing := label.get_theme_constant("line_spacing")
	bubble.size.y = ceilf(lines * (font.get_height(font_size) + spacing) - spacing) + speech_padding.y
	# 언어나 창 크기가 연달아 바뀌어도 씬에 지정된 안쪽 여백으로 되돌린다.
	label.set_deferred("size", bubble.size - speech_padding)
	# 한 줄 24px, 줄 사이 4px에 구분선 위아래와 하단 여백을 더한다.
	var rows := 2
	if _conversation == Conversation.DEFERRED:
		rows = 3
	elif _conversation == Conversation.BOARD_GUIDE:
		rows = 1
	elif _conversation == Conversation.OFFER:
		rows = 1 if _talk_step < 2 else 3
	var footer := 10 if closing else 50 + (rows - 1) * 28
	%Dialogue.get_node("Page/Rule").visible = not closing
	%Dialogue.get_node("Page/Rule").offset_top = 10 - footer
	%Dialogue.get_node("Page/Rule").offset_bottom = 12 - footer
	bubble.position.y = maxf(11, roundf((%Dialogue.size.y - footer + 10 - bubble.size.y) * 0.5))
	%Portrait.texture = portrait_for(face)

static func portrait_for(face: Mood) -> AtlasTexture:
	return Portrait.face(PORTRAITS, face)

func _choices(enabled: bool) -> void:
	var deciding := enabled and _conversation == Conversation.OFFER
	var guiding := enabled and _conversation == Conversation.BOARD_GUIDE
	var show_answers := deciding and _talk_step == 2
	var ready := enabled and first_order.ready_to_deliver(inventory)
	%Leave.visible = enabled
	%BargainChoices.visible = _showing_bargain()
	%OrderChoices.visible = deciding or guiding
	%OfferNext.visible = not show_answers
	%FirstOrder.visible = show_answers
	%CautiousOrder.visible = show_answers
	%DeclineOrder.visible = show_answers
	%DeliveryChoices.visible = ready
	%Choices.visible = enabled and not deciding and not guiding and not ready
	%ReviewOrder.visible = enabled and _conversation == Conversation.DEFERRED
	if deciding or guiding:
		var action: Button = %FirstOrder if show_answers else %OfferNext
		action.grab_focus()
	elif ready:
		%DeliverOrder.grab_focus()
	elif enabled:
		%BuyMenu.grab_focus()

func _present_order() -> void:
	var count := first_order.count_items(first_order.basket(inventory))
	if count == ShopOrder.QUANTITY:
		var crop: Resource = inventory.catalog[ShopOrder.CROP_ID]
		%DeliveryIcon.texture = crop.icon
		%DeliveryAmount.text = "%s × %d" % [tr(crop.display_name), count]
		_say(tr("어머, 이 싱싱한 것 좀 봐요! 이 정도면 내놓자마자 동나겠어요."), Mood.HAPPY)
	else:
		var line := tr("한 포기만 더 있으면 돼요. 이만큼 싱싱하면 제값 받겠어요!") if count == ShopOrder.QUANTITY - 1 else tr("시금치는 천천히 가져오세요. 세 포기 모이면 그때 뵐게요!")
		_say(line, Mood.NEUTRAL)

func _customer() -> String:
	# 긴 이름은 저장된 원문을 유지하고, 좁은 본문에서는 호칭만 쓴다.
	return _customer_name if 0 < _customer_name.length() and _customer_name.length() <= 8 else tr("농부")

func _decline_first_order() -> void:
	if page != Page.TALK or _conversation != Conversation.OFFER:
		return
	_conversation = Conversation.DEFERRED
	first_order.declined = true
	first_order_declined.emit()
	_say(tr("네! 마음이 바뀌시면 언제든 말씀해 주세요."), Mood.NEUTRAL)
	_choices(true)

func _review_first_order() -> void:
	if page != Page.TALK or _conversation != Conversation.DEFERRED:
		return
	_conversation = Conversation.OFFER
	_greeting()
	_choices(true)

func _advance_talk() -> void:
	if page != Page.TALK or not %OfferNext.is_visible_in_tree():
		return
	if _conversation == Conversation.BOARD_GUIDE and _talk_step == BOARD_GUIDE.size() - 1:
		_close(0.0)
		return
	_talk_step += 1
	_greeting()
	_choices(true)

func _accept_first_order(answer: String) -> void:
	if page != Page.TALK or _conversation != Conversation.OFFER or _talk_step != 2:
		return
	first_order.accepted = true
	first_order.declined = false
	if answer == "hesitant":
		_say(tr("걱정 마세요. 시금치 세 포기만 천천히 준비해 주세요."), Mood.NEUTRAL, true)
	else:
		_say(tr("역시 부탁드리길 잘했네요! 시금치 기다리고 있을게요."), Mood.HAPPY, true)
	_close(THANKS_HOLD)
	first_order_accepted.emit(answer)

func _deliver_order() -> void:
	if page != Page.TALK or not %DeliveryChoices.visible or not first_order.ready_to_deliver(inventory):
		return
	_begin_sale(first_order.basket(inventory), true)

func _begin_sale(items: Dictionary, delivery: bool) -> void:
	if not inventory.can_bargain(items):
		return
	_basket = items.duplicate()
	_order_sale = delivery
	_offer_day = calendar.elapsed_days
	_base_price = first_order.price(inventory, items) if delivery else inventory.sale_quote(items)
	_prepare_prices()
	page = Page.BARGAIN
	%Trade.hide()
	%Dialogue.show()
	_choices(false)
	_fit_dialogue()
	%AcceptPrice.grab_focus()

# 올림 후 같은 금액은 첫 인상률만 남겨 한 칸 이동할 때마다 금액이 바뀌게 한다.
func _prepare_prices() -> void:
	_offer_rates.clear()
	var previous := -1
	for rate in range(CATALOG.markup_limit() + 1):
		var total: int = inventory.offer_total(_base_price, rate, _order_sale)
		if total != previous:
			_offer_rates.append(rate)
			previous = total
	%PriceSlider.set_value_no_signal(0)
	%PriceSlider.max_value = _offer_rates.size() - 1
	%PriceSlider.tick_count = _offer_rates.size() if _offer_rates.size() <= 25 else 0

func _selected_rate() -> int:
	return _offer_rates[int(%PriceSlider.value)]

func _adjust_offer(_value: float) -> void:
	if page == Page.BARGAIN:
		_show_price()

func _show_price() -> void:
	var item: Resource = inventory.catalog[ShopOrder.CROP_ID if _order_sale else _basket.keys().front()]
	%CropIcon.texture = item.icon
	%CropName.text = "%s × %d" % [tr(item.display_name), first_order.count_items(_basket)]
	%BasePrice.text = tr("기본가 %d원") % _base_price
	var rate := _selected_rate()
	var choosing := page == Page.BARGAIN
	%Adjust.visible = choosing
	%Deal.visible = choosing
	%AcceptPrice.text = tr("납품 확정") if _order_sale else tr("거래하기")
	var show_risk := choosing and rate > 0 and not _order_sale
	%SaleDone.visible = not choosing or show_risk
	%BargainReplies.visible = page == Page.BARGAIN_REPLY
	%BottomRule.visible = page != Page.BARGAIN_FEEDBACK
	%CropIcon.custom_minimum_size = Vector2(28, 28) if page == Page.BARGAIN_REPLY else Vector2(48, 48)
	if choosing:
		_offer_price = inventory.offer_total(_base_price, rate, _order_sale)
		var maximum: int = inventory.offer_total(_base_price, _offer_rates.back(), _order_sale)
		%MinPrice.text = tr("%d원") % _base_price
		%MaxPrice.text = tr("%d원") % maximum
		# 차액이 나타나거나 자릿수가 바뀌어도 상품과 동전은 움직이지 않는다.
		var gain := "+" + tr("%d원") % (maximum - _base_price)
		%Quote.custom_minimum_size.x = (
			%Coin.get_combined_minimum_size().x + 2 * %Quote.get_theme_constant("separation")
			+ _price_width(%OfferTotal, %MaxPrice.text) + _price_width(%Extra, gain)
		)
	else:
		%Quote.custom_minimum_size.x = 0
	%OfferTotal.text = tr("%d원") % _offer_price
	var difference := _offer_price - _base_price
	var accepted := difference > 0
	%SaleDone.get_node("Check").visible = not choosing and accepted
	%Receipt.theme_type_variation = &"OfferGain" if not choosing and accepted else &"OfferDeclined"
	if show_risk:
		%Receipt.text = tr("실패 시 %d원") % inventory.failed_bargain_total(_base_price, rate)
	elif not choosing:
		if accepted:
			%Receipt.text = tr("흥정 성공")
		else:
			%Receipt.text = tr("기본가 판매") if _order_sale else tr("흥정 실패")
	# 정산 후 기본가는 차감이 발생한 경우에만 비교용으로 남긴다.
	%BasePrice.visible = not choosing and difference < 0
	%Extra.visible = difference != 0
	%Extra.theme_type_variation = &"OfferGain" if accepted else &"OfferDeclined"
	%Extra.text = ("+" if accepted else "-") + tr("%d원") % absi(difference)
	# 긴 품명과 큰 금액은 실수령액과 차액을 우선한다.
	if %BasePrice.visible and %CropName.get_parent().get_minimum_size().x > _bargain_width():
		%BasePrice.hide()
	if page == Page.BARGAIN_REPLY:
		%ThanksReply.text = tr("잘 쳐 주셔서 고마워요!") if accepted else tr("괜찮아요. 늘 사 주셔서 고마워요!")
		%ComplaintReply.text = tr("겨우 그만큼 더 주시는 거예요?") if accepted else tr("다른 데서 팔 걸 그랬네요.")
		_react(tr(_result_line), Mood.HAPPY if accepted else Mood.WORRIED)
	elif page == Page.BARGAIN_FEEDBACK:
		match _reply:
			"thanks": _react(tr("다음에도 좋은 물건 부탁해요!"), Mood.HAPPY)
			"neutral": _react(tr("다음에 또 봬요!"), Mood.NEUTRAL)
			"complaint": _react(tr("저도 나름 신경 쓴 건데요…"), Mood.WORRIED)
	else:
		_show_reaction(rate)

func _price_width(label: Label, amount: String) -> float:
	return ceilf(label.get_theme_font("font").get_string_size(amount, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x)

func _show_reaction(effective: int) -> void:
	if effective == 0:
		if _order_sale or life == null:
			_react(tr("얼마면 될까요?"), Mood.HAPPY)
			return
		var previous: int = life.bargains_today()
		var level: int = life.affinity.level("shopkeeper")
		var face := Mood.HAPPY
		if level != 5 and previous >= 3:
			face = Mood.WORRIED
		elif level == 1 or (level != 5 and previous == 2):
			face = Mood.NEUTRAL
		_react(tr(life.bargain_opening()), face)
	elif effective <= 5:
		_react(tr("오, 그 정도면 좋죠!"), Mood.HAPPY)
	elif effective <= 10:
		_react(tr("계산 좀 해 볼게요."), Mood.NEUTRAL)
	elif effective <= 15:
		_react(tr("어머, 그만큼이요?"), Mood.SURPRISED)
	else:
		_react(tr("그럼 남는 게 없겠어요…"), Mood.WORRIED)

# 정산 때 한 번 고르고 창 크기나 언어가 바뀌어도 같은 대사를 표시한다.
func _bargain_line(accepted: bool, personal := "") -> String:
	if not personal.is_empty() and _last_bargain_lines.get(accepted, "") != personal:
		_last_bargain_lines[accepted] = personal
		return personal
	var choices := (SUCCESS_LINES if accepted else REFUSAL_LINES).duplicate()
	choices.erase(_last_bargain_lines.get(accepted, ""))
	var line: String = choices.pick_random()
	_last_bargain_lines[accepted] = line
	return line

func _bargain_width() -> float:
	return %Dialogue.size.x - %BargainChoices.offset_left + %BargainChoices.offset_right

func _react(line: String, face: Mood) -> void:
	var label: Label = %Reaction
	label.language = DialogueWrap.language()
	label.text = line
	var bubble: PanelContainer = label.get_parent()
	var room := _bargain_width() - bubble.get_theme_stylebox("panel").get_minimum_size().x
	if %SaleDone.visible:
		room -= %SaleDone.get_combined_minimum_size().x + bubble.get_parent().get_theme_constant("separation")
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	label.custom_minimum_size.x = DialogueWrap.balanced_width(line, font, font_size, room - 1) + 1
	if page == Page.BARGAIN_REPLY:
		var wrapped := DialogueWrap.line_count(line, font, font_size, label.custom_minimum_size.x) > 1
		for reply: Button in %BargainReplies.get_children():
			reply.custom_minimum_size.y = 18 if wrapped else 24
	%Portrait.texture = portrait_for(face)

func _sale_valid() -> bool:
	if calendar.elapsed_days != _offer_day or not inventory.can_bargain(_basket):
		return false
	return not _order_sale or (first_order.active(inventory) and first_order.basket(inventory) == _basket)

func _cancel_sale() -> void:
	if page == Page.BARGAIN:
		_return_from_sale()

func _return_from_sale() -> void:
	page = Page.TALK
	_fit_dialogue()
	_choices(true)
	if not _order_sale:
		var previous := selected
		_open_trade(Page.SELL)
		if slots.has(previous):
			selected = previous
			_show_details()

func _confirm_sale() -> void:
	if page != Page.BARGAIN:
		return
	if not _sale_valid():
		_cancel_sale()
		return
	var rate := _selected_rate()
	var regular_bargain := rate > 0 and not _order_sale and life != null
	var adjustment: int = life.bargain_adjustment() if regular_bargain else 0
	var paid: int = inventory.settle_shop_sale(_basket, rate, first_order if _order_sale else null, adjustment)
	if paid <= 0:
		_cancel_sale()
		return
	next_trade_ms = Time.get_ticks_msec() + 300
	if _workshop:
		sale_settled.emit()
	if not _order_sale:
		%Chime.play()
	if rate > 0:
		_offer_price = paid
		var personal: String = life.bargain(rate, paid > _base_price) if regular_bargain else ""
		_result_line = _bargain_line(paid > _base_price, personal)
		page = Page.BARGAIN_REPLY
		_fit_dialogue()
		%ThanksReply.grab_focus()
	if _order_sale:
		order_filled.emit(paid)
	else:
		sale_settled.emit()
	if rate == 0:
		_finish_sale()

func _answer_bargain(answer: String) -> void:
	if page != Page.BARGAIN_REPLY:
		return
	page = Page.BARGAIN_FEEDBACK
	_reply = answer
	_fit_dialogue()
	bargain_replied.emit(answer, _order_sale)
	await get_tree().create_timer(1.1).timeout
	if page == Page.BARGAIN_FEEDBACK:
		_finish_sale()

func _finish_sale() -> void:
	if not _order_sale:
		_return_from_sale()
		return
	_conversation = Conversation.BOARD_GUIDE
	_talk_step = 0
	page = Page.TALK
	_fit_dialogue()
	_choices(true)

func _greeting() -> void:
	if _conversation == Conversation.BOARD_GUIDE:
		%OfferNext.text = tr("닫기") if _talk_step == BOARD_GUIDE.size() - 1 else tr("다음")
		var line := tr(BOARD_GUIDE[_talk_step])
		_say(line % _customer() if _talk_step == 0 else line, Mood.HAPPY)
	elif _conversation == Conversation.OFFER:
		%OfferNext.text = tr("다음")
		match _talk_step:
			0: _say(tr("반가워요, %s님! 마을 채소는 전부 제 가게를 거쳐요.") % _customer(), Mood.HAPPY)
			1: _say(tr("장사 비결이 뭐냐고 방송국에서 절 다 불렀다니까요!"), Mood.HAPPY)
			_: _say(tr("직접 기르신 시금치 세 포기만 가져다주실래요? 값은 넉넉히 쳐 드릴게요!"), Mood.HAPPY)
	elif first_order.active(inventory):
		_present_order()
	elif visited:
		var greeting := tr(_daily_line)
		var mood := Mood.HAPPY
		if _daily_line in [WELCOME_LINE, ResidentLines["shopkeeper.1"], ResidentLines["shopkeeper.complaint"]]:
			mood = Mood.NEUTRAL
		elif _daily_line == ResidentLines["shopkeeper.rare"]:
			mood = Mood.SURPRISED
		_say(greeting % _customer() if greeting.contains("%s") else greeting, mood)
	else:
		_say(tr("처음 뵙네요! 여기서 농사를 시작하셨나요?"), Mood.SURPRISED)

static func revisit_lines() -> Array:
	var lines := [WELCOME_LINE] + DAILY_LINES
	return lines

func _enter(customer_name := "", can_offer_order := false) -> void:
	_talk_step = 0
	_customer_name = customer_name
	_conversation = Conversation.GREETING
	if can_offer_order and not first_order.accepted:
		_conversation = Conversation.DEFERRED if first_order.declined else Conversation.OFFER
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
	# 크기·언어가 바뀌어 인사를 다시 그려도 같은 이야기가 남도록 들어올 때 정한다.
	var lines := revisit_lines()
	lines.erase(_daily_line)
	var personal: String = life.talk("shopkeeper") if life != null and visited and _conversation == Conversation.GREETING and not first_order.active(inventory) else ""
	_daily_line = lines.pick_random() if personal.is_empty() else personal
	_greeting()
	visited = true
	%Dialogue.show()
	%Dialogue.modulate.a = 0
	var greet := create_tween()
	greet.tween_property(%Dialogue, "modulate:a", 1.0, 0.28)
	await greet.finished
	page = Page.TALK
	_choices(true)

func _leave() -> void:
	if page != Page.TALK:
		return
	_say(tr("다음에 또 들러 주세요!"), Mood.HAPPY, true)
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

func _request_plans() -> void:
	if _workshop and _house_available and categories.category == "건축 의뢰":
		_back()
		plans_requested.emit()

func open_workshop(house_available := false) -> void:
	if page != Page.CLOSED:
		return
	_workshop = true
	player.shop_open = true
	%Dialogue.hide()
	page = Page.BUY
	color.a = 0.30
	trade_tabs.hide()
	_house_available = house_available
	categories.set_groups(Life.WORKSHOP.keys())
	categories.select("완성품", false)
	header.get_node("%Title").text = "우디의 목공소"
	header.get_node("%Close").tooltip_text = "닫기 (Esc)"
	show()
	%Trade.show()
	_filter_changed()
	slots[selected].grab_focus()

func _back() -> void:
	if _workshop:
		_workshop = false
		%Trade.hide()
		trade_tabs.show()
		header.get_node("%Title").text = "농장 상점"
		header.get_node("%Close").tooltip_text = "대화로 돌아가기 (Esc)"
		page = Page.CLOSED
		player.shop_open = false
		hide()
		workshop_closed.emit()
		return
	if page not in [Page.BUY, Page.SELL]:
		return
	selling_all = false
	page = Page.TALK
	color.a = 0.18
	%Trade.hide()
	%Dialogue.show()
	_greeting()
	_choices(true)

func _open_trade(target: Page) -> void:
	if _conversation in [Conversation.OFFER, Conversation.BOARD_GUIDE] or page not in [Page.TALK, Page.BUY, Page.SELL]:
		return
	trade_tabs.get_node("%BuyTab").set_pressed_no_signal(target == Page.BUY)
	trade_tabs.get_node("%SellTab").set_pressed_no_signal(target == Page.SELL)
	if page == target:
		return
	page = target
	color.a = 0.30
	%Dialogue.hide()
	%Trade.show()
	categories.set_groups(Categories.BUY if page == Page.BUY else Categories.SELL)
	_filter_changed()
	if page == Page.BUY:
		trade_tabs.get_node("%BuyTab").grab_focus()
	elif selected.is_empty():
		%ReturnToBuy.grab_focus()
	else:
		trade_tabs.get_node("%SellTab").grab_focus()

func _filter_changed() -> void:
	%DetailScroll.scroll_vertical = 0
	catalog_view.get_node("%ListScroll").scroll_vertical = 0
	selected = ""
	amount = 1
	selling_all = false
	_refresh()

func _inventory_changed() -> void:
	if page == Page.TALK and first_order.active(inventory):
		_present_order()
		if %DeliveryChoices.visible != first_order.ready_to_deliver(inventory):
			_choices(true)
	if page in [Page.BUY, Page.SELL]:
		_refresh()

func refresh_seed_order(_season: String) -> void:
	if page == Page.BUY and categories.category in [Categories.ALL, "재배"]:
		_refresh()

func _farm_offers() -> Array[String]:
	var available: Array[String] = []
	var offers := {}
	var products := {}
	for id: String in inventory.catalog:
		var item: Resource = inventory.catalog[id]
		if categories.is_filtered() and Categories.group(item) != categories.category:
			continue
		if page == Page.BUY:
			var group := Categories.group(item)
			if not offers.has(group):
				offers[group] = []
			if CATALOG.offers(item):
				offers[group].append(id)
				products[id] = item
			# 완성품을 팔지 않아도 제작법은 같은 분류에 진열한다.
			var recipe: Resource = inventory.progression.product_recipes.get(id)
			if recipe and recipe.listed_in_shop and (recipe.available or inventory.progression.learned.has(recipe.id)):
				offers[group].append(recipe.id)
				products[recipe.id] = item
		elif page == Page.SELL and inventory.quantity(id) > 0 and CATALOG.accepts_sale(item):
			available.append(id)
			products[id] = item
	for group: String in Categories.BUY:
		available.append_array(offers.get(group, []))
	categories.update_subgroups(products.values())
	if not categories.subgroup.is_empty():
		available = available.filter(func(id): return categories.matches(products[id]))
	if page == Page.BUY and categories.category in [Categories.ALL, "재배"]:
		var preferred: PackedStringArray = CATALOG.seasonal_seed_order.get(player.grid.season_id, PackedStringArray())
		for i in range(preferred.size() - 1, -1, -1):
			if available.has(preferred[i]):
				available.erase(preferred[i])
				available.push_front(preferred[i])
	return available

func _refresh() -> void:
	var available: Array[String] = []
	if _workshop:
		available.assign(Life.WORKSHOP[categories.category].keys())
	else:
		available = _farm_offers()
	if selected not in available:
		selling_all = false
		selected = available[0] if not available.is_empty() else ""
		amount = 1
	catalog_view.show_offers(available, inventory, page == Page.BUY)
	%Empty.visible = available.is_empty() and page == Page.SELL and not categories.is_filtered()
	%DetailCard.visible = not available.is_empty()
	%ListCard.size_flags_horizontal = Control.SIZE_EXPAND_FILL if available.is_empty() else Control.SIZE_FILL
	categories.visible = not %Empty.visible
	catalog_view.get_node("HousePlans").visible = _workshop and _house_available and categories.category == "건축 의뢰"
	%Content.visible = not %Empty.visible
	%Actions.visible = not available.is_empty()
	%ReturnToBuy.visible = page == Page.SELL
	%EmptyHint.text = tr("판매할 수 있는 물건이 없습니다.") if page == Page.SELL else tr("구매할 수 있는 품목이 없습니다.")
	_show_details()

func _select(id: String) -> void:
	$SelectionSound.play()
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
	if not inventory.can_purchase(selected, 1, _workshop):
		return 0
	if inventory.progression.recipes.has(selected) or Life.service(selected):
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
	var learned: bool = recipe != null and inventory.progression.learned.has(selected)
	if item == null:
		return
	detail_view.show_item(item, inventory, selected if page == Page.BUY else "")
	detail_view.show_recipe(recipe, learned)
	if recipe:
		MaterialList.populate(detail_view.get_node("%Ingredients"), inventory, recipe.materials, MaterialList.Mode.REQUIRED)
	var service := _workshop and Life.service(selected)
	if service:
		detail_view.show_service(item, inventory)
	var unit: int = inventory.purchase_price(selected) if page == Page.BUY else item.sell_price
	var reason := ""
	if page == Page.BUY and not learned:
		reason = inventory.purchase_error(selected, amount, _workshop)
	var negotiable: bool = page == Page.SELL and inventory.can_bargain({selected: amount})
	controls.present(page == Page.BUY, recipe != null or service, learned, selling_all, amount, limit, amount * unit, reason, negotiable)
	if service:
		controls.get_node("%Submit").text = tr("강화하기") if Life.WOODY_UPGRADES.has(selected) else tr("의뢰하기")

func _toggle_sell_all() -> void:
	if page == Page.SELL and not selected.is_empty():
		selling_all = not selling_all
		_show_details()

func _resume_purchase() -> void:
	color.a = 0.30
	%Trade.show()
	if slots.has(selected):
		slots[selected].grab_focus()

func _submit(bargain := false) -> void:
	if $RecipePopup.visible or page not in [Page.BUY, Page.SELL] or selected.is_empty() or Time.get_ticks_msec() < next_trade_ms:
		return
	var buying := page == Page.BUY
	var success := false
	if bargain:
		if not buying:
			_begin_sale({selected: amount}, false)
		return
	if buying:
		success = inventory.purchase(selected, amount, _workshop)
	else:
		success = inventory.sell({selected: amount})
	if not success:
		_show_details()
		return
	next_trade_ms = Time.get_ticks_msec() + 300
	if _workshop:
		sale_settled.emit()
	(%PurchaseSound if buying else %Chime).play()
	if buying and inventory.progression.recipes.has(selected):
		%Trade.hide()
		color.a = 0.0
		$RecipePopup.present(inventory.progression.recipes[selected])
		return
	if page == Page.SELL and selected.is_empty():
		if %Empty.visible:
			%ReturnToBuy.grab_focus()
		else:
			categories.get_child(0).grab_focus()
	if coin_tween:
		coin_tween.kill()
	header.get_node("%CoinEffect").show()
	header.get_node("%CoinEffect").position.y = 12
	header.get_node("%CoinEffect").modulate.a = 1.0
	coin_tween = create_tween()
	coin_tween.tween_property(header.get_node("%CoinEffect"), "position:y", 1, 0.3)
	coin_tween.parallel().tween_property(header.get_node("%CoinEffect"), "modulate:a", 0.0, 0.3)
	coin_tween.tween_callback(header.get_node("%CoinEffect").hide)
