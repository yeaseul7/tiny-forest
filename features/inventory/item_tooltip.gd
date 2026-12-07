extends VBoxContainer

enum Context { ITEM, SHOP_RECIPE, WORKBENCH }

const Item := preload("res://config/item_definition.gd")
const Fertilizer := preload("res://config/fertilizer_definition.gd")
const CLOCK := preload("res://assets/ui/shop_clock.png")
const COIN := preload("res://assets/ui/shop_coin.png")
const FERTILIZER := preload("res://assets/items/fertilizer.png")
const SPROUT := preload("res://assets/ui/tooltip_sprout.tres")
const SeasonIcons := preload("res://features/ui/season_icons.gd")
const HarvestTools := preload("res://features/ui/harvest_tool_icons.gd")

func _init(title: String, item: Item, hands: Resource = null, context: Context = Context.ITEM) -> void:
	var heading := Label.new()
	heading.theme_type_variation = &"TooltipTitle"
	heading.text = title
	add_child(heading)
	add_theme_constant_override("separation", 5)
	if item == null:
		if hands != null:
			_add_tool(hands, context)
		return
	match item.kind:
		Item.Kind.SEED, Item.Kind.SEEDLING:
			if item.crop != null:
				var row := add_stat(SPROUT, tr("수확 도구 및 계절"), "")
				var tools := HarvestTools.new(item.crop)
				tools.name = "HarvestTools"
				row.add_child(tools)
				if not item.crop.seasons.is_empty():
					var seasons := SeasonIcons.new(item.crop.seasons)
					seasons.name = "Seasons"
					row.add_child(seasons)
				add_stat(CLOCK, tr("성장"), tr("%d초") % item.crop.growth_seconds)
				if item.crop.harvests_per_plant > 1:
					add_stat(preload("res://assets/ui/slot.png"), tr("수확 횟수"), tr("%d회") % item.crop.harvests_per_plant)
					add_stat(CLOCK, tr("재성장"), tr("%d초") % item.crop.regrowth_seconds)
				if item.crop.requires_fertilizer:
					add_stat(FERTILIZER, tr("비료"), tr("필수"))
		Item.Kind.PESTICIDE:
			add_stat(SPROUT, tr("효과"), tr("한 칸의 해충 제거"))
			add_stat(CLOCK, tr("해충 예방"), tr("%d초") % int(preload("res://features/farm/crop_events.gd").PESTICIDE_SECONDS))
		Item.Kind.WORKBENCH:
			var hint := Label.new()
			hint.theme_type_variation = &"TooltipLabel"
			hint.text = tr(item.description)
			add_child(hint)
		Item.Kind.CROP:
			if item.is_rare_produce:
				add_stat(SPROUT, tr("등급"), tr("희귀"))
		Item.Kind.TOOL:
			if item.tilling_tool != null:
				_add_tool(item.tilling_tool, context)
		Item.Kind.FERTILIZER:
			if item is Fertilizer:
				add_stat(item.icon, tr("등급"), tr(item.grade))
				add_stat(CLOCK, tr("성장 시간 단축"), item.reduction_text())
				add_stat(SPROUT, tr("희귀 작물"), "%d%%" % item.rare_percent)
	if context == Context.ITEM and item.buy_price > 0:
		add_stat(COIN, tr("구매"), tr("%d원") % item.buy_price)
	if context == Context.ITEM and item.sell_price > 0:
		add_stat(COIN, tr("판매"), tr("%d원") % item.sell_price)

func _add_tool(tool: Resource, context: Context) -> void:
	if not tool.purpose.is_empty():
		add_stat(SPROUT, tr("용도"), tr(tool.purpose))
	add_stat(CLOCK, tr("경작 시간") if tool.supported_actions.has("till") else tr("작업 시간"), tool.duration_text())
	if tool.supported_actions.has("harvest"):
		add_stat(SPROUT, tr("수확 가능 등급"), tr("%d등급까지") % tool.harvest_grade)
		if context != Context.WORKBENCH:
			add_stat(CLOCK, tr("수확 시간 단축"), tool.harvest_reduction_text())
	add_stat(preload("res://assets/ui/slot.png"), tr("작업 범위"), tool.range_text())

func add_stat(texture: Texture2D, caption: String, value: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	add_child(row)
	var icon := TextureRect.new()
	icon.texture = texture
	icon.custom_minimum_size = Vector2(16, 16)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(icon)
	var key := Label.new()
	key.text = caption
	key.theme_type_variation = &"TooltipLabel"
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(key)
	if not value.is_empty():
		var amount := Label.new()
		amount.text = value
		amount.theme_type_variation = &"TooltipLabel"
		row.add_child(amount)
	return row
