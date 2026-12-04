extends ColorRect

const MaterialList := preload("res://features/ui/material_list.gd")
var category := ""
@onready var catalog = %Catalog
@onready var quantity = %Quantity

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
	%Header.get_node("%Close").pressed.connect(close)
	%Header.get_node("%Close").tooltip_text = tr("제작대 닫기 (Esc)")
	%Header.get_node("%Title").text = tr("목조 제작대")
	catalog.get_node("%NoOffers").text = tr("제작법이 없습니다.")
	var categories := {}
	for recipe: Resource in inventory.progression.recipes.values():
		if (recipe.available or inventory.progression.learned.has(recipe.id)) and not recipe.category.is_empty():
			categories[recipe.category] = recipe.category
	if not categories.is_empty():
		category = categories.keys()[0]
	var tabs = catalog.get_node("%Tabs")
	tabs.add_theme_constant_override("h_separation", 1)
	tabs.configure(categories, &"RecipeTab")
	var offers := catalog.get_node("%Offers") as GridContainer
	offers.add_theme_constant_override("h_separation", 2)
	offers.add_theme_constant_override("v_separation", 2)
	tabs.category_chosen.connect(_category_chosen)
	tabs.select(category)
	%Make.pressed.connect(_make)
	%CancelCraft.pressed.connect(_cancel_craft)
	%RequestRecipe.pressed.connect(_request_recipe.bind(""))
	%CancelRequest.pressed.connect(inventory.progression.clear_request)
	quantity.get_node("%Less").pressed.connect(_adjust.bind(-1))
	quantity.get_node("%More").pressed.connect(_adjust.bind(1))
	quantity.get_node("%Max").pressed.connect(_set_max)
	inventory.changed.connect(_refresh)
	inventory.progression.changed.connect(_refresh)
	job.finished.connect(_received)
	job.failed.connect(_craft_failed)
	set_process(false)

func _input(event: InputEvent) -> void:
	if player == null or event.is_echo():
		return
	if visible and event.is_action_pressed("cancel_work"):
		close()
	elif not visible and event.is_action_pressed("use_tool") and not player.interaction_blocked and not player.get_node("Tilling").is_working() and player.grid.at_workbench(player.position):
		if player.get_node("Tilling").targets_forage() or player.get_node("Tilling").targets_boundary_work() or inventory.selected_id() in [player.grid.Chest.ITEM, player.grid.BUNDLE_ITEM, player.grid.SPRINKLER_ITEM] or player.grid.has_storage_at(player.occupied_cell() + player.facing):
			return
		player.crafting_open = true
		show()
		_refresh()
		%Header.get_node("%Close").grab_focus()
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
	_show_feedback(tr("제작 취소"))
	job.cancel()
	set_process(false)
	_refresh()
	if not %Make.disabled:
		%Make.grab_focus()

func _adjust(step: int) -> void:
	batches = clampi(batches + step, 1, maxi(1, inventory.max_craft_batches(selected)))
	_refresh()

func _set_max() -> void:
	batches = maxi(1, inventory.max_craft_batches(selected))
	_refresh()

func _category_chosen(value: String) -> void:
	if not job.recipe_id.is_empty():
		return
	catalog.get_node("%Tabs").select(value)
	if value == category:
		return
	category = value
	catalog.get_node("%ListScroll").scroll_vertical = 0
	for id: String in inventory.progression.recipes:
		var recipe: Resource = inventory.progression.recipes[id]
		if (recipe.available or inventory.progression.learned.has(id)) and recipe.category == category:
			_select(id)
			break

