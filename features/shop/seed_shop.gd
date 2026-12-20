extends ColorRect

signal conversation_closed
signal first_order_accepted(answer: String)
signal first_order_declined
signal order_filled(amount_paid: int)

const ShopOrder := preload("res://features/greeting/shop_order.gd")
var first_order: ShopOrder

const MaterialList := preload("res://features/ui/material_list.gd")
const UiScale := preload("res://features/ui/ui_scale.gd")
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
enum Page { CLOSED, ENTERING, TALK, BUY, SELL, LEAVING, BARGAIN }
enum Mood { NEUTRAL, HAPPY, SURPRISED, WORRIED }
enum Conversation { GREETING, OFFER, DEFERRED }
# 수락·납품 감사 인사를 읽을 시간. 이후 대화창이 저절로 닫힌다.
const THANKS_HOLD := 3.0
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
var visited := false
var _customer_name := ""
var _counter_season := ""
var calendar: RefCounted
var _offer_step := 0
var _basket: Dictionary
var _order_sale := false
var _asked := false
var _offer_day := 0
var _base_price := 0
var _offer_price := 0
var _conversation := Conversation.GREETING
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
@onready var speech_padding := Vector2(%Speech.offset_left - %Speech.offset_right, %Speech.offset_top - %Speech.offset_bottom)

func configure(model: RefCounted, actor: Node2D, request: ShopOrder, game_calendar: RefCounted) -> void:
	calendar = game_calendar
	first_order = request
	%Dialogue.get_node("Nameplate/Speaker").text = "상점 주인"
	resized.connect(_fit_dialogue)
	_fit_dialogue()
	%OfferNext.pressed.connect(_advance_offer)
	%FirstOrder.pressed.connect(_accept_first_order.bind("accept"))
	%CautiousOrder.pressed.connect(_accept_first_order.bind("hesitant"))
	%AskMore.pressed.connect(_haggle)
	%KeepGoods.pressed.connect(_cancel_sale)
	%AcceptPrice.pressed.connect(_confirm_sale)
	%DeclineOrder.pressed.connect(_decline_first_order)
	%ReviewOrder.pressed.connect(_review_first_order)
	%TradeMenu.pressed.connect(_open_trade.bind(Page.BUY))
	%DeliverOrder.pressed.connect(_deliver_order)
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
	categories.configure(CATALOG.buy_categories, &"RecipeTab")
	categories.category_chosen.connect(_choose_category)

func _notification(what: int) -> void:
	if what != NOTIFICATION_TRANSLATION_CHANGED or not is_node_ready():
		return
	if page in [Page.BUY, Page.SELL]:
		_refresh()
	elif page == Page.BARGAIN:
		_show_price()
	elif page == Page.TALK:
		_greeting()

func _input(event: InputEvent) -> void:
	if player == null or event.is_echo():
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

func _fit_dialogue() -> void:
	var dialogue: Control = %Dialogue
	var screen := UiScale.safe_area(get_viewport(), get_window())
	var width := minf(526, (screen.size.x - 24) / ui_scale)
	var height := 196 if width < 450 else 176
	dialogue.scale = Vector2.ONE * ui_scale
	dialogue.size = Vector2(width, height)
	dialogue.global_position = Vector2(screen.get_center().x - width * ui_scale * 0.5, screen.end.y - 12 - height * ui_scale).round()
	if page == Page.TALK:
		_greeting()
	elif page == Page.BARGAIN:
		_show_price()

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
	if page == Page.BARGAIN:
		rows = 2 if _asked else 3
	elif _conversation == Conversation.DEFERRED:
		rows = 3
	elif _conversation == Conversation.OFFER:
		rows = 1 if _offer_step < 2 else 3
	var footer := 10 if closing else 50 + (rows - 1) * 28
	%Dialogue.get_node("Page/Rule").visible = not closing
	%Dialogue.get_node("Page/Rule").offset_top = 10 - footer
	%Dialogue.get_node("Page/Rule").offset_bottom = 12 - footer
	bubble.position.y = maxf(11, roundf((%Dialogue.size.y - footer + 10 - bubble.size.y) * 0.5))
	%Portrait.texture = portrait_for(face)

static func portrait_for(face: Mood) -> AtlasTexture:
	var sheet: Texture2D = PORTRAITS
	var region := AtlasTexture.new()
	region.atlas = sheet
	var frame_width := sheet.get_width() / 4
	region.region = Rect2(face * frame_width, 0, frame_width, sheet.get_height())
	return region

