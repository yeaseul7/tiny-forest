extends ColorRect

signal order_filled

const ShopOrder := preload("res://features/greeting/shop_order.gd")
var first_order: ShopOrder

const MaterialList := preload("res://features/ui/material_list.gd")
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
enum Conversation { GREETING, THANKS, HOE_LESSON, HOE_FOLLOWUP }

var inventory: RefCounted
var player: Node2D
var page := Page.CLOSED
var visited := false
var _customer_name := ""
var _conversation := Conversation.GREETING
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
	%DeliverOrder.pressed.connect(_deliver_order)
	%HoeLesson.pressed.connect(_hear_hoe_lesson)
	%AcceptHoeLesson.pressed.connect(_accept_hoe_lesson)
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

func _say(line: String, face: Mood) -> void:
	var label: Label = %Speech
	var bubble: Control = label.get_parent()
	label.text = line
	var padding := Vector2(label.offset_left - label.offset_right, label.offset_top - label.offset_bottom)
	var font := label.get_theme_font("font")
	var text_width := font.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
	bubble.size.x = minf(231, ceilf(text_width) + padding.x + 1)
	bubble.size.y = label.get_minimum_size().y + padding.y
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
	var confirming := _conversation == Conversation.HOE_LESSON
	%Choices.visible = enabled
	%BuyMenu.visible = not confirming
	%SellMenu.visible = not confirming
	%AcceptHoeLesson.visible = confirming
	%Leave.visible = enabled
	%DeliverOrder.visible = enabled and first_order.active(inventory)
	%HoeLesson.visible = enabled and not confirming and first_order.can_offer_hoe_lesson(inventory)
	if %DeliverOrder.visible:
		_present_order()
	if enabled and confirming:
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
		_say(tr("어서 오세요, %s님~\n부탁드린 %s 가져오셨나요?") % [_customer(), crop_name], Mood.HAPPY)
	else:
		%DeliverOrder.text = tr("%s 건네기 %d/%d") % [crop_name, count, ShopOrder.QUANTITY]
		var line := tr(first_order.terms.one_more) if count == ShopOrder.QUANTITY - 1 else tr("어서 오세요! 오늘은 어떤 걸 찾으세요?")
		_say(line, Mood.NEUTRAL)

func _customer() -> String:
	return _customer_name if not _customer_name.is_empty() else tr("농부")

func _deliver_order() -> void:
	if page != Page.TALK:
		return
	if inventory.fulfill_shop_order(first_order) > 0:
		_conversation = Conversation.THANKS
		_choices(true)
		_greeting()
		order_filled.emit()
		%Chime.play()

func _hear_hoe_lesson() -> void:
	if page == Page.TALK and first_order.can_offer_hoe_lesson(inventory):
		_conversation = Conversation.HOE_LESSON
		_greeting()
		_choices(true)

func _accept_hoe_lesson() -> void:
	if page == Page.TALK and _conversation == Conversation.HOE_LESSON and first_order.start_hoe_lesson(inventory):
		_conversation = Conversation.GREETING
		_greeting()
		_choices(true)

func _greeting() -> void:
	if _conversation == Conversation.THANKS:
		_say(tr("고마워요, %s님!\n이만큼이면 오늘 주문은 딱 맞겠어요.") % _customer(), Mood.HAPPY)
	elif _conversation == Conversation.HOE_LESSON:
		var line := tr("%s님, 다음 수확 땐 호미를 한번 써 보세요. 손으로 거둘 때보다 일이 훨씬 빨라요.") % _customer()
		if inventory.quantity("hoe") == 0:
			line += " " + tr("마침 가게에도 있고, 직접 만들고 싶으시면 나뭇가지 두 개랑 덩굴 하나면 돼요.")
		_say(line, Mood.HAPPY)
	elif _conversation == Conversation.HOE_FOLLOWUP:
		_say(tr("호미 써 보셨어요? 손에 익으면 밭에 나갈 때 꼭 챙기게 된다니까요."), Mood.HAPPY)
	elif first_order.active(inventory):
		_present_order()
	elif visited:
		_say(tr("어서 오세요! 오늘은 어떤 걸 찾으세요?"), Mood.NEUTRAL)
	else:
		_say(tr("처음 뵙네요. 반가워요!\n이 마을에서 농사를 시작하셨나요?"), Mood.SURPRISED)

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
	dim.tween_property(self, "color:a", 0.55, 0.25)
	await dim.finished
	if first_order.has_hoe_followup():
		_conversation = Conversation.HOE_FOLLOWUP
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
	if _conversation == Conversation.HOE_FOLLOWUP:
		first_order.acknowledge_hoe_followup()
	_choices(true)

func _leave() -> void:
	if page != Page.TALK:
		return
	page = Page.LEAVING
	_choices(false)
	_say(tr("다음에 또 들러 주세요!"), Mood.HAPPY)
	var fade := create_tween()
	fade.tween_interval(0.5)
	fade.tween_property(self, "modulate:a", 0.0, 0.25)
	await fade.finished
	hide()
	modulate.a = 1
	page = Page.CLOSED
	player.shop_open = false
	player.refresh_visual()

func _back() -> void:
	if page not in [Page.BUY, Page.SELL]:
		return
	selling_all = false
	_conversation = Conversation.GREETING
	page = Page.TALK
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
