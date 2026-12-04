extends ColorRect

const MaterialList := preload("res://features/ui/material_list.gd")
const CATALOG = preload("res://config/shop/farm_shop.tres")
const PORTRAITS = preload("res://assets/portraits/shopkeeper.png")
const SHOP_ICONS = {
	"lettuce_seed": preload("res://assets/items/shop/lettuce_seed.png"),
	"spinach_seed": preload("res://assets/items/shop/spinach_seed.png"),
	"young_radish_seed": preload("res://assets/items/shop/young_radish_seed.png"),
	"pea_seed": preload("res://assets/items/shop/pea_seed.png"),
	"lettuce": preload("res://assets/items/shop/lettuce_produce.png"),
	"spinach": preload("res://assets/items/shop/spinach_produce.png"),
	"young_radish": preload("res://assets/items/shop/young_radish_produce.png"),
	"pea": preload("res://assets/items/shop/pea_produce.png"),
}
enum Page { CLOSED, ENTERING, TALK, BUY, SELL, LEAVING }
enum Mood { NEUTRAL, HAPPY, SURPRISED, WORRIED }

var inventory: RefCounted
var player: Node2D
var page := Page.CLOSED
var visited := false
var category: int = -1
var selected := ""
var amount := 1
var bulk_order := {}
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

func configure(model: RefCounted, actor: Node2D) -> void:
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
	%Browse.pressed.connect(_open_trade.bind(Page.BUY))
	%Abandon.pressed.connect(_abandon_request)
	%ExitRequest.pressed.connect(_leave)
	header.get_node("%Close").pressed.connect(_back)
	controls.get_node("%Quantity/%Less").pressed.connect(_adjust.bind(-1))
	controls.get_node("%Quantity/%More").pressed.connect(_adjust.bind(1))
	controls.get_node("%Quantity/%Max").pressed.connect(_set_max)
	controls.get_node("%SellAll").pressed.connect(_prepare_bulk)
	controls.get_node("%Submit").pressed.connect(_submit)
	inventory.changed.connect(_inventory_changed)
	inventory.progression.level_up.connect(func(_id, _level): _inventory_changed())
	var categories = catalog_view.get_node("%Tabs")
	categories.add_theme_constant_override("h_separation", 1)
	categories.configure(CATALOG.buy_categories, &"RecipeTab")
	categories.category_chosen.connect(_choose_category)

func _input(event: InputEvent) -> void:
	if player == null or event.is_echo():
		return
	if page == Page.CLOSED:
		if event.is_action_pressed("use_tool") and not player.interaction_blocked and not player.get_node("Tilling").is_working() and player.grid.at_shop_door(player.position):
			if not player.is_moving and (player.get_node("Tilling").targets_forage() or player.get_node("Tilling").targets_boundary_work() or inventory.selected_id() in [player.grid.Chest.ITEM, player.grid.BUNDLE_ITEM, player.grid.BENCH_ITEM, player.grid.SPRINKLER_ITEM] or player.grid.has_storage_at(player.occupied_cell() + player.facing) or player.grid.at_workbench(player.position)):
				return
			get_viewport().set_input_as_handled()
			_enter()
	elif event.is_action_pressed("cancel_work"):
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
	%MissingMaterials.hide()
	bubble.position.y = maxf(12, roundf(greeting_center_y - bubble.size.y / 2.0))
	var sheet: Texture2D = PORTRAITS
	var portrait: TextureRect = %Portrait
	var region := AtlasTexture.new()
	region.atlas = sheet
	var frame_width := sheet.get_width() / 4
	region.region = Rect2(face * frame_width, 0, frame_width, sheet.get_height())
	portrait.texture = region

func _choices(enabled: bool) -> void:
	var has_request: bool = not inventory.progression.requested_recipe_id.is_empty()
	%BuyMenu.get_parent().visible = enabled and not has_request
	%Leave.visible = enabled and not has_request
	%Browse.get_parent().visible = enabled and has_request
	if enabled:
		var first: Button = %Browse if has_request else %BuyMenu
		first.grab_focus()

func _abandon_request() -> void:
	if page != Page.TALK:
		return
	inventory.progression.clear_request()
	_say(tr("오늘은 무엇이 필요하니?"), Mood.NEUTRAL)
	_choices(true)