func _choices(enabled: bool) -> void:
	var deciding := enabled and _conversation == Conversation.OFFER
	var ready := enabled and first_order.ready_to_deliver(inventory)
	%Leave.visible = enabled
	%BargainChoices.visible = page == Page.BARGAIN
	%OrderChoices.visible = deciding
	%OfferNext.visible = _offer_step < 2
	%FirstOrder.visible = _offer_step == 2
	%CautiousOrder.visible = _offer_step == 2
	%DeclineOrder.visible = _offer_step == 2
	%DeliveryChoices.visible = ready
	%Choices.visible = enabled and not deciding and not ready
	%ReviewOrder.visible = enabled and _conversation == Conversation.DEFERRED
	if deciding:
		var action: Button = %OfferNext if _offer_step < 2 else %FirstOrder
		action.grab_focus()
	elif ready:
		%DeliverOrder.grab_focus()
	elif enabled:
		%BuyMenu.grab_focus()

func _present_order() -> void:
	var count := first_order.count_items(first_order.basket(inventory))
	if count == ShopOrder.QUANTITY:
		var crop: Resource = inventory.catalog[first_order.seed_id()].crop
		%DeliverOrder.text = tr("%s 건네기") % tr(crop.display_name).to_lower()
		_say(tr("어머, 이 싱싱한 것 좀 봐요! 이 정도면 내놓자마자 동나겠어요."), Mood.HAPPY)
	else:
		var line := tr("한 포기만 더 있으면 돼요. 이만큼 싱싱하면 제값 받겠어요!") if count == ShopOrder.QUANTITY - 1 else tr("제철 채소도 내다 파는 때가 있어요. 때를 잘 맞추면 꽤 짭짤하답니다!")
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
	_say(tr("네! 마음이 바뀌시면 언제든 말씀해 주세요."), Mood.HAPPY)
	_choices(true)

func _review_first_order() -> void:
	if page != Page.TALK or _conversation != Conversation.DEFERRED:
		return
	_conversation = Conversation.OFFER
	_greeting()
	_choices(true)

func _advance_offer() -> void:
	if page != Page.TALK or _conversation != Conversation.OFFER:
		return
	if _offer_step < 2:
		_offer_step += 1
		_greeting()
		_choices(true)

func _accept_first_order(answer: String) -> void:
	if page != Page.TALK or _conversation != Conversation.OFFER or _offer_step != 2:
		return
	if not ShopOrder.BY_SEASON.has(first_order.season):
		first_order.season = _counter_season
	first_order.accepted = true
	first_order.declined = false
	if answer == "hesitant":
		_say(tr("걱정 마세요. 씨앗 다섯 알 중 세 포기만 길러 오시면 돼요!"), Mood.HAPPY, true)
	else:
		_say(tr("역시 제 눈이 틀리지 않았네요! 씨앗 다섯 알 중 세 포기만 길러 오세요."), Mood.HAPPY, true)
	_close(THANKS_HOLD)
	inventory.grant_reward(first_order.seed_id(), ShopOrder.GIFT_SEEDS)
	first_order_accepted.emit(answer)

func _deliver_order() -> void:
	if page != Page.TALK or not %DeliveryChoices.visible:
		return
	_begin_sale(first_order.basket(inventory), true)

func _begin_sale(items: Dictionary, delivery: bool) -> void:
	if inventory.bargain_crop(items).is_empty():
		return
	_basket = items.duplicate()
	_order_sale = delivery
	_asked = false
	_offer_day = calendar.elapsed_days
	_base_price = first_order.price(inventory, items) if delivery else inventory.sale_quote(items)
	_offer_price = _base_price
	page = Page.BARGAIN
	%Trade.hide()
	%Dialogue.show()
	_choices(false)
	_show_price()
	%AcceptPrice.grab_focus()

func _show_price() -> void:
	%AskMore.visible = not _asked
	%AcceptPrice.text = tr("%d원에 팔기") % _offer_price
	if not _asked:
		_say(tr("직접 기르셨어요? 이 정도면 %d원 드릴게요. 어떠세요?") % _base_price, Mood.HAPPY)
	elif _offer_price > _base_price:
		_say(tr("하하, 흥정도 잘하시네요! 좋아요, 그 값에 살게요!"), Mood.HAPPY)
	else:
		_say(tr("아이고, 저도 조금은 남겨야죠! 처음 부른 값에 주시면 안 될까요?"), Mood.WORRIED)

func _haggle() -> void:
	if page != Page.BARGAIN or _asked:
		return
	_offer_price = inventory.bargain_price(_basket, _base_price, _offer_day, player.grid.world_seed, _order_sale)
	if _offer_price == 0 or calendar.elapsed_days != _offer_day:
		_cancel_sale()
		return
	_asked = true
	_show_price()
	%AcceptPrice.grab_focus()

func _cancel_sale() -> void:
	if page != Page.BARGAIN:
		return
	page = Page.TALK
	_choices(true)
	if _order_sale:
		_greeting()
	else:
		var previous := selected
		_open_trade(Page.SELL)
		if slots.has(previous):
			selected = previous
			_show_details()

