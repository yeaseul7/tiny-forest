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
	grid.house.kitchen.meal_stage_changed.connect(_on_stage)
	var header := $Menu/Choices/Header
	var title: Label = header.get_node("%Title")
	title.text = tr("모닥불")
	var row := title.get_parent()
	var flame := TextureRect.new()
	flame.texture = preload("res://assets/structures/campfire_frames.tres").get_frame_texture(&"burn", 2)
	flame.custom_minimum_size = Vector2(24, 24)
	flame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	flame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(flame)
	row.move_child(flame, 0)
	for action: Button in [%Rest, %Toggle]:
		action.reparent(row, false)
		row.move_child(action, row.get_child_count() - 2)
	header.get_node("%Close").tooltip_text = tr("닫기 (Esc)")
	header.get_node("%Close").pressed.connect(close)
	%Recipes.pressed.connect(_collect)
	%Wood/Add.pressed.connect(_tend.bind(grid.SPLIT_PRODUCT))
	%Coal/Add.pressed.connect(_tend.bind(Meal.CHARCOAL))
	%Toggle.pressed.connect(_tend.bind(""))
	%Rest.pressed.connect(_rest)
	%Start.pressed.connect(_start)
	%Cancel.pressed.connect(_take.bind(true))
	for socket: Control in [%Current, %Next, %Later, %Third, %Input, %SideInput, %Output]:
		socket.get_node("Paper").self_modulate = Color.WHITE
		socket.get_node("Paper").theme_type_variation = &"BagSlot"
		socket.mouse_filter = Control.MOUSE_FILTER_STOP
		if socket.custom_minimum_size.x == 48:
			socket.get_node("Tool").set_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	for dish: Resource in inventory.catalog.values():
		if dish is Food:
			var button: Button = Slot.instantiate()
			button.custom_minimum_size = Vector2(48, 48)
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

func open(target: Vector2i, indoor := false) -> void:
	if visible or (not indoor and player.interaction_blocked):
		return
	grid = player.grid.house.kitchen if indoor else player.grid
	%Rest.visible = not indoor
	$Menu/Choices/Header.get_node("%Title").text = tr("주방") if indoor else tr("모닥불")
	if not grid.campfires.has(target):
		return
	cell = target
	player.crafting_open = true
	show()
	set_process(true)
	if grid.meals.has(cell):
		_process(0.0)
		if %Recipes.visible:
			%Recipes.grab_focus()
		elif %Rest.visible and not %Rest.disabled:
			%Rest.grab_focus()
		else:
			%Toggle.grab_focus()
	else:
		_prepare_dishes()

func close() -> void:
	player.crafting_open = false
	set_process(false)
	hide()

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("cancel_work"):
		close()
		get_viewport().set_input_as_handled()

func _rest() -> void:
	close()
	player.sit_by_fire(cell)

func _tend(fuel: String) -> void:
	var message: String = grid.tend_fire(cell, inventory) if fuel.is_empty() else grid.add_fuel(cell, inventory, fuel)
	if fuel.is_empty():
		close()
		notice.emit(message)
	else:
		# 다음 연료를 바로 이어 넣을 수 있게 순서와 남은 시간을 갱신한다.
		_process(0.0)
	changed.emit()

func _take(cancel: bool) -> void:
	if not grid.take_meal(cell, inventory, cancel):
		close()
		notice.emit(tr("인벤토리 공간이 부족해요."))
		return
	close()
	changed.emit()
	collected.emit()

func _collect() -> void:
	if not grid.meals.has(cell):
		return
	if grid.meals[cell].burnt:
		if grid.discard_burnt(cell, inventory):
			close()
			changed.emit()
	elif grid.meals[cell].ready:
		_take(false)

