extends ColorRect

const CATALOG = preload("res://config/shop/farm_shop.tres")
const PORTRAITS = preload("res://assets/portraits/shopkeeper.png")
const TRADE_PORTRAITS = preload("res://assets/portraits/shopkeeper_trade.png")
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
const Fertilizer := preload("res://config/fertilizer_definition.gd")
const OFFER = preload("res://features/shop/offer_row.tscn")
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
var slots: Dictionary[String, Button] = {}

@onready var greeting_center_y: float = %GreetingBubble.get_rect().get_center().y

func configure(model: RefCounted, actor: Node2D) -> void:
	inventory = model
	player = actor
	%BuyMenu.pressed.connect(_open_trade.bind(Page.BUY))
	%SellMenu.pressed.connect(_open_trade.bind(Page.SELL))
	%BuyTab.pressed.connect(_open_trade.bind(Page.BUY))
	%SellTab.pressed.connect(_open_trade.bind(Page.SELL))
	%ReturnToBuy.pressed.connect(_open_trade.bind(Page.BUY))
	%Leave.pressed.connect(_leave)
	%Browse.pressed.connect(_open_trade.bind(Page.BUY))
	%Abandon.pressed.connect(_abandon_request)
	%ExitRequest.pressed.connect(_leave)
	%Close.pressed.connect(_back)
	%Less.pressed.connect(_adjust.bind(-1))
	%More.pressed.connect(_adjust.bind(1))
	%Max.pressed.connect(_set_max)
	%SellAll.pressed.connect(_prepare_bulk)
	%Submit.pressed.connect(_submit)
	inventory.changed.connect(_inventory_changed)
	inventory.progression.level_up.connect(func(_id, _level): _inventory_changed())
	for kind in CATALOG.buy_categories:
		var tab := Button.new()
		tab.theme_type_variation = &"CategoryTab"
		tab.custom_minimum_size = Vector2(52, 24)
		tab.text = CATALOG.buy_categories[kind]
		tab.toggle_mode = true
		tab.set_meta("kind", kind)
		tab.pressed.connect(_choose_category.bind(kind))
		%Tabs.add_child(tab)

func _input(event: InputEvent) -> void:
	if player == null or event.is_echo():
		return
	if page == Page.CLOSED:
		if event.is_action_pressed("use_tool") and not player.interaction_blocked and not player.get_node("Tilling").is_working() and player.grid.at_shop_door(player.position):
			if not player.is_moving and (inventory.selected_id() == player.grid.Chest.ITEM or player.grid.chests.has(player.occupied_cell() + player.facing)):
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
	var trading := page in [Page.BUY, Page.SELL]
	var label: Label = %Status if trading else %Speech
	var bubble: Control = label.get_parent()
	label.text = line
	var padding := Vector2(label.offset_left - label.offset_right, label.offset_top - label.offset_bottom)
	var font := label.get_theme_font("font")
	var text_width := font.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
	bubble.size.x = minf(156 if trading else 231, ceilf(text_width) + padding.x + 1)
	bubble.size.y = label.get_minimum_size().y + padding.y
	if not trading:
		%MissingMaterials.hide()
		bubble.position.y = maxf(12, roundf(greeting_center_y - bubble.size.y / 2.0))
	var sheet: Texture2D = TRADE_PORTRAITS if trading else PORTRAITS
	var portrait: TextureRect = %Mood if trading else %Portrait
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
	_say("오늘은 무엇이 필요하니?", Mood.NEUTRAL)
	_choices(true)

func _greeting() -> void:
	var id: String = inventory.progression.requested_recipe_id
	if id.is_empty():
		_say("어서 와! 오늘은 무엇이 필요하니?" if visited else "처음 보는 얼굴이네!\n농사를 시작하려는 거니?", Mood.NEUTRAL if visited else Mood.SURPRISED)
		return
	var recipe: Resource = inventory.progression.recipes[id]
	var item_name: String = recipe.product.display_name
	var intro := ""
	%Abandon.show()
	if not inventory.progression.learned.has(id):
		var shortfall: int = recipe.price - inventory.money
		if shortfall > 0:
			_say("제작법은 준비됐단다. %d원이 더 필요해." % shortfall, Mood.WORRIED)
			return
		if not inventory.purchase(id):
			_say(inventory.purchase_error(id), Mood.WORRIED)
			return
		intro = "%s 제작법이 여기 있단다!\n" % item_name
	var missing: Dictionary[String, int] = {}
	for material: String in recipe.materials:
		var deficit: int = recipe.materials[material] - inventory.quantity(material)
		if deficit > 0:
			missing[material] = deficit
	_show_materials(%MissingMaterials, missing, true)
	if missing.is_empty():
		%Abandon.hide()
		_say(intro + "재료가 다 모였네. 제작대에서 만들어 보렴!", Mood.HAPPY)
	else:
		_say(intro + "이 재료만 더 모아 오렴.", Mood.NEUTRAL)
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
	_say("다음에 또 들러!", Mood.HAPPY)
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
	%BuyTab.set_pressed_no_signal(target == Page.BUY)
	%SellTab.set_pressed_no_signal(target == Page.SELL)
	if page == target:
		return
	page = target
	%Dialogue.hide()
	%Trade.show()
	%Tabs.visible = page == Page.BUY
	_choose_category(category if CATALOG.buy_categories.has(category) else CATALOG.buy_categories.keys()[0])
	if page == Page.BUY:
		%BuyTab.grab_focus()
	elif selected.is_empty():
		%ReturnToBuy.grab_focus()
	else:
		%SellTab.grab_focus()