func _refresh() -> void:
	if not visible or inventory == null:
		return
	var busy := not job.recipe_id.is_empty()
	if selected.is_empty() or (not inventory.progression.recipes[selected].available and not inventory.progression.learned.has(selected)):
		selected = ""
		for recipe: Resource in inventory.progression.recipes.values():
			if recipe.category == category and (recipe.available or inventory.progression.learned.has(recipe.id)) and (selected.is_empty() or inventory.progression.learned.has(recipe.id)):
				selected = recipe.id
				if inventory.progression.learned.has(selected):
					break
	%Detail.visible = not selected.is_empty()
	catalog.get_node("%NoOffers").visible = selected.is_empty()
	if selected.is_empty():
		return
	var limit: int = inventory.max_craft_batches(selected)
	batches = job.batches if busy else clampi(batches, 1, maxi(1, limit))
	var reason: String = inventory.craft_error(selected, batches)
	for id: String in inventory.progression.recipes:
		var recipe: Resource = inventory.progression.recipes[id]
		if not recipe.available and not inventory.progression.learned.has(id):
			continue
		if not slots.has(id):
			var slot := CARD.instantiate() as Button
			slot.pressed.connect(_select.bind(id))
			slot.mouse_entered.connect(_show_recipe_hint.bind(id))
			slot.mouse_exited.connect(_clear_hint)
			catalog.get_node("%Offers").add_child(slot)
			slots[id] = slot
		var card := slots[id]
		card.visible = recipe.category == category
		card.disabled = busy
		card.refresh(inventory, recipe, reason if id == selected else inventory.craft_error(id, 1))
		card.set_pressed_no_signal(id == selected)
		card.get_node("Slot/Selection").visible = card.button_pressed
	var recipe: Resource = inventory.progression.recipes[selected]
	%Result.get_node("Tool").texture = recipe.product.icon
	%Result.tooltip_text = ""
	if not %Result.mouse_entered.is_connected(_show_result_hint):
		%Result.mouse_entered.connect(_show_result_hint)
		%Result.mouse_exited.connect(_clear_hint)
	MaterialList.populate(%Materials, inventory, recipe.materials, MaterialList.Mode.STOCK, batches)
	%Status.text = ""
	if not inventory.progression.learned.has(selected):
		%Status.text = slots[selected].requirement if not slots[selected].requirement.is_empty() else tr("제작법 미습득")
	if inventory.progression.requested_recipe_id == selected and not inventory.progression.learned.has(selected):
		%Status.text = tr("의뢰 중")
	if busy:
		%Status.text = tr("제작 중")
	for tab in catalog.get_node("%Tabs").get_children():
		tab.disabled = busy
	var progress = inventory.progression
	var requested: bool = progress.requested_recipe_id == selected
	var eligible: bool = progress.eligible_for_request(selected)
	%CancelRequest.visible = requested and not busy
	%CancelCraft.visible = busy
	%Quantity.visible = progress.learned.has(selected) and recipe.product.kind != recipe.product.Kind.TOOL and recipe.batch_limit != 1
	if eligible and not requested and not progress.requested_recipe_id.is_empty():
		%Status.text = tr("기존 의뢰를 먼저 중단하세요.")
	%Status.visible = not %Status.text.is_empty()
	%Meter.visible = busy
	%Meter.value = job.elapsed / job.duration if busy else 0.0
	quantity.present(batches, limit, busy, tr("회"))
	%Status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	%Status.add_theme_color_override("font_color", Color("#486338") if reason.is_empty() else Color("#973d26"))
	%Title.text = tr(recipe.product.display_name)
	%Make.disabled = busy or not reason.is_empty()
	%Make.visible = not busy and (progress.learned.has(selected) or not eligible)
	%RequestRecipe.visible = not busy and eligible and not requested
	%RequestRecipe.disabled = not progress.requested_recipe_id.is_empty()
	%Time.text = tr("총 %s초") % String.num(recipe.seconds * batches, 1).trim_suffix(".0")
	%Hint.hide()

func _request_recipe(id: String) -> void:
	var recipe_id := selected if id.is_empty() else id
	if job.recipe_id.is_empty() and inventory.progression.request_recipe(recipe_id):
		_select(recipe_id)
		slots[recipe_id].grab_focus()

func _show_result_hint() -> void:
	if inventory != null and inventory.progression.recipes.has(selected):
		%Hint.text = tr(inventory.progression.recipes[selected].description)
		%Hint.show()

func _show_recipe_hint(id: String) -> void:
	if inventory != null and inventory.progression.recipes.has(id):
		var card: Button = slots[id]
		%Hint.text = card.accessibility_name
		%Hint.show()

func _clear_hint() -> void:
	%Hint.hide()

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

func _craft_failed(reason: String) -> void:
	if reason == tr(inventory.MISSING_MATERIALS):
		%Acquired.hide()
	else:
		_show_feedback(reason)
	_refresh()

func _received(item: Resource, amount: int) -> void:
	%Chime.play()
	_show_feedback(tr("제작 완료 · %s +%d") % [tr(item.display_name), amount], item.icon)

func _show_feedback(message: String, icon: Texture2D = null) -> void:
	%PickupIcon.texture = icon
	%PickupIcon.visible = icon != null
	%PickupText.text = message
	%Acquired.show()
	%Acquired.modulate.a = 1.0
	if pickup:
		pickup.kill()
	pickup = create_tween()
	pickup.tween_interval(0.57)
	pickup.tween_property(%Acquired, "modulate:a", 0.0, 0.4)
	pickup.tween_callback(%Acquired.hide)
