extends ColorRect

signal conversation_closed
signal first_order_accepted
signal order_filled(amount_paid: int)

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
enum Conversation { GREETING, THANKS, ORDER_ACCEPTED }
# 납품 감사 인사를 읽을 시간. 이후 대화창이 저절로 닫힌다.
const THANKS_HOLD := 3.0
const WELCOME_LINE := "어서 오세요! 오늘은 어떤 걸 찾으세요?"
# 다시 찾아온 손님에게 하는 평소 이야기. 기본 인사와 함께 무작위로 고른다.
const DAILY_LINES := [
	"오늘은 손님보다 물건 정리하는 시간이 더 길었어요.",
	"이장님은 가게에 오시면 꼭 한참 이야기를 하다 가세요.",
	"새로 들어온 씨앗 봉투는 그림부터 예쁘지 않아요? 저도 모르게 자꾸 보게 돼요.",
]
const FEAST_CUSTOMERS := "잔치 날엔 손님이 몰려요! 벌써 신나네요!"

var inventory: RefCounted
var player: Node2D
var page := Page.CLOSED
var visited := false
var feast_held := false
var _customer_name := ""
var _counter_season := ""
var _offer_first_order := false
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
@onready var greeting_center_y: float = %GreetingBubble.get_rect().get_center().y

func configure(model: RefCounted, actor: Node2D, request: ShopOrder) -> void:
	first_order = request
	resized.connect(_fit_dialogue)
	_fit_dialogue()
	%FirstOrder.pressed.connect(_accept_first_order)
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
	var height := 226 if width < 450 else 176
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
	%Requests.offset_bottom = -58.0
	%Requests.offset_top = %Requests.offset_bottom - 36.0
	%Choices.visible = enabled
	%Leave.visible = enabled
	%FirstOrder.visible = enabled and _offer_first_order
	%DeliverOrder.visible = enabled and first_order.active(inventory)
	if %DeliverOrder.visible:
		_present_order(_conversation == Conversation.GREETING)
	if enabled:
		%BuyMenu.grab_focus()

func _present_order(speak := true) -> void:
	var count := first_order.count_items(first_order.basket(inventory))
	var crop: Resource = inventory.catalog[first_order.seed_id()].crop
	var crop_name := tr(crop.display_name)
	%DeliverOrder.disabled = count < ShopOrder.QUANTITY
	if count == ShopOrder.QUANTITY:
		%DeliverOrder.text = tr(first_order.terms.handover) % ShopOrder.QUANTITY
		if speak:
			_say(tr("어머, 제가 부탁드린 거죠? 어디 한번 볼까요?"), Mood.HAPPY)
	else:
		%DeliverOrder.text = tr("%s 건네기 %d/%d") % [crop_name, count, ShopOrder.QUANTITY]
		if not speak:
			return
		var line := tr("이제 하나만 더 있으면 되겠네요! 거의 다 왔어요.") if count == ShopOrder.QUANTITY - 1 else tr("어서 오세요! 농사는 잘되어 가세요? 주문은 천천히 가져다주셔도 괜찮아요.")
		_say(line, Mood.NEUTRAL)

func _customer() -> String:
	# 긴 이름은 저장된 원문을 유지하고, 좁은 말풍선에서는 호칭만 쓴다.
	return _customer_name if 0 < _customer_name.length() and _customer_name.length() <= 8 else tr("농부")

func _accept_first_order() -> void:
	if page != Page.TALK or not _offer_first_order:
		return
	if not ShopOrder.BY_SEASON.has(first_order.season):
		first_order.season = _counter_season
	first_order.accepted = true
	_offer_first_order = false
	inventory.grant_reward(first_order.seed_id(), ShopOrder.GIFT_SEEDS)
	first_order_accepted.emit()
	_conversation = Conversation.ORDER_ACCEPTED
	_choices(true)
	_greeting()

func _deliver_order() -> void:
	if page != Page.TALK:
		return
	var amount_paid: int = inventory.fulfill_shop_order(first_order)
	if amount_paid > 0:
		_conversation = Conversation.THANKS
		_greeting()
		order_filled.emit(amount_paid)
		%Chime.play()
		_close(THANKS_HOLD)

func _greeting() -> void:
	if _conversation == Conversation.THANKS:
		_say(tr("싱싱하네요! 고마워요, %s님!") % _customer(), Mood.HAPPY)
	elif _conversation == Conversation.ORDER_ACCEPTED:
		_say(tr("씨앗은 제가 드릴게요! 수확하면 들러 주세요."), Mood.HAPPY)
	elif _offer_first_order:
		var season: String = first_order.season if ShopOrder.BY_SEASON.has(first_order.season) else _counter_season
		var crop: Resource = inventory.catalog[String(ShopOrder.BY_SEASON[season].id) + "_seed"].crop
		_say(tr("마을 잔치에 내놓을 제철 채소가 필요해요. %s 좀 길러 주실래요?") % tr(crop.display_name).to_lower(), Mood.HAPPY)
	elif first_order.active(inventory):
		_present_order()
	elif visited:
		_say(tr(_daily_line), Mood.NEUTRAL if _daily_line == WELCOME_LINE else Mood.HAPPY)
	else:
		_say(tr("처음 뵙네요! 여기서 농사를 시작하셨나요?"), Mood.SURPRISED)

static func revisit_lines(before_order: bool) -> Array:
	var lines := [WELCOME_LINE] + DAILY_LINES
	if before_order:
		lines.append(FEAST_CUSTOMERS)
	return lines

func _enter(customer_name := "", season := "", can_offer_order := false) -> void:
	_customer_name = customer_name
	_counter_season = season
	_offer_first_order = can_offer_order and ShopOrder.BY_SEASON.has(season) and not first_order.accepted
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
	if first_order.repair_payment_pending(inventory):
		var paid: int = inventory.credit_request_rewards({ShopOrder.WOOD_MISSION: first_order.wood_price(inventory)} as Dictionary[String, int])
		if paid > 0:
			order_filled.emit(paid)
			%Chime.play()
	# 크기·언어가 바뀌어 인사를 다시 그려도 같은 이야기가 남도록 들어올 때 정한다.
	var lines := revisit_lines(not first_order.accepted and not feast_held)
	if feast_held:
		lines.append("마을 잔치에 낸 채소가 인기였어요! 그때 사 가신 채소를 또 찾는 손님도 계세요!")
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
