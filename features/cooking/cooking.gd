extends ColorRect

signal changed
signal notice(text: String)
signal collected
const Food = preload("res://config/cooked_food.gd")
const Meal = preload("res://features/cooking/camp_meal.gd")
const Slot = preload("res://features/crafting/recipe_card.tscn")
var player: Node2D
var inventory: RefCounted
var grid: RefCounted
var cell: Vector2i
var slots: Dictionary[String, Button] = {}
var selected: Food

func configure(actor: Node2D, items: RefCounted) -> void:
	player = actor
	inventory = items
	grid = actor.grid
	grid.meal_stage_changed.connect(_on_stage)
	$Menu/Choices/MenuHeader.get_node("%Title").text = tr("모닥불")
	$Frame/Header.get_node("%Title").text = tr("모닥불 요리")
	for header in [$Menu/Choices/MenuHeader, $Frame/Header]:
		var flame := TextureRect.new()
		flame.texture = preload("res://assets/structures/campfire_frames.tres").get_frame_texture(&"burn", 2)
		flame.custom_minimum_size = Vector2(20, 20)
		flame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		flame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var row: Control = header.get_node("%Title").get_parent()
		row.add_child(flame)
		row.move_child(flame, 0)
		$Frame/FuelRow/Icon.texture = flame.texture
		header.get_node("%Close").tooltip_text = tr("닫기 (Esc)")
		header.get_node("%Close").pressed.connect(close)
	%Recipes.pressed.connect(_recipes)
	%Fuel.pressed.connect(_tend.bind(true))
	%Toggle.pressed.connect(_tend.bind(false))
	%Rest.pressed.connect(_rest)
	%Start.pressed.connect(_start)
	%Cancel.pressed.connect(_take.bind(true))
	for dish: Resource in inventory.catalog.values():
		if dish is Food:
			var button: Button = Slot.instantiate()
			button.custom_minimum_size = Vector2(56, 56)
			button.pressed.connect(_select.bind(dish))
			slots[dish.id] = button
			%Slots.add_child(button)
	set_process(false)

func _on_stage(meal: Meal) -> void:
	var title := tr(meal.food.display_name)
	match meal.stage:
		Meal.Stage.READY:
			notice.emit(tr("%s 완성! 불에서 내려 주세요.") % title)
		Meal.Stage.WARNING:
			notice.emit(tr("%s · 곧 타요! 서둘러 가져가세요.") % title)
		Meal.Stage.BURNT:
			notice.emit(tr("%s · 음식이 탔어요.") % title)

func open(target: Vector2i) -> void:
	if visible or player.interaction_blocked or not grid.campfires.has(target):
		return
	cell = target
	player.crafting_open = true
	show()
	set_process(true)
	_menu()

func _menu() -> void:
	$Frame.hide()
	$Menu.show()
	_process(0.0)
	if not %Recipes.disabled:
		%Recipes.grab_focus()
	else:
		%Cancel.grab_focus()

func close() -> void:
	player.crafting_open = false
	set_process(false)
	hide()

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("cancel_work"):
		if $Frame.visible:
			_menu()
		else:
			close()
		get_viewport().set_input_as_handled()

func _rest() -> void:
	close()
	player.sit_by_fire(cell)

func _tend(fuel: bool) -> void:
	var message: String = grid.tend_fire(cell, inventory, fuel)
	close()
	changed.emit()
	notice.emit(message)

func _take(cancel: bool) -> void:
	if not grid.take_meal(cell, inventory, cancel):
		close()
		notice.emit(tr("인벤토리 공간이 부족해요."))
		return
	close()
	changed.emit()
	collected.emit()

