extends Node2D

const Home := preload("res://features/cabin/home_build.gd")
const Meal := preload("res://features/cooking/camp_meal.gd")
# 504px 실내 원화에서 아궁이 외곽을 맞추고, 조리 중인 솥과 불도 같은 축으로 반전한다.
const SOURCE := Rect2(0, -91, 121, 91)
const WIDTH := 504.0
const RIGHT := Rect2(331, 71, 137, 103)

static func footprint(side: int) -> Rect2:
	var x := RIGHT.position.x if side > 0 else WIDTH - RIGHT.end.x
	return Rect2(x, RIGHT.end.y - 32, RIGHT.size.x, 32)

var home: Home
@onready var fire: Sprite2D = $Fire
@onready var pot: Sprite2D = $Pot
@onready var stew: Sprite2D = $Stew

func get_rect() -> Rect2:
	return SOURCE

func place(side: int) -> void:
	visible = side != 0
	set_process(visible)
	if visible:
		var ratio := RIGHT.size / SOURCE.size
		var origin := Vector2(RIGHT.position.x, RIGHT.end.y)
		if side < 0:
			origin.x = WIDTH - origin.x
		transform = Transform2D(Vector2(side * ratio.x, 0), Vector2(0, ratio.y), origin)
		_refresh()

func _process(_delta: float) -> void:
	# 조리 창이 열려 실내 이동이 멈춘 동안에도 실제 조리 상태를 따른다.
	if is_visible_in_tree():
		_refresh()

func _refresh() -> void:
	var meal: Meal = home.kitchen.meals.get(Home.STOVE)
	var heating := home.is_heating()
	fire.visible = heating
	stew.visible = meal != null and meal.ready and not meal.burnt
	pot.visible = meal != null and not stew.visible
	if pot.visible:
		# 불이 꺼졌을 때는 닫힌 솥만 남기고 위쪽 수증기를 숨긴다.
		pot.region_enabled = not heating
		pot.offset.y = 0 if heating else pot.region_rect.position.y
		pot.self_modulate = Color("77635a") if meal.burnt else Color.WHITE
