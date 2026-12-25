extends VBoxContainer

enum Context { ITEM, SHOP_RECIPE, WORKBENCH, BAG }

const Item := preload("res://config/item_definition.gd")
const Fertilizer := preload("res://config/fertilizer_definition.gd")
const CLOCK := preload("res://assets/ui/shop_clock.png")
const COIN := preload("res://assets/ui/shop_coin.png")
const FERTILIZER := preload("res://assets/items/fertilizer.png")
const SPROUT := preload("res://assets/ui/tooltip_sprout.tres")
const SeasonIcons := preload("res://features/ui/season_icons.gd")
const HarvestTools := preload("res://features/ui/harvest_tool_icons.gd")

var _detail := false

func _init(title: String, item: Item, hands: Resource = null, context: Context = Context.ITEM) -> void:
	_detail = context == Context.BAG
	if _detail:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_theme_constant_override("separation", 3)
	else:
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
		Item.Kind.FOOD:
			add_stat(preload("res://assets/ui/stamina_bolt.png"), tr("체력 회복"), "+%d" % item.stamina_gain)
		Item.Kind.MATERIAL, Item.Kind.WORKBENCH, Item.Kind.TOOL when item.tilling_tool == null:
			if item.kind == Item.Kind.MATERIAL and not preload("res://config/progression/life_catalog.gd").ITEMS.has(item.id):
				_prices(item, context)
				return
			var hint := Label.new()
			if _detail:
				hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			else:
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
	_prices(item, context)

func _prices(item: Item, context: Context) -> void:
	if context in [Context.ITEM, Context.BAG] and item.buy_price > 0:
		add_stat(COIN, tr("구매"), tr("%d원") % item.buy_price)
	if context in [Context.ITEM, Context.BAG] and item.sell_price > 0:
		add_stat(COIN, tr("판매"), tr("%d원") % item.sell_price)

func _add_tool(tool: Resource, context: Context) -> void:
	if not _detail and not tool.purpose.is_empty():
		add_stat(SPROUT, tr("용도"), tr(tool.purpose))
	add_stat(CLOCK, tr("경작 시간") if tool.supported_actions.has("till") else tr("작업 시간"), tool.duration_text())
	if tool.supported_actions.has("harvest"):
		if not _detail:
			add_stat(SPROUT, tr("수확 가능 등급"), tr("%d등급까지") % tool.harvest_grade)
		if context != Context.WORKBENCH and (not _detail or tool.harvest_time_multiplier < 1.0):
			add_stat(CLOCK, tr("수확 시간 단축"), tool.harvest_reduction_text())
	add_stat(preload("res://assets/ui/slot.png"), tr("작업 범위"), tool.range_text())

func add_stat(texture: Texture2D, caption: String, value: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	add_child(row)
	if not _detail:
		var icon := TextureRect.new()
		icon.texture = texture
		icon.custom_minimum_size = Vector2(16, 16)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)
	if _detail and value.is_empty():
		return row
	var key := Label.new()
	key.text = caption
	if _detail:
		key.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		key.theme_type_variation = &"TooltipLabel"
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(key)
	if not value.is_empty():
		var amount := Label.new()
		amount.text = value
		amount.theme_type_variation = &"RecipeHeading" if _detail else &"TooltipLabel"
		row.add_child(amount)
	return row