func _recipes() -> void:
	if grid.meals.has(cell):
		if grid.meals[cell].burnt:
			if grid.discard_burnt(cell, inventory):
				close()
				changed.emit()
		elif grid.meals[cell].ready:
			_take(false)
		return
	$Menu.hide()
	$Frame.show()
	var first: Food
	var available := 0
	for id in slots:
		var dish: Food = inventory.catalog[id]
		var missing: bool = inventory.quantity(dish.ingredient) == 0
		if not missing:
			%Slots.move_child(slots[id], available)
			available += 1
			if first == null:
				first = dish
	if first == null:
		first = inventory.catalog[slots.keys()[0]]
	_select(first)
	slots[first.id].grab_focus()

func _select(dish: Food) -> void:
	selected = dish
	for id in slots:
		var food: Food = inventory.catalog[id]
		slots[id].present_dish(food, inventory.quantity(food.ingredient) > 0, id == dish.id)
	%Dish.texture = dish.icon
	%DishName.text = tr(dish.display_name)
	var crop: Resource = inventory.catalog[dish.ingredient]
	%Crop.texture = crop.icon
	%CropName.text = tr(crop.display_name)
	var count: int = inventory.quantity(crop.id)
	%Count.text = "%d / 1" % count
	%Count.theme_type_variation = &"UnmetRequirement" if count == 0 else &""
	%Gain.add_theme_color_override("font_color", get_theme_color("success", "UiPalette"))
	%Gain.text = "+%d" % dish.stamina_gain
	%Seconds.text = tr("%d초") % dish.cook_seconds
	_process(0.0)

func _start() -> void:
	if visible and $Frame.visible and grid.start_cooking(cell, selected.id, inventory):
		close()
		changed.emit()

func _clock(seconds: float) -> String:
	var total := ceili(seconds)
	return "%02d:%02d" % [total / 60, total % 60]

func _process(_delta: float) -> void:
	if not grid.campfires.has(cell):
		close()
		return
	var fuel: float = grid.campfires[cell]
	if $Frame.visible:
		if fuel <= 0:
			_menu()
			return
		%Time.text = tr("남은 불 %s") % _clock(fuel)
		%Burn.max_value = grid.BURN_SECONDS
		%Burn.value = fuel
		%Start.disabled = inventory.quantity(selected.ingredient) == 0
		return
	var meal: Meal = grid.meals.get(cell)
	var cooking := meal != null and not meal.ready
	%Recipes.disabled = cooking or (meal == null and fuel <= 0)
	var burnt := meal != null and meal.burnt
	%Recipes.icon = meal.food.icon if meal and not burnt else null
	%Recipes.tooltip_text = tr(meal.food.display_name) if meal else ""
	%Recipes.expand_icon = true
	if cooking:
		%Recipes.text = tr("조리 중 %s") % _clock(meal.food.cook_seconds - meal.elapsed) if fuel > 0 else tr("불을 다시 피워 주세요.")
	else:
		%Recipes.text = tr("가져가기") if meal else tr("요리하기")
	%Status.visible = not cooking
	%Status.text = tr(meal.food.display_name) if meal else tr("남은 불 %s") % _clock(fuel)
	%Status.theme_type_variation = &""
	if burnt:
		%Recipes.text = tr("탄 음식 치우기")
		%Status.text = tr("음식이 탔어요.")
		%Status.theme_type_variation = &"UnmetRequirement"
	elif meal and meal.ready and fuel > 0:
		%Status.text = tr("타기까지 %d초") % ceili(meal.remaining)
		if meal.stage == Meal.Stage.WARNING:
			%Status.theme_type_variation = &"UnmetRequirement"
	%Cancel.visible = cooking
	%Fuel.visible = fuel > 0
	%Fuel.disabled = inventory.quantity(grid.SPLIT_PRODUCT) == 0
	%Rest.disabled = fuel <= 0 or not player.can_rest_at(cell)
	%Toggle.disabled = fuel <= 0 and (grid.raining or inventory.quantity(grid.SPLIT_PRODUCT) == 0)
	%Toggle.text = tr("불 끄기") if fuel > 0 else tr("불 붙이기")
