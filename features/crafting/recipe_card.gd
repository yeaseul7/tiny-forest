extends Button

const WOOD_FRAME := preload("res://assets/ui/slot.png")
const GOLD_FRAME := preload("res://assets/ui/slot_gold.png")
const READY_TINT := Color("#75dca5")
const OLIVE := preload("res://features/crafting/olive_frame.tres")

var requirement := ""

func _ready() -> void:
	$Slot/Selection.draw.connect(_draw_corners)

func _draw_corners() -> void:
	var marker: Control = $Slot/Selection
	var corner := Vector2(8, 8)
	for direction in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
		var target := Rect2(direction * (marker.size - corner), corner)
		var source := Rect2(direction * (GOLD_FRAME.get_size() - corner), corner)
		marker.draw_texture_rect_region(GOLD_FRAME, target, source)

func refresh(inventory: RefCounted, recipe: Resource, craft_error: String) -> void:
	var learned: bool = inventory.progression.learned.has(recipe.id)
	var skill: String = inventory.required_skill(recipe.id)
	var level: int = inventory.required_level(recipe.id)
	var eligible: bool = inventory.progression.eligible_for_request(recipe.id)
	var locked := not learned and not eligible
	var requested: bool = inventory.progression.requested_recipe_id == recipe.id
	var caption := ""
	var paper := &"learned"
	var saturation := 1.0
	var brightness := 1.0
	requirement = ""
	if locked:
		paper = &"locked"
		saturation = 0.20
		brightness = 0.68
		caption = "%s Lv.%d" % [tr(inventory.progression.skills[skill].title), level]
		requirement = caption + (tr(" 달성 시 자동 습득") if recipe.auto_learn else tr(" 필요"))
	elif not learned:
		paper = &"available"
		saturation = 0.72
		brightness = 0.94
		requirement = ""
	$Slot/Paper.self_modulate = get_theme_color(paper)
	var ready := learned and craft_error.is_empty()
	$Slot/Frame.texture = GOLD_FRAME if ready else WOOD_FRAME
	$Slot/Frame.material = OLIVE if ready else null
	$Slot/Frame.self_modulate = READY_TINT if ready else Color.WHITE
	$Slot/LearnedCheck.visible = learned
	$Slot/Tool.texture = recipe.product.icon
	var tint: ShaderMaterial = $Slot/Tool.material
	tint.set_shader_parameter("saturation", saturation)
	tint.set_shader_parameter("brightness", brightness)
	$Name.text = tr(recipe.product.display_name)
	$Slot/Lock.visible = locked
	if requested:
		$State.text = tr("의뢰 중")
	elif eligible:
		$State.text = tr("의뢰 가능")
	else:
		$State.text = caption
	var status: String = requirement if locked else $State.text
	if learned:
		status = tr("습득 완료")
	accessibility_name = tr("%s 제작법 · %s") % [tr(recipe.product.display_name), status]
	if learned and recipe.auto_learn:
		accessibility_name += tr(" · %s Lv.%d 자동 습득") % [tr(inventory.progression.skills[skill].title), level]
	if requested and learned:
		accessibility_name += tr(" · 의뢰 중")
	accessibility_description = tr(recipe.description)
	tooltip_text = tr(recipe.product.display_name)


func _make_custom_tooltip(_title: String) -> Object:
	var tip := preload("res://features/inventory/item_tooltip.gd").new(tooltip_text, null)
	var label := Label.new()
	label.text = accessibility_name.get_slice(" · ", 1)
	tip.add_child(label)
	return tip