func _confirm_sale() -> void:
	if page != Page.BARGAIN:
		return
	if calendar.elapsed_days != _offer_day or inventory.bargain_crop(_basket).is_empty() or (_order_sale and first_order.basket(inventory) != _basket):
		_cancel_sale()
		return
	var day := _offer_day if _asked else -1
	if _order_sale:
		var paid: int = inventory.fulfill_shop_order(first_order, day, player.grid.world_seed)
		if paid <= 0:
			_cancel_sale()
			return
		_say(tr("싱싱하네요! 고마워요, %s님!") % _customer(), Mood.HAPPY, true)
		order_filled.emit(paid)
		_close(THANKS_HOLD)
	else:
		inventory.sell(_basket, day, player.grid.world_seed)
		_cancel_sale()
	next_trade_ms = Time.get_ticks_msec() + 300
	%Chime.play()

func _greeting() -> void:
	if _conversation == Conversation.OFFER:
		var season: String = first_order.season if ShopOrder.BY_SEASON.has(first_order.season) else _counter_season
		var crop: Resource = inventory.catalog[String(ShopOrder.BY_SEASON[season].id) + "_seed"].crop
		var crop_name := tr(crop.display_name).to_lower()
		match _offer_step:
			0: _say(tr("반가워요, %s님! 마을 채소는 전부 제 가게를 거쳐요.") % _customer(), Mood.HAPPY)
			1: _say(tr("장사 비결이 뭐냐고 방송국에서 절 다 불렀다니까요!"), Mood.HAPPY)
			_: _say(tr("귀한 씨앗 좀 드릴게요. 이번 철엔 %s 길러 보실래요?") % crop_name, Mood.HAPPY)
	elif first_order.active(inventory):
		_present_order()
	elif visited:
		_say(tr(_daily_line), Mood.NEUTRAL if _daily_line == WELCOME_LINE else Mood.HAPPY)
	else:
		_say(tr("처음 뵙네요! 여기서 농사를 시작하셨나요?"), Mood.SURPRISED)

static func revisit_lines() -> Array:
	var lines := [WELCOME_LINE] + DAILY_LINES
	return lines

func _enter(customer_name := "", season := "", can_offer_order := false) -> void:
	_offer_step = 0
	_customer_name = customer_name
	_counter_season = season
	_conversation = Conversation.GREETING
	if can_offer_order and ShopOrder.BY_SEASON.has(season) and not first_order.accepted:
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
	_daily_line = lines.pick_random()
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

func _back() -> void:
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
	if _conversation == Conversation.OFFER or page not in [Page.TALK, Page.BUY, Page.SELL]:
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
		if %DeliveryChoices.visible != first_order.ready_to_deliver(inventory):
			_choices(true)
	if page in [Page.BUY, Page.SELL]:
		_refresh()

func refresh_seed_order(_season: String) -> void:
	if page == Page.BUY and category == CATALOG.Item.Kind.SEED:
		_refresh()

func _refresh() -> void:
	var available: Array[String] = []
	for id: String in inventory.catalog:
		var item: Resource = inventory.catalog[id]
		if page == Page.BUY and CATALOG.category_for(item) == category:
			if CATALOG.offers(item):
				available.append(id)
			# 완성품을 팔지 않아도 제작법은 같은 분류에 진열한다.
			var recipe: Resource = inventory.progression.product_recipes.get(id)
			if recipe and recipe.listed_in_shop and (recipe.available or inventory.progression.learned.has(recipe.id)):
				available.append(recipe.id)
		elif page == Page.SELL and inventory.quantity(id) > 0 and CATALOG.accepts_sale(item):
			available.append(id)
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
	elif not inventory.bargain_crop({selected: amount}).is_empty():
		_begin_sale({selected: amount}, false)
		return
	else:
		success = inventory.sell({selected: amount})
	if not success:
		_show_details()
		return
	next_trade_ms = Time.get_ticks_msec() + 300
	if page == Page.SELL and selected.is_empty():
		%ReturnToBuy.grab_focus()
	(%PurchaseSound if buying else %Chime).play()
	if coin_tween:
		coin_tween.kill()
	header.get_node("%CoinEffect").show()
	header.get_node("%CoinEffect").position.y = 12
	header.get_node("%CoinEffect").modulate.a = 1.0
	coin_tween = create_tween()
	coin_tween.tween_property(header.get_node("%CoinEffect"), "position:y", 1, 0.3)
	coin_tween.parallel().tween_property(header.get_node("%CoinEffect"), "modulate:a", 0.0, 0.3)
	coin_tween.tween_callback(header.get_node("%CoinEffect").hide)
