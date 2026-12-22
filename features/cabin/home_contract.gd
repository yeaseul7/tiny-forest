extends ColorRect

signal closed
signal signed
signal talk_requested

const Scale := preload("res://features/ui/ui_scale.gd")
const Calendar := preload("res://game/game_calendar.gd")
const Materials := preload("res://features/ui/material_list.gd")
const Frame := preload("res://features/ui/wood_frame.tscn")
const Home := preload("res://features/cabin/home_build.gd")
const ROOFS := ["빨강", "노랑", "초록", "파랑"]

var player: Node2D
var grid: RefCounted
var bag: RefCounted
var art: Resource
var calendar: Calendar
var panel: NinePatchRect
var body: VBoxContainer
var roof := 0
var site := {}
var back: Callable
var ui_scale := 1.0

func _ready() -> void:
	hide()
	color = Color(0.08, 0.04, 0.02, 0.55)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	texture_filter = TEXTURE_FILTER_NEAREST
	resized.connect(_fit)

func open(actor, farm_art, clock, scale_factor: float, with_talk := false) -> void:
	player = actor
	grid = actor.grid
	bag = actor.inventory
	art = farm_art
	calendar = clock
	roof = grid.CABIN_COLORS.find(grid.cabin_color)
	ui_scale = scale_factor
	show()
	if with_talk:
		_page(tr("우디"), Vector2(380, 146), close)
		_label(body, tr("집 지을 준비가 됐어?"))
		var row := _row(body)
		_button(row, tr("이야기하기"), _talk).grab_focus()
		_button(row, tr("집 짓기"), plans, "TradeButton")
		_button(row, tr("나가기"), close)
	else:
		plans()

func _talk() -> void:
	hide()
	talk_requested.emit()

func close() -> void:
	hide()
	closed.emit()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("cancel_work") or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed):
		back.call()
		get_viewport().set_input_as_handled()

func _fit() -> void:
	if panel:
		panel.size = panel.size.max(body.get_combined_minimum_size() + Vector2(40, 40))
		Scale.center(panel, Scale.safe_area(get_viewport(), get_window()), ui_scale)

func _page(title: String, extent: Vector2, cancel: Callable) -> void:
	back = cancel
	if panel:
		remove_child(panel)
		panel.queue_free()
	panel = Frame.instantiate()
	add_child(panel)
	panel.size = extent
	var paper := Panel.new()
	paper.theme_type_variation = &"DialoguePaper"
	panel.add_child(paper)
	paper.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 8)
	body = VBoxContainer.new()
	panel.add_child(body)
	body.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 20)
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", 9)
	var heading := _label(body, title, "RecipeHeading")
	heading.add_theme_font_size_override("font_size", 18)
	body.minimum_size_changed.connect(_fit)
	_fit()

func _row(parent, gap := 8) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", gap)
	parent.add_child(row)
	return row

func _label(parent, caption: String, style := "Label") -> Label:
	var label := Label.new()
	label.theme_type_variation = style
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label

func _icon(parent, texture: Texture2D, side: int) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.custom_minimum_size = Vector2.ONE * side
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	parent.add_child(icon)
	return icon

func _button(parent, caption: String, action: Callable, style := "QuantityButton") -> Button:
	var button := Button.new()
	button.theme_type_variation = style
	button.text = caption
	button.custom_minimum_size = Vector2(96, 28)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _pair(parent, title: String, value: String, style: String) -> void:
	var row := _row(parent)
	var heading := _label(row, title)
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_label(row, value, style)

func _due() -> String:
	var due := Calendar.new()
	due.played_seconds = calendar.played_seconds + Calendar.DAY_SECONDS * Home.DAYS
	return tr("완공 예정 · %s") % due.date_text()

func _money(amount: int) -> String:
	var digits := str(amount)
	for offset in range(digits.length() - 3, 0, -3):
		digits = digits.insert(offset, ",")
	return digits

func plans() -> void:
	_page(tr("작은 목조 주택"), Vector2(448, 284), close)
	var halves := _row(body, 20)
	var left := VBoxContainer.new()
	halves.add_child(left)
	_icon(left, art.starter_cabins[roof], 106)
	var picker := _row(left, 4)
	for i in ROOFS.size():
		var button := _button(picker, "", _roof.bind(i))
		button.custom_minimum_size = Vector2(34, 32)
		button.tooltip_text = tr(ROOFS[i])
		button.icon = art.starter_cabins[i]
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.toggle_mode = true
		button.button_pressed = i == roof
		button.theme_type_variation = &"TradeButton" if i == roof else &"QuantityButton"
		if i == roof:
			button.grab_focus()
	var right := VBoxContainer.new()
	halves.add_child(right)
	right.custom_minimum_size.x = 205
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 8)
	_pair(right, tr("건축비"), tr("%s / 22,000원") % _money(bag.money), "OfferGain" if bag.money >= Home.COST else "UnmetRequirement")
	var materials := VBoxContainer.new()
	right.add_child(materials)
	Materials.populate(materials, bag, Home.MATERIALS, Materials.Mode.STOCK)
	_label(right, _due())
	var ok: bool = grid.house.can_pay(bag)
	_label(body, tr("지붕 색을 골라 주세요.") if ok else tr("건축비와 재료를 준비해 주세요."), "Label" if ok else "UnmetRequirement")
	var row := _row(body)
	_button(row, tr("나중에 할게"), close)
	_button(row, tr("부지 확인"), inspect, "TradeButton").disabled = not ok

