extends VBoxContainer

const Item := preload("res://config/item_definition.gd")
const Fertilizer := preload("res://config/fertilizer_definition.gd")
const CLOCK := preload("res://assets/ui/shop_clock.png")
const COIN := preload("res://assets/ui/shop_coin.png")
const FERTILIZER := preload("res://assets/items/fertilizer.png")
const SPROUT := preload("res://assets/ui/tooltip_sprout.tres")
const SEASONS := {"spring": "봄", "summer": "여름", "autumn": "가을", "winter": "겨울"}

var _inventory: RefCounted
var _store: RefCounted
var _slot_index := -1
var _produce_id: String
var _remaining_label: Label

func _init(title: String, item: Item, hands: Resource = null, inventory: RefCounted = null, show_item_prices: bool = true, source: RefCounted = null, index := -1) -> void:
	set_process(false)
	var heading := Label.new()
	heading.theme_type_variation = &"TooltipTitle"
	heading.text = title
	add_child(heading)
	add_theme_constant_override("separation", 5)
	if item == null:
		if hands != null:
			_add_tool(hands)
		return
	match item.kind:
		Item.Kind.SEED, Item.Kind.SEEDLING:
			if item.crop != null:
				var seasons := PackedStringArray()
				for season in item.crop.seasons:
					if not season.is_empty():
						seasons.append(SEASONS.get(season, season))
				if not seasons.is_empty():
					add_stat(SPROUT, "재배 계절", " · ".join(seasons))
				add_stat(CLOCK, "성장", "%d초" % item.crop.growth_seconds)
				if item.crop.requires_fertilizer:
					add_stat(FERTILIZER, "비료", "필수")
		Item.Kind.CROP:
			if item.is_rare_produce:
				add_stat(SPROUT, "등급", "희귀")
			if inventory != null and item.shelf_life_seconds > 0:
				_inventory = inventory
				_store = source
				_slot_index = index
				_produce_id = item.id
				_remaining_label = add_stat(CLOCK, "먼저 상하기까지", "")
				_update_remaining()
				set_process(true)
		Item.Kind.TOOL:
			if item.tilling_tool != null:
				_add_tool(item.tilling_tool)
		Item.Kind.FERTILIZER:
			if item is Fertilizer:
				add_stat(item.icon, "등급", item.grade)
				add_stat(CLOCK, "성장 시간 단축", item.reduction_text())
				add_stat(SPROUT, "희귀 작물", "%d%%" % item.rare_percent)
	if show_item_prices and item.buy_price > 0:
		add_stat(COIN, "구매", "%d원" % item.buy_price)
	if show_item_prices and item.sell_price > 0:
		add_stat(COIN, "판매", "%d원" % item.sell_price)

func _process(_delta: float) -> void:
	if _remaining_label != null:
		_update_remaining()

func _update_remaining() -> void:
	var seconds: int = _inventory.remaining_fresh_seconds(_produce_id, _store, _slot_index)
	_remaining_label.text = "%d분 %02d초" % [seconds / 60, seconds % 60] if seconds > 0 else "보유 없음"

func _add_tool(tool: Resource) -> void:
	if not tool.purpose.is_empty():
		add_stat(SPROUT, "용도", tool.purpose)
	add_stat(CLOCK, "경작 시간" if tool.supported_actions.has("till") else "작업 시간", tool.duration_text())
	if tool.supported_actions.has("harvest"):
		add_stat(CLOCK, "수확 시간 단축", "%d%%" % tool.harvest_reduction_percent)
	add_stat(preload("res://assets/ui/slot.png"), "작업 범위", tool.range_text())

func add_stat(texture: Texture2D, caption: String, value: String) -> Label:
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
	var amount := Label.new()
	amount.text = value
	amount.theme_type_variation = &"TooltipLabel"
	row.add_child(amount)
	return amount
