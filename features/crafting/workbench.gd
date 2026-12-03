extends ColorRect

const CARD := preload("res://features/crafting/recipe_card.tscn")
var job := preload("res://features/crafting/craft_job.gd").new()
var inventory: RefCounted
var player: Node2D
var selected := ""
var batches := 1
var pickup: Tween
var slots: Dictionary[String, Button] = {}

func configure(model: RefCounted, actor: Node2D) -> void:
	inventory = model
	player = actor
	job.inventory = model
	%Close.pressed.connect(close)
	%Make.pressed.connect(_make)
	%CancelCraft.pressed.connect(_cancel_craft)
	%CancelRequest.pressed.connect(inventory.progression.clear_request)
	%Less.pressed.connect(_adjust.bind(-1))
	%More.pressed.connect(_adjust.bind(1))
	inventory.changed.connect(_refresh)
	inventory.progression.changed.connect(_refresh)
	job.finished.connect(_received)
	set_process(false)

func _input(event: InputEvent) -> void:
	if player == null or event.is_echo():
		return
	if visible and event.is_action_pressed("cancel_work"):
		close()
	elif not visible and event.is_action_pressed("use_tool") and not player.interaction_blocked and not player.get_node("Tilling").is_working() and player.grid.at_workbench(player.position):
		player.crafting_open = true
		show()
		_refresh()
		%Close.grab_focus()
	else:
		return
	get_viewport().set_input_as_handled()

func close() -> void:
	job.cancel()
	set_process(false)
	if pickup:
		pickup.kill()
	%Acquired.hide()
	player.crafting_open = false
	hide()

func _make() -> void:
	if job.start(selected, batches):
		%Acquired.hide()
		set_process(true)
		_refresh()
		%CancelCraft.grab_focus()

func _cancel_craft() -> void:
	job.cancel()
	set_process(false)
	_refresh()
	if not %Make.disabled:
		%Make.grab_focus()

func _adjust(step: int) -> void:
	batches = clampi(batches + step, 1, _batch_limit())
	_refresh()

func _batch_limit() -> int:
	var recipe: Resource = inventory.progression.recipes[selected]
	if recipe.product.max_quantity == 0:
		return inventory.bag_size() * inventory.store.limit
	return maxi(1, (recipe.product.max_quantity - inventory.quantity(recipe.product.id)) / recipe.output_count)

func _refresh() -> void:
	if not visible or inventory == null:
		return
	var busy := not job.recipe_id.is_empty()
	if selected.is_empty():
		selected = inventory.progression.recipes.keys().front()
		for id: String in inventory.progression.recipes:
			if inventory.progression.learned.has(id):
				selected = id
				break
	batches = job.batches if busy else mini(batches, _batch_limit())
	var reason: String = inventory.craft_error(selected, batches)
	for id: String in inventory.progression.recipes:
		var recipe: Resource = inventory.progression.recipes[id]
		if not slots.has(id):
			var slot := CARD.instantiate() as Button
			slot.pressed.connect(_select.bind(id))
			slot.get_node("RequestRecipe").pressed.connect(_request_recipe.bind(id))
			%Grid.add_child(slot)
			slots[id] = slot
		var card := slots[id]
		card.disabled = busy
		card.refresh(inventory, recipe, reason if id == selected else inventory.craft_error(id, 1))
		card.set_pressed_no_signal(id == selected)
		card.get_node("Slot/Selection").visible = card.button_pressed
	var recipe: Resource = inventory.progression.recipes[selected]
	%Result.get_node("Tool").texture = recipe.product.icon
	%Title.text = recipe.product.display_name
	%Result.tooltip_text = recipe.description
	for child in %Materials.get_children():
		%Materials.remove_child(child)
		child.queue_free()
	var inputs: Array[Control] = []
	for id: String in recipe.materials:
		var needed: int = recipe.materials[id] * batches
		var row := HBoxContainer.new()
		row.name = id
		row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		row.add_theme_constant_override("separation", 5)
		row.tooltip_text = "%s · 보유 %d개 / 필요 %d개" % [inventory.catalog[id].display_name, inventory.quantity(id), needed]
		row.accessibility_name = row.tooltip_text
		%Materials.add_child(row)
		inputs.append(row)
		var icon := TextureRect.new()
		icon.texture = inventory.catalog[id].icon
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(32, 32)
		row.add_child(icon)
		var label := Label.new()
		label.name = "Count"
		label.text = "%d / %d" % [inventory.quantity(id), needed]
		label.add_theme_color_override("font_color", Color("#486338") if inventory.quantity(id) >= needed else Color("#973d26"))
		row.add_child(label)
	%Links.setup(%Result, inputs)
	%Status.text = "" if busy else reason
	if not inventory.progression.learned.has(selected):
		%Status.text = slots[selected].requirement
	var progress = inventory.progression
	var requested: bool = progress.requested_recipe_id == selected
	var eligible: bool = progress.eligible_for_request(selected)
	%CancelRequest.visible = requested and not busy
	%CancelCraft.visible = busy
	%Make.visible = not busy and not eligible
	for control in [%Less, %More, %Count]:
		control.visible = progress.learned.has(selected)
	if eligible and requested:
		%Status.text = "상점 주인에게 말을 거세요."
	elif eligible and not progress.requested_recipe_id.is_empty():
		%Status.text = "기존 의뢰를 먼저 중단하세요."
	%Meter.visible = busy
	%Meter.value = job.elapsed / job.duration if busy else 0.0
	%Count.text = "%d개" % (recipe.output_count * batches)
	%Less.disabled = busy or batches <= 1
	%More.disabled = busy or batches >= _batch_limit()
	%Make.disabled = busy or not reason.is_empty()
	%Time.text = "총 %s초" % String.num(recipe.seconds * batches, 1).trim_suffix(".0")

func _request_recipe(id: String) -> void:
	if job.recipe_id.is_empty() and inventory.progression.request_recipe(id):
		_select(id)
		slots[id].grab_focus()

func _select(id: String) -> void:
	selected = id
	batches = 1
	%Acquired.hide()
	_refresh()

func _process(delta: float) -> void:
	job.advance(delta)
	if job.recipe_id.is_empty():
		set_process(false)
		_refresh()
	else:
		%Meter.value = job.elapsed / job.duration

func _received(item: Resource, amount: int) -> void:
	%Chime.play()
	%PickupIcon.texture = item.icon
	%PickupText.text = "%s +%d" % [item.display_name, amount]
	%Acquired.show()
	%Acquired.modulate.a = 1.0
	if pickup:
		pickup.kill()
	pickup = create_tween()
	%Acquired.position.y = 276
	pickup.tween_property(%Acquired, "position:y", 270.0, 0.18)
	pickup.tween_interval(0.57)
	pickup.tween_property(%Acquired, "modulate:a", 0.0, 0.4)
	pickup.tween_callback(%Acquired.hide)