func _choose_category(kind: int) -> void:
	category = kind
	selected = ""
	amount = 1
	bulk_order.clear()
	_say("필요한 걸 골라 보렴." if page == Page.BUY else "팔고 싶은 물건을 골라 보렴.", Mood.NEUTRAL)
	for tab: Button in %Tabs.get_children():
		tab.set_pressed_no_signal(tab.get_meta("kind") == kind)
	_refresh()

func _inventory_changed() -> void:
	if page in [Page.BUY, Page.SELL]:
		bulk_order.clear()
		_refresh()

func _refresh() -> void:
	var was_empty: bool = %Empty.visible
	var available: Array[String] = []
	for id: String in inventory.catalog:
		var item: Resource = inventory.catalog[id]
		if page == Page.BUY and item.kind == category and CATALOG.offers(item):
			available.append(id)
		elif page == Page.SELL and inventory.quantity(id) > 0 and CATALOG.accepts_sale(item):
			available.append(id)
	if page == Page.BUY and category == CATALOG.RECIPES:
		available.assign(inventory.progression.recipes.keys())
	if selected not in available:
		selected = available[0] if not available.is_empty() else ""
		amount = 1
	for child in %Offers.get_children():
		%Offers.remove_child(child)
		child.queue_free()
	slots.clear()
	for id in available:
		_add_slot(id)
	%Empty.visible = available.is_empty()
	%Content.visible = not %Empty.visible
	%Actions.visible = not %Empty.visible
	%SellAll.visible = page == Page.SELL and not %Empty.visible
	%ReturnToBuy.visible = page == Page.SELL
	%EmptyHint.text = "판매할 수 있는 물건이 없습니다." if page == Page.SELL else "구매할 수 있는 품목이 없습니다."
	if page == Page.SELL:
		if %Empty.visible:
			_say("작물이나 숲에서 모은 재료를 가져오렴.", Mood.NEUTRAL)
		elif was_empty:
			_say("팔고 싶은 물건을 골라 보렴.", Mood.NEUTRAL)
	_show_details()

func _add_slot(id: String) -> void:
	var recipe: Resource = inventory.progression.recipes.get(id)
	var item: Resource = recipe.product if recipe else inventory.catalog[id]
	var offer := OFFER.instantiate()
	%Offers.add_child(offer)
	offer.get_node("Name").text = item.display_name
	offer.get_node("Price/Value").text = "%d원" % (item.buy_price if page == Page.BUY else item.sell_price)
	offer.get_node("Icon").texture = SHOP_ICONS.get(id, item.icon)
	var skill: String = inventory.required_skill(id)
	var level_locked: bool = not skill.is_empty() and inventory.progression.level(skill) < inventory.required_level(id)
	offer.bind_tooltip(item, recipe, inventory, skill if page == Page.BUY else "")
	if recipe:
		_style_recipe_slot(offer, recipe, level_locked)
	elif page == Page.BUY and level_locked:
		offer.get_node("Price/Coin").hide()
		offer.get_node("Price/Value").text = "Lv.%d 잠김" % inventory.required_level(id)
	offer.pressed.connect(_select.bind(id))
	slots[id] = offer

