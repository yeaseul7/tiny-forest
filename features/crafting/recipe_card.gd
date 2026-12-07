extends Button

const WOOD_FRAME := preload("res://assets/ui/slot.png")
const GOLD_FRAME := preload("res://assets/ui/slot_gold.png")
const READY_TINT := Color("#75dca5")
const OLIVE := preload("res://features/crafting/olive_frame.tres")

var requirement := ""

func _ready() -> void:
	$Slot/Selection.draw.connect(_draw_corners)
	$Name.minimum_size_changed.connect(_fit_caption)

func _fit_caption() -> void:
	var label: Label = $Name
	custom_minimum_size.y = maxf(63, label.offset_top + label.get_combined_minimum_size().y + 2)

func _draw_corners() -> void:
	var marker: Control = $Slot/Selection
	var corner := Vector2(8, 8)
	for direction in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
		var target := Rect2(direction * (marker.size - corner), corner)
		var source := Rect2(direction * (GOLD_FRAME.get_size() - corner), corner)
		marker.draw_texture_rect_region(GOLD_FRAME, target, source)

func refresh(inventory: RefCounted, recipe: Resource, craft_error: String) -> void:
	var learned: bool = inventory.progression.learned.has(recipe.id)
	var paper := &"learned"
	var saturation := 1.0
	var brightness := 1.0
	requirement = "" if learned else inventory.purchase_lock_reason(recipe.id)
	if not requirement.is_empty():
		paper = &"locked"
		saturation = 0.20
		brightness = 0.68
	elif not learned:
		paper = &"available"
		saturation = 0.72
		brightness = 0.94
	$Slot/Paper.self_modulate = get_theme_color(paper)
	var ready := learned and craft_error.is_empty()
	$Slot/Frame.texture = GOLD_FRAME if ready else WOOD_FRAME
	$Slot/Frame.material = OLIVE if ready else null
	$Slot/Frame.self_modulate = READY_TINT if ready else Color.WHITE
	$Slot/LearnedCheck.visible = learned
	var tint: ShaderMaterial = $Slot/Tool.material
	tint.set_shader_parameter("saturation", saturation)
	tint.set_shader_parameter("brightness", brightness)
	$Name.text = recipe.product.display_name
	$Slot/Lock.visible = not requirement.is_empty()
	$Slot.present(recipe, inventory, requirement)
	accessibility_name = $Slot.accessibility_name
	accessibility_description = $Slot.accessibility_description
	tooltip_text = $Slot.tooltip_text

func _make_custom_tooltip(title: String) -> Object:
	return $Slot._make_custom_tooltip(title)