func _prepare_dishes() -> void:
	var first: Food
	var count := 0
	var available := 0
	var paired := false
	for id in slots:
		var dish: Food = inventory.catalog[id]
		slots[id].visible = dish.unlocked(inventory)
		if not slots[id].visible:
			continue
		count += 1
		paired = paired or not dish.side_ingredient.is_empty()
		var missing: bool = not dish.can_prepare(inventory)
		if not missing:
			%Slots.move_child(slots[id], available)
			available += 1
			if first == null:
				first = dish
	# 해금 후에도 조리법 전체와 재료·조리 버튼이 한 화면에 들어오도록 한다.
	var compact := count > 6
	var dense := count > 12 or paired
	%Slots.columns = 6 if dense else (4 if compact else 3)
	%Slots.add_theme_constant_override("h_separation", 4 if dense else 8)
	%Slots.add_theme_constant_override("v_separation", 2 if dense else (4 if compact else 6))
	for button: Button in slots.values():
		button.custom_minimum_size = Vector2.ONE * (30 if dense else (36 if compact else 48))
		button.get_node("Slot").custom_minimum_size = button.custom_minimum_size
		button.get_node("Slot/Tool").set_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 2 if compact else 5)
	if first == null:
		first = inventory.catalog[slots.keys()[0]]
	_select(first)
	slots[first.id].grab_focus()

func _select(dish: Food) -> void:
	selected = dish
	for id in slots:
		var food: Food = inventory.catalog[id]
		slots[id].present_dish(food, food.can_prepare(inventory), id == dish.id)
	_process(0.0)

func _start() -> void:
	if visible and %Start.visible and grid.start_cooking(cell, selected.id, inventory):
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
	var active: String = grid.current_fuel(cell)
	var queue: Array = grid.fuel_queues.get(cell, [])
	var current: float = queue[0].seconds if not queue.is_empty() else fuel
	var coal := active == Meal.CHARCOAL
	var unit: float = grid.CHARCOAL_SECONDS if coal else grid.BURN_SECONDS
	var pending := maxi(0, ceili(current / unit) - 1)
	var charge := current - pending * unit
	%Charge.max_value = unit
	%Charge.value = charge
	%Duration.text = _clock(charge) if fuel > 0 else ""
	%Flame.text = (tr("숯불") if coal else tr("장작불")) if fuel > 0 else tr("불 꺼짐")
	%Total.text = tr("남은 불 %s") % _clock(fuel) if pending > 0 or queue.size() > 1 else ""
	%Current/Tool.texture = inventory.catalog[active].icon if fuel > 0 else null
	%Current/Paper.theme_type_variation = &"SelectedBagSlot" if fuel > 0 else &"BagSlot"
	%Current.tooltip_text = tr(inventory.catalog[active].display_name) if fuel > 0 else ""
	_show_queue(queue, active, pending)
	_show_fuel(%Wood, grid.SPLIT_PRODUCT, tr("장작"), grid.BURN_SECONDS)
	_show_fuel(%Coal, Meal.CHARCOAL, tr("숯"), grid.CHARCOAL_SECONDS)
	%Rest.disabled = not %Rest.visible or fuel <= 0 or not player.can_rest_at(cell)
	%Toggle.disabled = fuel <= 0 and (%Wood/Add.disabled and %Coal/Add.disabled)
	%Toggle.text = tr("불 끄기") if fuel > 0 else tr("불 붙이기")
	_show_meal(grid.meals.get(cell), active, queue)

# 저장할 때 합친 같은 연료도 대기 칸에는 투입한 개수대로 표시한다.
func _show_queue(queue: Array, id: String, pending: int) -> void:
	var index := 1
	for socket: Control in [%Next, %Later, %Third]:
		if pending == 0 and index < queue.size():
			id = queue[index].id
			var unit: float = grid.CHARCOAL_SECONDS if id == Meal.CHARCOAL else grid.BURN_SECONDS
			pending = ceili(queue[index].seconds / unit)
			index += 1
		var item: Resource = inventory.catalog[id] if pending > 0 else null
		socket.get_node("Tool").texture = item.icon if item else null
		socket.tooltip_text = tr(item.display_name) if item else ""
		if item:
			pending -= 1
	%More.visible = pending > 0 or index < queue.size()

func _show_fuel(row: Control, id: String, title: String, seconds: float) -> void:
	var item: Resource = inventory.catalog[id]
	var count: int = inventory.quantity(id)
	row.get_node("Stock/Icon").texture = item.icon
	row.get_node("Stock/Count").text = str(count)
	row.get_node("Stock").tooltip_text = tr(item.description)
	row.get_node("Name").text = title
	row.get_node("Duration").text = "+" + tr("%d분") % int(seconds / 60)
	var add: Button = row.get_node("Add")
	add.disabled = grid.raining or count == 0
	add.accessibility_name = tr("장작 넣기") if id == grid.SPLIT_PRODUCT else tr("숯 넣기")