func _style_recipe_slot(offer: Button, recipe: Resource, level_locked: bool) -> void:
	var state := "구매 가능"
	if inventory.progression.learned.has(recipe.id):
		offer.get_node("LearnedCheck").show()
		offer.get_node("Price").hide()
		offer.material = _recipe_tint(0.62, 0.98)
		state = "습득 완료"
	elif level_locked:
		offer.material = _recipe_tint(0.56, 0.72)
		offer.get_node("Icon").material = _recipe_tint(0.25, 0.63)
		var lock: TextureRect = offer.get_node("Price/Coin")
		lock.texture = preload("res://assets/ui/recipe_lock.png")
		lock.custom_minimum_size = Vector2(8, 10)
		offer.get_node("Price/Value").text = "Lv.%d" % recipe.required_level
		state = "잠김, 필요 레벨 %d" % recipe.required_level
	else:
		offer.get_node("Price/Value").text = "%d원" % recipe.price
	offer.accessibility_name = "%s 제작법, %s" % [recipe.product.display_name, state]

func _recipe_tint(saturation: float, brightness: float) -> ShaderMaterial:
	var tint := ShaderMaterial.new()
	tint.shader = preload("res://features/shop/recipe_tint.gdshader")
	tint.set_shader_parameter("saturation", saturation)
	tint.set_shader_parameter("brightness", brightness)
	return tint

func _select(id: String) -> void:
	selected = id
	amount = 1
	bulk_order.clear()
	_say("필요한 걸 골라 보렴." if page == Page.BUY else "얼마나 팔겠니?", Mood.NEUTRAL)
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

func _growth_time(seconds: int) -> String:
	if seconds < 60:
		return "%d초" % seconds
	if seconds % 60 == 0:
		return "%d분" % (seconds / 60)
	return "%d분 %d초" % [seconds / 60, seconds % 60]

func _show_item(item: Resource) -> void:
	var seed: Resource = item
	var produce: Resource
	if item.kind == item.Kind.CROP:
		produce = item
		seed = null
		for candidate in inventory.catalog.values():
			if candidate.crop != null and item.id in [candidate.crop.id, candidate.crop.rare_id]:
				seed = candidate
				break
	elif item.kind == item.Kind.MATERIAL:
		produce = item
		seed = null
	elif item.crop != null:
		produce = inventory.catalog.get(String(item.crop.id))

	%DetailIcon.texture = SHOP_ICONS.get(item.id, item.icon)
	%DetailIcon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if SHOP_ICONS.has(item.id) else TextureRect.STRETCH_KEEP_CENTERED
	%DetailName.text = item.display_name
	var equipment: Resource = item.tilling_tool if item.kind == item.Kind.TOOL else null
	%DetailSubtitle.text = equipment.purpose if equipment != null else "보유 %d개" % inventory.quantity(selected)
	%Info.text = "%s · 성장 시간 %s 단축" % [item.grade, item.reduction_text()] if item is Fertilizer else item.description
	if item.is_rare_produce:
		%Info.text = "희귀 수확물"
	elif item is Fertilizer:
		%Info.text += " · 희귀 %d%%" % item.rare_percent
	%Info.visible = equipment == null and not %Info.text.is_empty()
	%RangeFact.visible = equipment != null
	%ReductionFact.visible = equipment != null and equipment.supported_actions.has("harvest")
	%GrowthFact.visible = equipment != null or (seed != null and seed.crop != null)
	%GrowthKey.text = "작업 시간" if equipment != null else "성장 시간"
	if equipment != null:
		%Growth.text = equipment.duration_text()
		%Reach.text = equipment.range_text()
		%Reduction.text = "%d%%" % equipment.harvest_reduction_percent
		if equipment.supported_actions.has("till"):
			%GrowthKey.text = "경작 시간"
	elif %GrowthFact.visible:
		%Growth.text = _growth_time(seed.crop.growth_seconds)
	%SeedPriceFact.visible = CATALOG.offers(seed)
	if %SeedPriceFact.visible:
		%SeedPriceKey.text = "씨앗 구매" if seed.crop else "구매"
		if equipment != null:
			%SeedPriceKey.text = "가격"
		%SeedPrice.text = "%d원" % seed.buy_price
	%HarvestPriceFact.visible = CATALOG.accepts_sale(produce)
	if %HarvestPriceFact.visible:
		%HarvestPrice.text = "%d원" % produce.sell_price

func _show_materials(list: Container, amounts: Dictionary, deficit := false) -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	for id: String in amounts:
		var item: Resource = inventory.catalog[id]
		var row := HBoxContainer.new()
		row.name = id
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.accessibility_name = "%s %d개" % [item.display_name, amounts[id]]
		if deficit:
			row.mouse_filter = Control.MOUSE_FILTER_PASS
			row.accessibility_name += " 부족"
			row.tooltip_text = row.accessibility_name
		row.add_theme_constant_override("separation", 4 if deficit else 2)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(40, 40) if deficit else Vector2(24, 24)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = item.icon
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		var count := Label.new()
		count.name = "Count"
		count.text = "×%d" % amounts[id]
		if deficit:
			count.theme_type_variation = &"WoodTitle"
			count.add_theme_font_size_override("font_size", 16)
			count.add_theme_color_override("font_color", Color("#973d26"))
		row.add_child(count)
		list.add_child(row)

