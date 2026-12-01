extends ColorRect

const CATALOG = preload("res://config/shop/farm_shop.tres")
const PORTRAITS = preload("res://assets/portraits/shopkeeper.png")
const SLOT = preload("res://assets/ui/slot.png")
const SELECTED_SLOT = preload("res://assets/ui/slot_gold.png")
enum Page { CLOSED, ENTERING, TALK, BUY, SELL, LEAVING }
enum Mood { NEUTRAL, HAPPY, SURPRISED, WORRIED }

var inventory: RefCounted
var player: Node2D
var page := Page.CLOSED
var visited := false
var category: int
var selected := ""
var amount := 1
var bulk_order := {}
var next_trade_ms := 0
var coin_tween: Tween
var slots: Dictionary[String, Button] = {}

func configure(model: RefCounted, actor: Node2D) -> void:
	inventory = model
	player = actor
	%BuyMenu.pressed.connect(_open_trade.bind(Page.BUY))
	%SellMenu.pressed.connect(_open_trade.bind(Page.SELL))
	%Leave.pressed.connect(_leave)
	%Close.pressed.connect(_back)
	%Less.pressed.connect(_adjust.bind(-1))
	%More.pressed.connect(_adjust.bind(1))
	%Max.pressed.connect(_set_max)
	%SellAll.pressed.connect(_prepare_bulk)
	%Submit.pressed.connect(_submit)
	inventory.changed.connect(_inventory_changed)
	for kind in CATALOG.buy_categories:
		var tab := Button.new()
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
			get_viewport().set_input_as_handled()
			_enter()
	elif event.is_action_pressed("cancel_work"):
		get_viewport().set_input_as_handled()
		if page in [Page.BUY, Page.SELL]:
			_back()
		elif page == Page.TALK:
			_leave()

func _say(line: String, face: Mood) -> void:
	%Speech.text = line
	%Status.text = line
	var region := AtlasTexture.new()
	region.atlas = PORTRAITS
	region.region = Rect2(face * 96, 0, 96, 112)
	%Portrait.texture = region
	%Mood.texture = region

func _choices(enabled: bool) -> void:
	for button in [%BuyMenu, %SellMenu, %Leave]:
		button.visible = enabled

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
	_say("어서 와! 오늘은 무엇이 필요하니?" if visited else "처음 보는 얼굴이네! 농사를 시작하려는 거니?", Mood.NEUTRAL if visited else Mood.SURPRISED)
	visited = true
	%Dialogue.show()
	%Dialogue.self_modulate.a = 0
	%Owner.modulate.a = 0
	%Speech.modulate.a = 0
	%Portrait.modulate.a = 0
	var greet := create_tween()
	greet.tween_property(%Portrait, "modulate:a", 1.0, 0.16)
	greet.tween_property(%Dialogue, "self_modulate:a", 1.0, 0.12)
	greet.parallel().tween_property(%Owner, "modulate:a", 1.0, 0.12)
	greet.parallel().tween_property(%Speech, "modulate:a", 1.0, 0.12)
	await greet.finished
	page = Page.TALK
	_choices(true)
	%BuyMenu.grab_focus()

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
	_say("오늘은 무엇이 필요하니?", Mood.NEUTRAL)
	%BuyMenu.grab_focus()

func _open_trade(target: Page) -> void:
	if page != Page.TALK:
		return
	page = target
	%Dialogue.hide()
	%Trade.show()
	%Tabs.visible = page == Page.BUY
	%SellAll.visible = page == Page.SELL
	%Title.text = "농장 상점 · " + ("구매" if page == Page.BUY else "판매")
	_choose_category(CATALOG.buy_categories.keys()[0])
	%Close.grab_focus()

func _choose_category(kind: int) -> void:
	category = kind
	selected = ""
	amount = 1
	bulk_order.clear()
	_say("필요한 걸 골라 보렴." if page == Page.BUY else "팔고 싶은 작물을 골라 보렴.", Mood.NEUTRAL)
	for tab: Button in %Tabs.get_children():
		tab.set_pressed_no_signal(tab.get_meta("kind") == kind)
	_refresh()

func _inventory_changed() -> void:
	if page in [Page.BUY, Page.SELL]:
		bulk_order.clear()
		_refresh()

