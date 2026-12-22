extends Button

var dish: Resource
var requirement := ""
var paper := &"learned"

func _ready() -> void:
	$Slot/Tool.offset_left = 8
	$Slot/Tool.offset_top = 8
	$Slot/Tool.offset_right = -8
	$Slot/Tool.offset_bottom = -8
	mouse_entered.connect(_paint)
	mouse_exited.connect(_paint)
	focus_entered.connect(_paint)
	focus_exited.connect(_paint)

func _paint() -> void:
	var highlight := not disabled and (is_hovered() or has_focus())
	if dish != null:
		$Slot/Paper.theme_type_variation = &"SelectedBagSlot" if button_pressed else &"BagSlot"
		$Slot/Paper.self_modulate = get_theme_color("hovered") if highlight and not button_pressed else Color.WHITE
		return
	var shade := paper
	if button_pressed:
		shade = &"selected"
	elif highlight:
		shade = &"locked_hovered" if paper == &"locked" else &"hovered"
	$Slot/Paper.theme_type_variation = &"SelectedRecipePaper" if button_pressed else &"RecipePaper"
	$Slot/Paper.self_modulate = get_theme_color(shade)

func refresh(inventory: RefCounted, recipe: Resource, craft_error: String) -> void:
	var learned: bool = inventory.progression.learned.has(recipe.id)
	requirement = "" if learned else inventory.purchase_lock_reason(recipe.id)
	var locked := not requirement.is_empty()
	paper = &"locked" if locked else (&"learned" if learned else &"available")
	$Slot/Lock.visible = locked
	var tint: ShaderMaterial = $Slot/Tool.material
	var ready := learned and craft_error.is_empty()
	tint.set_shader_parameter("saturation", 0.40 if locked else (1.0 if ready else (0.75 if learned else 0.55)))
	tint.set_shader_parameter("brightness", 0.90 if locked else (1.0 if ready else 0.91))
	_paint()
	$Slot.present(recipe, inventory, requirement)
	accessibility_name = $Slot.accessibility_name
	accessibility_description = $Slot.accessibility_description
	tooltip_text = $Slot.tooltip_text

func present_dish(food: Resource, available: bool, chosen: bool) -> void:
	dish = food
	$Slot/Lock.hide()
	$Slot/Tool.texture = food.icon
	$Slot/Tool.material.set_shader_parameter("saturation", 1.0 if available else 0.15)
	$Slot/Tool.material.set_shader_parameter("brightness", 1.0 if available else 0.76)
	tooltip_text = tr(food.display_name)
	accessibility_name = tooltip_text
	set_pressed_no_signal(chosen)
	_paint()

func _make_custom_tooltip(title: String) -> Object:
	if dish != null:
		return preload("res://features/inventory/item_tooltip.gd").new(title, dish)
	return $Slot._make_custom_tooltip(title)