func _show_details() -> void:
	var recipe: Resource = inventory.progression.recipes.get(selected)
	var item: Resource = recipe.product if recipe else inventory.catalog.get(selected)
	var bulk := not bulk_order.is_empty()
	var limit := _limit()
	amount = clampi(amount, 1, maxi(1, limit))
	%Funds.text = "%d원" % inventory.money
	for id in slots:
		slots[id].set_pressed_no_signal(selected == id)
	if item == null:
		return
	_show_item(item)
	%Quantity.visible = recipe == null
	var learned: bool = recipe != null and inventory.progression.learned.has(selected)
	%Submit.visible = not learned
	%LearnedStatus.visible = learned
	%Total.visible = recipe == null
	%RecipeMaterials.visible = recipe != null
	if recipe:
		var skill: String = inventory.progression.skills[recipe.skill].title
		var level: int = inventory.progression.level(recipe.skill)
		%DetailSubtitle.text = "%s 제작법" % skill
		if not learned and level < recipe.required_level:
			%DetailSubtitle.text = "%s Lv.%d 필요 · 현재 Lv.%d" % [skill, recipe.required_level, level]
		%SeedPriceFact.visible = not learned
		%SeedPriceKey.text = "레시피 가격"
		%SeedPrice.text = "%d원" % recipe.price
		%Info.hide()
		_show_materials(%Ingredients, recipe.materials)
	var unit: int = recipe.price if recipe else (item.buy_price if page == Page.BUY else item.sell_price)
	%Count.text = "%d개" % amount
	%Less.disabled = bulk or amount <= 1
	%More.disabled = bulk or amount >= limit
	%Max.disabled = bulk or limit <= 1
	%SellAll.disabled = not item or bulk
	%Submit.disabled = limit < 1
	%Submit.text = "모두 팔기" if bulk else ("구매" if page == Page.BUY else "판매")
	%Total.text = "합계   %d원" % (inventory.sale_quote(bulk_order) if bulk else amount * unit)
	if page == Page.BUY and not learned and limit <= 0:
		_say(inventory.purchase_error(selected), Mood.WORRIED)

func _prepare_bulk() -> void:
	if page != Page.SELL or selected.is_empty():
		return
	var units := 0
	for id in slots:
		bulk_order[id] = inventory.quantity(id)
		units += int(bulk_order[id])
	_show_details()
	%Count.text = "%d개" % units
	_say("모두 %d개를 팔겠니?" % units, Mood.SURPRISED)

func _submit() -> void:
	if page not in [Page.BUY, Page.SELL] or selected.is_empty() or Time.get_ticks_msec() < next_trade_ms:
		return
	var buying := page == Page.BUY
	var sold_material := false
	var success := false
	if buying:
		success = inventory.purchase(selected, amount)
	else:
		var order := bulk_order.duplicate()
		if order.is_empty():
			order[selected] = amount
		for id in order:
			if inventory.catalog[id].kind == CATALOG.Item.Kind.MATERIAL:
				sold_material = true
		success = inventory.sell(order)
	if not success:
		_show_details()
		return
	next_trade_ms = Time.get_ticks_msec() + 300
	if buying and inventory.progression.recipes.has(selected):
		_say("제작대에서 만들어 보렴!", Mood.HAPPY)
	elif buying and inventory.catalog[selected].kind == CATALOG.Item.Kind.TOOL:
		_say("튼튼한 농기구란다. 잘 쓰거라!", Mood.HAPPY)
	elif sold_material and not selected.is_empty():
		_say("잘 모아 왔구나. 고맙다!", Mood.HAPPY)
	elif not selected.is_empty():
		_say("정성껏 키워 보렴!" if buying else "싱싱한 작물이네! 잘 키웠구나.", Mood.HAPPY)
	elif page == Page.SELL:
		%ReturnToBuy.grab_focus()
	%Chime.play()
	if coin_tween:
		coin_tween.kill()
	%CoinEffect.show()
	%CoinEffect.position.y = 12
	%CoinEffect.modulate.a = 1.0
	coin_tween = create_tween()
	coin_tween.tween_property(%CoinEffect, "position:y", 1, 0.3)
	coin_tween.parallel().tween_property(%CoinEffect, "modulate:a", 0.0, 0.3)
	coin_tween.tween_callback(%CoinEffect.hide)
