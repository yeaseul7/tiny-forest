extends HBoxContainer

const Seasons := preload("res://config/season_catalog.gd")
const TEXTURES := {
	"spring": preload("res://assets/ui/seasons/spring.png"),
	"summer": preload("res://assets/ui/seasons/summer.png"),
	"autumn": preload("res://assets/ui/seasons/autumn.png"),
	"winter": preload("res://assets/ui/seasons/winter.png"),
}

func _init(ids: PackedStringArray = []) -> void:
	add_theme_constant_override("separation", 4)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not ids.is_empty():
		set_seasons(ids)

func set_seasons(ids: PackedStringArray) -> void:
	for child in get_children():
		child.free()
	for season: Dictionary in Seasons.SEASONS:
		if not ids.has(season.id):
			continue
		var icon := TextureRect.new()
		icon.name = season.id
		icon.texture = TEXTURES[season.id]
		icon.custom_minimum_size = Vector2(16, 16)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.tooltip_text = Seasons.label_for(season.id)
		icon.accessibility_name = icon.tooltip_text
		add_child(icon)
	visible = get_child_count() > 0

static func inline_text(text: String) -> String:
	var result := text.replace("[", "[lb]")
	var all_icons := ""
	for season: Dictionary in Seasons.SEASONS:
		all_icons += "[img=16x16]res://assets/ui/seasons/%s.png[/img]" % season.id
	var names := {TranslationServer.translate("사계절"): all_icons}
	for season: Dictionary in Seasons.SEASONS:
		names[Seasons.label_for(season.id)] = "[img=16x16]res://assets/ui/seasons/%s.png[/img]" % season.id
	for label: String in names:
		var word := RegEx.new()
		word.compile("(?<![\\p{L}\\p{N}\\p{M}])" + label + "(?=[ \\t]*(?:$|[·,\\n]))")
		result = word.sub(result, names[label], true)
	return result
