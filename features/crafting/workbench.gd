extends ColorRect

const OFFER := preload("res://features/shop/offer_row.tscn")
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
	%Less.pressed.connect(_adjust.bind(-1))
	%More.pressed.connect(_adjust.bind(1))
	inventory.changed.connect(_refresh)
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

func _adjust(step: int) -> void:
	batches = clampi(batches + step, 1, _batch_limit())
	_refresh()

func _batch_limit() -> int:
	var recipe: Resource = inventory.progression.recipes[selected]
	return maxi(1, (recipe.product.max_quantity - inventory.quantity(recipe.product.id)) / recipe.output_count)

func _refresh() -> void:
	if not visible or inventory == null:
		return
	for id in slots.keys():
		if not inventory.progression.learned.has(id):
			slots[id].queue_free()
			slots.erase(id)
	for id: String in inventory.progression.recipes:
		if not inventory.progression.learned.has(id):
			continue
		var recipe: Resource = inventory.progression.recipes[id]
		if not inventory.progression.learned.has(selected):
			selected = id
		if not slots.has(id):
			var slot := OFFER.instantiate() as Button
			slot.get_node("Icon").texture = recipe.product.icon
			slot.get_node("Name").text = recipe.product.display_name
			slot.get_node("Price").hide()
			slot.pressed.connect(_select.bind(id))
			%Grid.add_child(slot)
			slots[id] = slot
		slots[id].disabled = not job.recipe_id.is_empty()
		slots[id].set_pressed_no_signal(id == selected)
	var recipe: Resource = inventory.progression.recipes[selected]
	%Icon.texture = recipe.product.icon
	%Title.text = recipe.product.display_name
	%Description.text = recipe.description
	var tool: Resource = recipe.product.tilling_tool
	%Stats.visible = tool != null
	if tool:
		%Stats.text = "%s · %s · %s" % [tool.purpose, tool.duration_text(), tool.range_text()]
	batches = mini(batches, _batch_limit()) if job.recipe_id.is_empty() else job.batches
	for child in %Materials.get_children():
		%Materials.remove_child(child)
		child.queue_free()
	for id: String in recipe.materials:
		var needed: int = recipe.materials[id] * batches
		var row := HBoxContainer.new()
		var icon := TextureRect.new()
		icon.texture = inventory.catalog[id].icon
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(20, 20)
		row.add_child(icon)
		var label := Label.new()
		label.text = "%s  %d / %d" % [inventory.catalog[id].display_name, inventory.quantity(id), needed]
		label.add_theme_color_override("font_color", Color("#486338") if inventory.quantity(id) >= needed else Color("#973d26"))
		row.add_child(label)
		%Materials.add_child(row)
	var busy := not job.recipe_id.is_empty()
	var reason: String = inventory.craft_error(selected, batches)
	%Status.text = "제작 중" if busy else reason
	%Meter.visible = busy
	%Meter.value = job.elapsed / job.duration if busy else 0.0
	%Count.text = "%d개" % (recipe.output_count * batches)
	%Less.disabled = busy or batches <= 1
	%More.disabled = busy or batches >= _batch_limit()
	%Make.disabled = busy or not reason.is_empty()
	%Make.text = "제작 · %s초" % String.num(recipe.seconds * batches, 1).trim_suffix(".0")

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
	%Acquired.position.y = 261
	pickup.tween_property(%Acquired, "position:y", 255.0, 0.18)
	pickup.tween_interval(0.57)
	pickup.tween_property(%Acquired, "modulate:a", 0.0, 0.4)
	pickup.tween_callback(%Acquired.hide)
