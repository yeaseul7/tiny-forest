extends VBoxContainer

const CATALOG = preload("res://config/shop/farm_shop.tres")
const Fertilizer := preload("res://config/fertilizer_definition.gd")
const SeasonCatalog := preload("res://config/season_catalog.gd")

func growth_time(seconds: int) -> String:
	if seconds < 60:
		return "%d초" % seconds
	if seconds % 60 == 0:
		return "%d분" % (seconds / 60)
	return "%d분 %d초" % [seconds / 60, seconds % 60]

func show_item(item: Resource, inventory: RefCounted, texture: Texture2D, purchase_id: String) -> void:
	var seed: Resource = item
	var produce: Resource
	if item.kind == item.Kind.CROP:
		produce = item
		seed = null
		for candidate in inventory.catalog.values():
			if candidate.crop != null and item.id in [candidate.crop.id, candidate.crop.rare_id]:
				seed = candidate
				break
	elif CATALOG.accepts_sale(item):
		produce = item
		seed = null
	elif item.crop != null:
		produce = inventory.catalog.get(String(item.crop.id))

	%DetailIcon.texture = texture
	%DetailIcon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if texture != item.icon else TextureRect.STRETCH_KEEP_CENTERED
	%DetailName.text = item.display_name
	var equipment: Resource = item.tilling_tool if item.kind == item.Kind.TOOL else null
	%Owned.text = "보유 %d개" % inventory.quantity(item.id)
	if not purchase_id.is_empty():
		var skill: String = inventory.required_skill(purchase_id)
		var level: int = inventory.required_level(purchase_id)
		if level > 1 and not skill.is_empty() and inventory.progression.level(skill) >= level:
			%Owned.text += " · %s Lv.%d" % [inventory.progression.skills[skill].title, level]
	%DetailSubtitle.text = equipment.purpose if equipment != null else ""
	if seed != null and seed.crop != null:
		%DetailSubtitle.text = "수확 도구 %s" % seed.crop.harvest_requirement()
	elif equipment != null and equipment.supported_actions.has("harvest"):
		%DetailSubtitle.text += " · %d등급까지" % equipment.harvest_grade
	%DetailSubtitle.visible = not %DetailSubtitle.text.is_empty()
	%Info.text = "%s · 성장 시간 %s 단축" % [item.grade, item.reduction_text()] if item is Fertilizer else item.description
	if seed != null and seed.crop != null:
		var seasons := SeasonCatalog.planting_label(seed.crop.seasons)
		if not seasons.is_empty():
			%Info.text = "%s 파종" % seasons
	if item.is_rare_produce:
		%Info.text = "희귀 수확물 · " + %Info.text
	elif item is Fertilizer:
		%Info.text += " · 희귀 %d%%" % item.rare_percent
	%Info.visible = equipment == null and not %Info.text.is_empty()
	%RangeFact.visible = equipment != null
	%ReductionFact.visible = equipment != null and equipment.supported_actions.has("harvest")
	%GrowthFact.visible = equipment != null or (seed != null and seed.crop != null)
	%GrowthKey.text = "작업 시간" if equipment != null else "성장 시간"
	if equipment != null:
		%Growth.text = equipment.duration_text()
		%Reach.text = equipment.range_text()
		%Reduction.text = equipment.harvest_reduction_text()
		if equipment.supported_actions.has("till"):
			%GrowthKey.text = "경작 시간"
	elif %GrowthFact.visible:
		%Growth.text = growth_time(seed.crop.growth_seconds)
	%SeedPriceFact.visible = CATALOG.offers(seed)
	if %SeedPriceFact.visible:
		%SeedPriceKey.text = "씨앗 구매" if seed.crop else "구매"
		if equipment != null:
			%SeedPriceKey.text = "가격"
		%SeedPrice.text = "%d원" % seed.buy_price
	%HarvestPriceFact.visible = CATALOG.accepts_sale(produce)
	if %HarvestPriceFact.visible:
		%HarvestPrice.text = "%d원" % produce.sell_price

func show_recipe(recipe: Resource, inventory: RefCounted, learned: bool) -> void:
	%RecipeMaterials.visible = recipe != null
	if recipe:
		%DetailSubtitle.show()
		var skill: String = inventory.progression.skills[recipe.skill].title
		%DetailSubtitle.text = "%s 제작법" % skill
		%SeedPriceFact.visible = not learned
		%SeedPriceKey.text = "레시피 가격"
		%SeedPrice.text = "%d원" % recipe.price
		%Info.hide()
		%GrowthFact.hide()
		%RangeFact.hide()
		%ReductionFact.hide()
		%HarvestPriceFact.hide()