func _refresh() -> void:
	var available: Array[String] = []
	for id: String in inventory.catalog:
		var item: Resource = inventory.catalog[id]
		if page == Page.BUY and item.kind == category and CATALOG.offers(item):
			available.append(id)
		elif page == Page.SELL and inventory.quantity(id) > 0 and CATALOG.buys_produce(item):
			available.append(id)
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
	%Empty.text = "판매할 수 있는 작물이 없습니다." if page == Page.SELL else "구매할 수 있는 품목이 없습니다."
	_show_details()

func _add_slot(id: String) -> void:
	var item: Resource = inventory.catalog[id]
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 123
	%Offers.add_child(column)
	var button := Button.new()
	button.custom_minimum_size = Vector2(46,46)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.icon = item.icon
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.tooltip_text = item.display_name
	button.pressed.connect(_select.bind(id))
	column.add_child(button)
	slots[id] = button
	var caption := Label.new()
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 12)
	var value := ("%s원" % item.buy_price) if page == Page.BUY else ("%s개" % inventory.quantity(id))
	caption.text = "%s  %s" % [item.display_name, value]
	column.add_child(caption)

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
	var item: Resource = inventory.catalog[selected]
	if inventory.quantity(selected) == 0 and inventory.bag_index("") < 0:
		return 0
	return mini(item.max_quantity - inventory.quantity(selected), floori(float(inventory.money) / item.buy_price))

func _adjust(step: int) -> void:
	amount = clampi(amount + step, 1, maxi(1, _limit()))
	_show_details()

func _set_max() -> void:
	amount = maxi(1, _limit())
	_show_details()

func _show_details() -> void:
	var item: Resource = inventory.catalog.get(selected)
	var bulk := not bulk_order.is_empty()
	var limit := _limit()
	amount = clampi(amount, 1, maxi(1, limit))
	%Funds.text = "%d원" % inventory.money
	for id in slots:
		var style := StyleBoxTexture.new()
		style.texture = SELECTED_SLOT if selected == id else SLOT
		for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:
			style.set_texture_margin(side, 7)
		slots[id].add_theme_stylebox_override("normal", style)
		slots[id].add_theme_stylebox_override("hover", style if selected == id else _highlight(style))
		slots[id].add_theme_stylebox_override("pressed", _highlight(style))
	%DetailIcon.texture = item.icon if item else null
	%DetailName.text = item.display_name if item else ""
	%Info.text = item.description if item else ""
	if item and item.crop:
		if not item.description.is_empty():
			%Info.text += "\n"
		%Info.text += "물 준 뒤 수확까지 %d초" % item.crop.growth_seconds
	var unit: int = (item.buy_price if page == Page.BUY else item.sell_price) if item else 0
	%Stock.text = "보유 %d개  ·  개당 %d원" % [inventory.quantity(selected), unit] if item else ""
	%Count.text = "%d개" % amount if item else "0개"
	%Less.disabled = bulk or amount <= 1
	%More.disabled = bulk or amount >= limit
	%Max.disabled = bulk or limit <= 1
	%SellAll.disabled = not item or bulk
	%Submit.disabled = limit < 1
	%Submit.text = "모두 팔기" if bulk else ("구매" if page == Page.BUY else "판매")
	%Total.text = "합계   %d원" % (inventory.sale_quote(bulk_order) if bulk else amount * unit)
	if page == Page.BUY and item and limit <= 0:
		_say(inventory.purchase_error(selected), Mood.WORRIED)

func _highlight(style: StyleBoxTexture) -> StyleBoxTexture:
	var result := style.duplicate() as StyleBoxTexture
	result.texture = SELECTED_SLOT
	return result

func _prepare_bulk() -> void:
	if page != Page.SELL:
		return
	var units := 0
	for id in slots:
		bulk_order[id] = inventory.quantity(id)
		units += int(bulk_order[id])
	_show_details()
	%Count.text = "%d개" % units
	_say("수확물 %d개를 전부 팔겠니?" % units, Mood.SURPRISED)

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
	_say("정성껏 키워 보렴!" if buying else "싱싱한 작물이네! 잘 키웠구나.", Mood.HAPPY)
	%Chime.play()
	if coin_tween:
		coin_tween.kill()
	%CoinEffect.show()
	%CoinEffect.position.y = 269
	%CoinEffect.modulate.a = 1.0
	coin_tween = create_tween()
	coin_tween.tween_property(%CoinEffect, "position:y", 246, 0.3)
	coin_tween.parallel().tween_property(%CoinEffect, "modulate:a", 0.0, 0.3)
	coin_tween.tween_callback(%CoinEffect.hide)