func _show_material(row: HBoxContainer, item: Resource) -> void:
	var count: int = inventory.quantity(item.id)
	var icon: TextureRect = row.get_child(0)
	var title: Label = row.get_child(1)
	var amount: Label = row.get_child(2)
	icon.texture = item.icon
	title.text = tr(item.display_name)
	title.clip_text = true
	title.tooltip_text = title.text
	amount.text = "%d / 1" % count
	amount.theme_type_variation = &"UnmetRequirement" if count == 0 else &""

func _show_meal(meal: Meal, active: String, queue: Array) -> void:
	var lit := not active.is_empty()
	var cooking := meal != null and not meal.ready
	var was_cancelling: bool = %Cancel.has_focus()
	var ready := meal != null and meal.ready
	var burnt := meal != null and meal.burnt
	%Bonus.visible = not burnt and (ready or active == Meal.CHARCOAL)
	%Bonus.text = tr("조리 완료") if ready else tr("조리 시간 -20%")
	%Gain.visible = not burnt
	%Sprout.visible = not burnt
	%Slots.visible = meal == null
	%Material.visible = meal == null
	%Clock.visible = meal == null
	%Seconds.visible = meal == null
	%Start.visible = meal == null
	%Flow.visible = meal != null
	%Recipes.visible = ready
	%Cancel.visible = cooking
	var dish: Food = meal.food if meal else selected
	var crop: Resource = inventory.catalog[dish.ingredient]
	%DishName.text = tr(dish.display_name)
	%Gain.text = "+%d" % dish.stamina_gain
	%Gain.tooltip_text = tr("체력 회복")
	var side: Resource = inventory.catalog.get(dish.side_ingredient)
	var paired := meal == null and side != null
	if %SideMaterial.visible != paired:
		%Slots.get_parent().add_theme_constant_override("separation", 3 if paired else 6)
		%SideMaterial.visible = paired
	%SideInput.visible = meal != null and side != null
	if not meal:
		_show_material(%Material, crop)
		if side:
			_show_material(%SideMaterial, side)
		var enough := dish.can_prepare(inventory)
		var duration := Meal.seconds_for(selected.cook_seconds, queue)
		%Seconds.text = tr("%s초") % String.num(duration, 1).trim_suffix(".0")
		%Seconds.tooltip_text = tr("조리 시간")
		%Start.disabled = not enough or not lit
		%Start.text = tr("요리하기") if enough else tr("재료 부족")
		return
	if was_cancelling and not cooking:
		%Recipes.grab_focus()
	%Recipes.text = tr("가져가기")
	%Input/Tool.texture = crop.icon
	%Input.tooltip_text = tr(crop.display_name)
	if side:
		%SideInput/Tool.texture = side.icon
		%SideInput.tooltip_text = tr(side.display_name)
	%Output/Tool.texture = meal.food.icon
	%Output.tooltip_text = tr(meal.food.display_name)
	%Output/Paper.theme_type_variation = &"SelectedBagSlot" if meal.ready and not meal.burnt else &"BagSlot"
	%Output/Tool.modulate = Color.WHITE if meal.ready else Color(1, 1, 1, 0.55)
	%Status.theme_type_variation = &"RecipeHeading"
	%Heat.theme_type_variation = &"WorkGauge" if cooking else &"TimeGauge"
	%Heat.max_value = meal.food.cook_seconds if cooking else Meal.GRACE
	%Heat.value = meal.elapsed if cooking else Meal.GRACE - meal.extra_heat
	if cooking:
		var left := Meal.seconds_for(meal.food.cook_seconds - meal.elapsed, meal.fuel_queue)
		%Status.text = tr("조리 중 %s") % _clock(left) if lit else tr("불을 다시 피워 주세요.")
	elif meal.burnt:
		%Recipes.text = tr("탄 음식 치우기")
		%Output/Tool.modulate = Color(0.27, 0.21, 0.18)
		%Status.text = tr("음식이 탔어요.")
		%Status.theme_type_variation = &"UnmetRequirement"
	elif lit:
		%Status.text = tr("타기까지 %d초") % ceili(meal.remaining)
		if meal.stage == Meal.Stage.WARNING:
			%Status.theme_type_variation = &"UnmetRequirement"
	else:
		%Status.text = tr("불 꺼짐")
