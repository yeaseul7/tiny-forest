extends HBoxContainer

const HANDS := preload("res://assets/ui/harvest_hand.png")
const DEFAULT_TOOLS := [preload("res://config/items/hoe.tres"), preload("res://config/items/mattock.tres")]

func _init(crop: Resource = null, stock: RefCounted = null) -> void:
	add_theme_constant_override("separation", 4)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if crop != null:
		set_crop(crop, stock)

func set_crop(crop: Resource, stock: RefCounted = null) -> void:
	for child in get_children():
		child.free()
	tooltip_text = crop.harvest_requirement()
	accessibility_name = tooltip_text
	if crop.min_harvest_grade == 0:
		_add_icon("hands", HANDS, tr("맨손 가능"), true)
		return
	var tools: Array = stock.catalog.values() if stock != null else DEFAULT_TOOLS
	tools = tools.filter(func(item): return item.tilling_tool != null and item.tilling_tool.supported_actions.has("harvest") and item.tilling_tool.harvest_grade >= crop.min_harvest_grade)
	tools.sort_custom(func(a, b): return a.tilling_tool.harvest_grade < b.tilling_tool.harvest_grade)
	for item: Resource in tools:
		_add_icon(item.id, item.icon, tr(item.display_name), stock == null or stock.quantity(item.id) > 0)

func _add_icon(id: String, png: Texture2D, title: String, available: bool) -> void:
	var icon := TextureRect.new()
	icon.name = id
	icon.texture = png
	icon.custom_minimum_size = Vector2(16, 16)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.tooltip_text = title
	icon.accessibility_name = title
	add_child(icon)
	icon.self_modulate = Color.WHITE if available else get_theme_color("font_color", &"UnmetRequirement")