func _roof(index: int) -> void:
	roof = index
	plans()

func inspect() -> void:
	site = grid.house.survey(grid, player.occupied_cell())
	_page(tr("건축 예정 부지"), Vector2(380, 282), plans)
	for y in Home.SIZE.y:
		var row := _row(body, 6)
		for x in Home.SIZE.x:
			var cell: Vector2i = site.lot.position + Vector2i(x, y)
			var tile := ColorRect.new()
			tile.color = Color("94ac6c")
			tile.custom_minimum_size = Vector2(42, 36)
			row.add_child(tile)
			if cell in site.blocked:
				tile.color = Color("77503c")
			elif site.plants.has(cell):
				tile.color = Color("c36a48")
				_icon(tile, bag.catalog[site.plants[cell]].icon, 30).position = Vector2(6, 3)
			elif cell in site.fields:
				tile.color = Color("e5b34f")
	if site.error != "":
		_label(body, site.error, "UnmetRequirement")
	else:
		_label(body, tr("초록 · 빈터    노랑 · 농지    빨강 · 작물"))
	var actions := _row(body)
	_button(actions, tr("돌아가기"), plans).grab_focus()
	_button(actions, tr("다음"), _warn if site.fields else confirm, "TradeButton").disabled = site.error != ""

func _warn() -> void:
	_page(tr("우디"), Vector2(412, 180), close)
	_label(body, tr("집이 텐트보다 커서 밭을 조금 걷어 내야 해."))
	if site.plants:
		_label(body, tr("여기 심은 작물도 수확하지 않고 치워도 괜찮겠어?"))
	_button(_row(body), tr("부지 확인"), losses).grab_focus()

func losses() -> void:
	_page(tr("건축 예정 부지"), Vector2(366, 254 + 49 * maxi(0, ceili(site.crops.size() / 2.0) - 1)), close)
	var row: HBoxContainer
	var index := 0
	for id in site.crops:
		if index % 2 == 0:
			row = _row(body, 24)
		var crop := _row(row, 4)
		_icon(crop, bag.catalog[id].icon, 40)
		_label(crop, "%s ×%d" % [tr(bag.catalog[id].display_name), site.crops[id]], "RecipeHeading")
		index += 1
	_pair(body, tr("사라지는 농지"), tr("%d칸") % site.fields.size(), "UnmetRequirement")
	_pair(body, tr("사라지는 작물"), tr("%d포기") % site.plants.size(), "UnmetRequirement")
	_label(body, tr("제거한 작물은 돌려받을 수 없어요.") if site.plants else tr("건축 후에는 농지를 되돌릴 수 없어요."), "UnmetRequirement")
	row = _row(body, 14)
	var later := _button(row, tr("나중에 할게"), close)
	later.add_theme_stylebox_override("focus", later.get_theme_stylebox("pressed", "OfferSlot"))
	later.add_theme_color_override("font_focus_color", Color("703913"))
	later.grab_focus()
	_button(row, tr("그대로 진행"), confirm, "DangerButton")

func confirm() -> void:
	_page(tr("건축 의뢰"), Vector2(370, 230), close)
	var row := _row(body)
	_icon(row, art.starter_cabins[roof], 50)
	_label(row, tr("작은 목조 주택") + " · " + tr(ROOFS[roof]))
	var costs := PackedStringArray([tr("22,000원")])
	for id in Home.MATERIALS:
		costs.append("%s ×%d" % [tr(bag.catalog[id].display_name), Home.MATERIALS[id]])
	_label(body, "  ·  ".join(costs))
	_label(body, _due())
	_label(body, tr("착공하면 취소할 수 없어요."), "UnmetRequirement")
	row = _row(body)
	_button(row, tr("취소"), close).grab_focus()
	_button(row, tr("의뢰하기"), _sign, "TradeButton")

func _sign() -> void:
	if not grid.house.sign(grid, bag, player.occupied_cell(), calendar.elapsed_days, grid.CABIN_COLORS[roof], site):
		plans()
		return
	signed.emit()
	_page(tr("우디"), Vector2(370, 168), close)
	_label(body, tr("그럼 바로 시작할게. 그동안 텐트는 써도 돼."))
	_label(body, _due(), "OfferGain")
	_button(_row(body), tr("확인"), close, "TradeButton").grab_focus()
