extends Sprite2D

const Home := preload("res://features/cabin/home_build.gd")
const Meal := preload("res://features/cooking/camp_meal.gd")
var home: Home
@onready var fire: Sprite2D = $Fire
@onready var pot: Sprite2D = $Pot
@onready var stew: Sprite2D = $Stew

func place(side: int) -> void:
	visible = side != 0
	set_process(visible)
	if visible:
		# 배경 원본의 중앙선을 기준으로 아궁이와 조리 도구까지 함께 반전한다.
		transform = Transform2D(Vector2(side, 0), Vector2.DOWN, Vector2.ZERO if side > 0 else Vector2(384, 0))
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
