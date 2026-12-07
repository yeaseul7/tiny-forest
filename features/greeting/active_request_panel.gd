extends PanelContainer

const Greeting := preload("res://features/greeting/first_greeting.gd")
const FarmGrid := preload("res://features/farm/farm_grid.gd")

var _greeting: Greeting
var _inventory: RefCounted

func configure(greeting: Greeting, inventory: RefCounted, grid: FarmGrid) -> void:
	_greeting = greeting
	_inventory = inventory
	greeting.finished.connect(_refresh)
	greeting.feast_changed.connect(_refresh)
	greeting.lesson_changed.connect(_refresh)
	grid.workbench_placed.connect(_refresh)
	inventory.changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	if _greeting.feast == Greeting.Feast.ACTIVE:
		$Content/Title.text = tr("마을 잔치")
		$Content/Prepare.present_task(tr("내 밭 시금치 %d포기 챙기기") % Greeting.FEAST_QUANTITY, _greeting.is_request_ready(_inventory))
		$Content/Prepare.show()
		$Content/Action.present_task(tr("이장님 댁에 시금치 전달") if _greeting.has_house else tr("이장님께 시금치 전달"), false)
	elif _greeting.lesson == Greeting.Lesson.ASSIGNED:
		$Content/Title.text = tr("이장님의 부탁")
		$Content/Prepare.hide()
		$Content/Action.present_task(tr("목조 제작대에서\n소똥 비료 1개 만들기"), false)
	elif _greeting.has_pending_workbench_request(_inventory):
		$Content/Title.text = tr("이장님의 부탁")
		$Content/Prepare.hide()
		$Content/Action.present_task(tr("목조 제작대 설치하기"), false)
	else:
		hide()
		return
	show()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_greeting):
		_refresh()
