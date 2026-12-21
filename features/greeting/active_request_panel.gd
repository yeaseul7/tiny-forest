extends PanelContainer

signal fold_requested(folded: bool)

const Greeting := preload("res://features/greeting/first_greeting.gd")
const FarmGrid := preload("res://features/farm/farm_grid.gd")

var _greeting: Greeting
var _inventory: RefCounted
var _has_shop: bool
var _board: RefCounted
var _poppy: Node

func track_poppy(visit: Node) -> void:
	_poppy = visit
	visit.changed.connect(_refresh)
	_refresh()

func track_board(board: RefCounted) -> void:
	_board = board
	_board.changed.connect(_refresh)
	_refresh()

func set_folded(folded: bool) -> void:
	$Content.visible = not folded
	$Summary.visible = folded
	$FoldIndicator.text = "▼" if folded else "▲"

func covers_pointer(event: InputEvent) -> bool:
	return event is InputEventMouse and is_visible_in_tree() and get_global_rect().has_point(event.position)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if event.pressed:
			fold_requested.emit($Content.visible)

func configure(greeting: Greeting, inventory: RefCounted, grid: FarmGrid) -> void:
	_greeting = greeting
	_inventory = inventory
	_has_shop = grid.shop_bounds.has_area()
	greeting.shop_page_changed.connect(_refresh)
	greeting.finished.connect(_refresh)
	greeting.kimjang_changed.connect(_refresh)
	greeting.dinner_plan_changed.connect(_refresh)
	greeting.woody_changed.connect(_refresh)
	inventory.changed.connect(_refresh)
	inventory.progression.changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	var request := _greeting.shop_order
	var ordered := request.active(_inventory)
	var offer_order: bool = _has_shop and _greeting.can_offer_shop_order(_inventory)
	var order_task := ""
	if ordered:
		var crop: Resource = _inventory.catalog[Greeting.ShopOrder.CROP_ID]
		order_task = tr("상점에 %s 배달") % tr(crop.display_name) + "  %d/%d" % [request.count_items(request.basket(_inventory)), request.QUANTITY]
	elif offer_order:
		order_task = tr("상점에서 주문 받기")
	_present($Content/OrderTitle, $Content/Order, tr("상점 주인 · 첫 납품"), order_task)
	var woody_task := _woody_task()
	var woody_title := tr("우디의 목공 요령")
	if _greeting.met_at_tent:
		woody_task = ""
	_present($Content/WoodyTitle, $Content/Woody, woody_title, woody_task)
	var setup_task := tr("목조 제작대 설치하기") if _greeting.shopkeeper_returned and _greeting.needs_first_workbench(_inventory) else ""
	_present($Content/SetupTitle, $Content/Setup, tr("첫 농사 준비"), setup_task)
	var headman_task := ""
	var title := ""
	if _greeting.kimjang == Greeting.Kimjang.ACTIVE:
		var quantity := _crop_count(Greeting.KIMJANG_CROP.id, Greeting.KIMJANG_QUANTITY)
		title = tr("이장님 · 김장 준비 완료") if quantity == Greeting.KIMJANG_QUANTITY else tr("이장님 · 김장 준비")
		headman_task = tr("이장님께 쪽파 전달") + "  %d/%d" % [quantity, Greeting.KIMJANG_QUANTITY]
	_present($Content/Title, $Content/Action, title, headman_task)
	var fence_task := ""
	if _poppy != null and _poppy.stage == _poppy.Stage.FENCE:
		fence_task = tr("밭 주변에 울타리 설치하기") + "  %d/%d" % [_poppy.fence_count(), _poppy.GOAL]
	_present($Content/PoppyTitle, $Content/Poppy, tr("뽀삐야! 안돼!"), fence_task)
	var gift_task := tr("18시부터 부부에게 선물 전달") if _greeting.dinner_gift_planned else ""
	_present($Content/DinnerTitle, $Content/Dinner, tr("부부의 저녁 초대"), gift_task)
	var count := 0
	for heading: Label in [$Content/SetupTitle, $Content/Title, $Content/OrderTitle, $Content/WoodyTitle, $Content/PoppyTitle, $Content/DinnerTitle]:
		if heading.visible:
			count += 1
	if _board != null:
		var lines := PackedStringArray()
		for card: Dictionary in _board.cards:
			if card.has("until"):
				var amount: int = _board.available(card)
				var task := tr("%s %d / %d") % [tr(_inventory.catalog[card.id].display_name), amount, card.qty]
				if amount == card.qty:
					task += " · " + tr(_board.PLACES[card.who])
				lines.append(task)
		$Content/BoardTitle.visible = not lines.is_empty()
		$Content/BoardTasks.visible = not lines.is_empty()
		$Content/BoardTasks.text = "\n".join(lines)
		count += lines.size()
	$Summary.text = tr("이벤트 (%d)") % count
	visible = count > 0

func _crop_count(id: String, goal: int) -> int:
	var amount := 0
	for count: int in _inventory.harvest_for_delivery(id, goal, false).values():
		amount += count
	return amount

func _present(heading: Label, row: Control, title: String, task: String) -> void:
	heading.visible = not task.is_empty()
	row.visible = heading.visible
	if heading.visible:
		heading.text = title
		row.present_task(task, false)

func _woody_task() -> String:
	if not _greeting.has_woody:
		return ""
	var hatchet := Greeting.has_hatchet(_inventory)
	var chopped := Greeting.has_chopped(_inventory)
	match _greeting.woody:
		Greeting.Woody.MET:
			if chopped:
				return tr("우디와 벌목 이야기하기")
			return tr("우디와 손도끼 이야기하기") if hatchet else tr("손도끼 제작")
		Greeting.Woody.AXE:
			return tr("우디와 벌목 이야기하기") if chopped else tr("손도끼로 나무 베기")
	return ""

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_greeting):
		_refresh()