func _greeting() -> void:
	var id: String = inventory.progression.requested_recipe_id
	if id.is_empty():
		_say(tr("어서 와! 오늘은 무엇이 필요하니?") if visited else tr("처음 보는 얼굴이네!\n농사를 시작하려는 거니?"), Mood.NEUTRAL if visited else Mood.SURPRISED)
		return
	var recipe: Resource = inventory.progression.recipes[id]
	var item_name: String = tr(recipe.product.display_name)
	var intro := ""
	%Abandon.show()
	if not inventory.progression.learned.has(id):
		var shortfall: int = recipe.price - inventory.money
		if shortfall > 0:
			_say(tr("제작법은 준비됐단다. %d원이 더 필요해.") % shortfall, Mood.WORRIED)
			return
		if not inventory.purchase(id):
			_say(inventory.purchase_error(id), Mood.WORRIED)
			return
		intro = tr("%s 제작법이 여기 있단다!\n") % item_name
	var missing: Dictionary[String, int] = {}
	for material: String in recipe.materials:
		var deficit: int = recipe.materials[material] - inventory.quantity(material)
		if deficit > 0:
			missing[material] = deficit
	MaterialList.populate(%MissingMaterials, inventory, missing, MaterialList.Mode.DEFICIT)
	if missing.is_empty():
		%Abandon.hide()
		_say(intro + tr("재료가 다 모였네. 제작대에서 만들어 보렴!"), Mood.HAPPY)
	else:
		_say(intro + tr("이 재료만 더 모아 오렴."), Mood.NEUTRAL)
		%MissingMaterials.show()

func _enter() -> void:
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
	page = Page.LEAVING
	_choices(false)
	_say(tr("다음에 또 들러!"), Mood.HAPPY)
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
	bulk_order.clear()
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
	bulk_order.clear()
	catalog_view.get_node("%Tabs").select(kind)
	_refresh()

func _inventory_changed() -> void:
	if page in [Page.BUY, Page.SELL]:
		bulk_order.clear()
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
			if not recipe.auto_learn and (recipe.available or inventory.progression.learned.has(recipe.id)):
				available.append(recipe.id)
	if page == Page.BUY and category == CATALOG.Item.Kind.SEED:
		var preferred: PackedStringArray = CATALOG.seasonal_seed_order.get(player.grid.season_id, PackedStringArray())
		for i in range(preferred.size() - 1, -1, -1):
			if available.has(preferred[i]):
				available.erase(preferred[i])
				available.push_front(preferred[i])
	if selected not in available:
		selected = available[0] if not available.is_empty() else ""
		amount = 1
	catalog_view.show_offers(available, inventory, page == Page.BUY, SHOP_ICONS)
	%Empty.visible = available.is_empty() and page == Page.SELL
	%Details.visible = not available.is_empty()
	%Divider.visible = not available.is_empty()
	%Content.visible = not %Empty.visible
	%Actions.visible = not %Empty.visible
	controls.get_node("%SellAll").visible = page == Page.SELL and not %Empty.visible
	%ReturnToBuy.visible = page == Page.SELL
	%EmptyHint.text = tr("판매할 수 있는 물건이 없습니다.") if page == Page.SELL else tr("구매할 수 있는 품목이 없습니다.")
	_show_details()

func _select(id: String) -> void:
	%DetailScroll.scroll_vertical = 0
	selected = id
	amount = 1
	bulk_order.clear()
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
	amount = clampi(amount + step, 1, maxi(1, _limit()))
	_show_details()

func _set_max() -> void:
	amount = maxi(1, _limit())
	_show_details()

func _show_details() -> void:
	var recipe: Resource = inventory.progression.recipes.get(selected)
	var item: Resource = recipe.product if recipe else inventory.catalog.get(selected)
	var bulk := not bulk_order.is_empty()
	var limit := _limit()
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
	var total: int = inventory.sale_quote(bulk_order) if bulk else amount * unit
	controls.present(page == Page.BUY, recipe != null, learned, bulk, amount, limit, total, reason)

func _prepare_bulk() -> void:
	if page != Page.SELL or selected.is_empty():
		return
	var units := 0
	for id in slots:
		bulk_order[id] = inventory.quantity(id)
		units += int(bulk_order[id])
	_show_details()
	controls.get_node("%Quantity/%Count").text = tr("%d개") % units

func _submit() -> void:
	if page not in [Page.BUY, Page.SELL] or selected.is_empty() or Time.get_ticks_msec() < next_trade_ms:
		return
	var buying := page == Page.BUY
	var success := false
	if buying:
		success = inventory.purchase(selected, amount)
	else:
		var order := bulk_order.duplicate()
		if order.is_empty():
			order[selected] = amount
		success = inventory.sell(order)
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
