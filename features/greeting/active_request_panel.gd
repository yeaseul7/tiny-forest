extends PanelContainer

signal fold_requested(folded: bool)

const Greeting := preload("res://features/greeting/first_greeting.gd")
const FarmGrid := preload("res://features/farm/farm_grid.gd")

var _greeting: Greeting
var _inventory: RefCounted
var _has_shop: bool
var _grid: FarmGrid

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
	_grid = grid
	greeting.shop_page_changed.connect(_refresh)
	greeting.shop_order.rare_request_changed.connect(_refresh)
	greeting.shop_order.wood_request_changed.connect(_refresh)
	greeting.finished.connect(_refresh)
	greeting.feast_changed.connect(_refresh)
	greeting.festival_announced_now.connect(_refresh)
	greeting.festival_weather_changed.connect(_refresh)
	greeting.kimjang_changed.connect(_refresh)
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
		var crop: Resource = _inventory.catalog[request.seed_id()].crop
		order_task = tr("상점에 %s 배달") % tr(crop.display_name) + "  %d/%d" % [request.count_items(request.basket(_inventory)), request.QUANTITY]
	elif offer_order:
		order_task = tr("상점에서 주문 받기")
	_present($Content/OrderTitle, $Content/Order, tr("상점 주인 · 첫 납품"), order_task)
	var rare_task := ""
	if request.can_offer_rare_request(_inventory):
		rare_task = tr("이장님 댁 앞에서 의뢰 받기") if _greeting.has_house else tr("%s 찾아가기") % tr("이장님")
	elif request.rare_request_active():
		rare_task = tr("직접 기른 희귀 채소 한 포기 전달") + "  %d/1" % int(request.can_deliver_rare_crop(_inventory))
	_present($Content/HoeTitle, $Content/Hoe, tr("이장님 · 몸보신할 채소 한 포기"), rare_task)
	var wood_task := ""
	if request.repair_payment_pending(_inventory):
		wood_task = tr("상점에서 평상 수리 사례 받기")
	elif request.woody_active():
		wood_task = tr("우디에게 목재 가져가기 %d/%d") % [request.wood_in_bag(_inventory), request.WOOD_GOAL]
	elif _greeting.has_woody and request.can_offer_wood_request(_inventory):
		wood_task = tr("평상 수리에 대해 우디와 이야기하기")
	_present($Content/RepairTitle, $Content/Repair, tr("마을회관 평상 수리"), wood_task)
	var woody_task := _woody_task()
	var woody_title := tr("우디 만나기") if _greeting.woody == Greeting.Woody.INTRODUCED else tr("우디의 목공 요령")
	_present($Content/WoodyTitle, $Content/Woody, woody_title, woody_task)
	var setup_task := tr("목조 제작대 설치하기") if _greeting.needs_first_workbench(_inventory) else ""
	_present($Content/SetupTitle, $Content/Setup, tr("첫 농사 준비"), setup_task)
	var headman_task := ""
	var title := tr("이장님 · 입주를 환영하네")
	if _greeting.feast == Greeting.Feast.ACTIVE:
		var quantity := mini(Greeting.feast_quantity, _inventory.progression.history.count("harvest", Greeting.FEAST_CROP.id))
		headman_task = tr("시금치 수확하기") + "  %d/%d" % [quantity, Greeting.feast_quantity]
		if quantity == Greeting.feast_quantity:
			headman_task = tr("이장님께 첫 수확 알리기")
	elif _greeting.can_offer_feast() and setup_task.is_empty():
		headman_task = tr("%s 찾아가기") % tr("이장님")
	elif _greeting.festival_announced() and not _greeting.feast_held:
		title = tr("마을 잔치")
		headman_task = tr("날이 개면 이장님 댁 앞 마당으로") if _greeting.festival_rain else tr("이장님 댁 앞 깃발 쪽으로")
	elif _greeting.can_announce_festival(_inventory):
		title = tr("마을 잔치")
		headman_task = tr("%s 찾아가기") % tr("이장님")
	elif _greeting.kimjang == Greeting.Kimjang.ACTIVE:
		var quantity := _crop_count(Greeting.KIMJANG_CROP.id, Greeting.KIMJANG_QUANTITY)
		title = tr("이장님 · 김장 준비 완료") if quantity == Greeting.KIMJANG_QUANTITY else tr("이장님 · 김장 준비")
		headman_task = tr("이장님께 쪽파 전달") + "  %d/%d" % [quantity, Greeting.KIMJANG_QUANTITY]
	_present($Content/Title, $Content/Action, title, headman_task)
	var lesson_task := ""
	if _greeting.lesson == Greeting.Lesson.READY:
		lesson_task = tr("이장님 찾아가기")
	elif _greeting.lesson == Greeting.Lesson.ASSIGNED:
		if _inventory.progression.history.count("first_manure_applied") > 0:
			lesson_task = tr("이장님 찾아가기")
		else:
			lesson_task = tr("소똥 비료를 만들어 작물에 주기")
	_present($Content/LessonTitle, $Content/Lesson, tr("이장님 · 밭에 주는 첫 거름"), lesson_task)
	var count := 0
	for heading: Label in [$Content/SetupTitle, $Content/Title, $Content/LessonTitle, $Content/OrderTitle, $Content/HoeTitle, $Content/RepairTitle, $Content/WoodyTitle]:
		if heading.visible:
			count += 1
	$Summary.text = tr("의뢰 (%d)") % count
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
		Greeting.Woody.INTRODUCED:
			# 처음 찾아가는 길이므로 누구인지와 어디 사는지를 함께 적는다.
			return tr("목수 우디 찾아가기") + "\n" + tr("%s 목공소") % tr(Greeting.woody_place(_grid))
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
