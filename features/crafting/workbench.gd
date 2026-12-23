extends ColorRect

const MaterialList := preload("res://features/ui/material_list.gd")
const Categories := preload("res://config/item_categories.gd")
const TABS := {
	Categories.ALL: preload("res://assets/ui/workbench_grid.png"),
	"재배": preload("res://assets/items/fertilizer.png"),
	"도구": preload("res://assets/items/hoe.png"),
	"재료": preload("res://assets/items/wood.png"),
	"설치물": preload("res://assets/items/wooden_chest.png"),
	"음식": preload("res://assets/items/snack.png"),
}
const SUMMARIES := {
	"hoe": "흙을 일구는 도구",
	"mattock": "밭을 넓히는 도구",
	"axe": "나무를 베는 도구",
	"felling_axe": "나무를 베는 도구",
	"wooden_chest": "소지품 12칸 보관",
	"wooden_fence": "울타리 %d개 제작",
	"chopping_block": "장작을 패는 받침대",
	"fertilizer": "작물의 성장을 돕는 비료",
	"twig_bundle": "나뭇가지 %d개 묶음",
}
var empty_slots: Array[Panel] = []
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
	job.stamina = actor.stamina
	%Header.get_node("%Close").pressed.connect(close)
	%Header.get_node("%Close").tooltip_text = "제작대 닫기 (Esc)"
	%Header.get_node("%Title").text = "목조 제작대"
	var hammer := TextureRect.new()
	hammer.texture = preload("res://assets/ui/workbench_hammer.png")
	hammer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := %Header.get_node("%Title").get_parent()
	row.add_child(hammer)
	row.move_child(hammer, 0)
	%Tabs.configure(row, TABS.keys(), TABS)
	%Tabs.filter_changed.connect(_filter_changed)
	for i in %Offers.columns * 3:
		var empty := Panel.new()
		empty.theme_type_variation = &"RecipePaper"
		empty.self_modulate = get_theme_color(&"empty", &"RecipeChoice")
		empty.custom_minimum_size = Vector2(56, 56)
		empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
		%Offers.add_child(empty)
		empty_slots.append(empty)
	%Make.pressed.connect(_make)
	%CancelCraft.pressed.connect(_cancel_craft)
	quantity.get_node("%Less").pressed.connect(_adjust.bind(-1))
	quantity.get_node("%More").pressed.connect(_adjust.bind(1))
	quantity.get_node("%Max").pressed.connect(_set_max)
	inventory.changed.connect(_refresh)
	inventory.progression.changed.connect(_refresh)
	job.finished.connect(_received)
	job.failed.connect(_craft_failed)
	set_process(false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and inventory != null:
		_refresh()

func _input(event: InputEvent) -> void:
	if player == null or event.is_echo():
		return
	if visible and event.is_action_pressed("cancel_work"):
		close()
		get_viewport().set_input_as_handled()

func open() -> void:
	%Tabs.select(Categories.ALL, false)
	player.crafting_open = true
	show()
	_refresh()
	%Header.get_node("%Close").grab_focus()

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

func _listed(recipe: Resource) -> bool:
	var progress = inventory.progression
	if progress.learned.has(recipe.id):
		return true
	return recipe.available and not progress.Life.ITEMS.has(recipe.product.id) and not progress.Life.WOODY_RECIPES.has(recipe.id)

func _matches(recipe: Resource) -> bool:
	return _listed(recipe) and %Tabs.matches(recipe.product)

func _filter_changed() -> void:
	%ListScroll.scroll_vertical = 0
	selected = ""
	batches = 1
	%Acquired.hide()
	_refresh()

func _refresh() -> void:
	if not visible or inventory == null:
		return
	var busy := not job.recipe_id.is_empty()
	var recipes: Dictionary = inventory.progression.recipes
	if %Tabs.is_filtered():
		var products: Array[Resource] = []
		for entry: Resource in recipes.values():
			if _listed(entry):
				products.append(entry.product)
		%Tabs.update_subgroups(products)
	if not recipes.has(selected) or not _matches(recipes[selected]):
		selected = ""
		for recipe: Resource in recipes.values():
			if not _matches(recipe):
				continue
			if selected.is_empty() or inventory.progression.learned.has(recipe.id):
				selected = recipe.id
				if inventory.progression.learned.has(selected):
					break
	%Paper.visible = not selected.is_empty()
	%NoOffers.visible = selected.is_empty()
	%ListScroll.get_parent().visible = not selected.is_empty()
	%Tabs.set_busy(busy)
	if selected.is_empty():
		for card in slots.values():
			card.hide()
		return
	var limit: int = inventory.max_craft_batches(selected)
	batches = job.batches if busy else clampi(batches, 1, maxi(1, limit))
	var reason: String = inventory.craft_error(selected, batches)
	var count := 0
	for recipe: Resource in recipes.values():
		var id: String = recipe.id
		if not slots.has(id) and inventory.progression.Life.ITEMS.has(recipe.product.id) and not inventory.progression.learned.has(id):
			continue
		if not slots.has(id):
			var slot := CARD.instantiate() as Button
			slot.pressed.connect(_select.bind(id))
			%Offers.add_child(slot)
			var index := slots.size()
			for other: String in slots:
				if TABS.keys().find(Categories.group(recipes[other].product)) > TABS.keys().find(Categories.group(recipe.product)):
					index = mini(index, slots[other].get_index())
			%Offers.move_child(slot, index)
			slots[id] = slot
		var card := slots[id]
		card.visible = _matches(recipe)
		if not card.visible:
			continue
		count += 1
		card.disabled = busy
		card.set_pressed_no_signal(id == selected)
		card.refresh(inventory, recipe, reason if id == selected else inventory.craft_error(id, 1))
	for i in empty_slots.size():
		empty_slots[i].visible = i + count < empty_slots.size()
	var recipe: Resource = inventory.progression.recipes[selected]
	%Result.present(recipe, inventory, slots[selected].requirement)
	MaterialList.populate(%Materials, inventory, recipe.materials, MaterialList.Mode.STOCK, batches)
	var progress = inventory.progression
	%CancelCraft.visible = busy
	%Quantity.visible = progress.learned.has(selected) and recipe.product.kind != recipe.product.Kind.TOOL and recipe.batch_limit != 1
	%Status.text = slots[selected].requirement
	%Status.visible = not %Status.text.is_empty()
	%Unlock.text = inventory.unlock_label(selected)
	%Unlock.visible = not %Status.visible and not %Unlock.text.is_empty()
	%Meter.visible = busy
	%Meter.value = job.elapsed / job.duration if busy else 0.0
	quantity.present(batches, limit, busy, tr("회"))
	%Status.add_theme_color_override("font_color", get_theme_color(&"success" if reason.is_empty() else &"error", &"UiPalette"))
	%Title.text = tr(recipe.product.display_name)
	var summary := tr(SUMMARIES.get(recipe.product.id, recipe.description))
	match recipe.product.id:
		"wooden_fence": summary = summary % recipe.output_count
		"twig_bundle": summary = summary % recipe.materials.twig
	if not progress.learned.has(selected) and slots[selected].requirement.is_empty() and recipe.listed_in_shop:
		summary = tr("상점에서 배우기")
	%Description.text = summary
	%Make.disabled = busy or not reason.is_empty()
	%Make.visible = not busy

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

func _received(_item: Resource, _amount: int) -> void:
	%Chime.play()

func _show_feedback(message: String) -> void:
	%PickupText.text = message
	%Acquired.show()
	%Acquired.modulate.a = 1.0
	if pickup:
		pickup.kill()
	pickup = create_tween()
	pickup.tween_interval(0.57)
	pickup.tween_property(%Acquired, "modulate:a", 0.0, 0.4)
	pickup.tween_callback(%Acquired.hide)
