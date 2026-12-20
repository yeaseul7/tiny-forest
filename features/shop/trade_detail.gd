extends VBoxContainer

const CATALOG = preload("res://config/shop/farm_shop.tres")
const Fertilizer := preload("res://config/fertilizer_definition.gd")

func growth_time(seconds: int) -> String:
	if seconds < 60:
		return tr("%d초") % seconds
	if seconds % 60 == 0:
		return tr("%d분") % (seconds / 60)
	return tr("%d분 %d초") % [seconds / 60, seconds % 60]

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
	%DetailName.text = tr(item.display_name)
	var equipment: Resource = item.tilling_tool if item.kind == item.Kind.TOOL else null
	%Owned.text = tr("보유 %d개") % inventory.quantity(item.id)
	var skill: String = inventory.required_skill(purchase_id)
	var level: int = inventory.required_level(purchase_id)
	%UnlockFact.visible = not purchase_id.is_empty() and not skill.is_empty() and level > 1
	if %UnlockFact.visible:
		var current: int = inventory.progression.level(skill)
		%UnlockFact.get_node("Icon").texture = inventory.progression.skills[skill].icon
		%Unlock.text = "%s Lv.%d" % [tr(inventory.progression.skills[skill].title), level]
		%Unlock.theme_type_variation = &"UnmetRequirement" if current < level else &""
	%HarvestSeasonFact.visible = seed != null and seed.crop != null
	if %HarvestSeasonFact.visible:
		%HarvestTool.set_crop(seed.crop, inventory)
		%PlantingSeasons.set_seasons(seed.crop.seasons)
	%DetailSubtitle.text = tr(equipment.purpose) if equipment != null else ""
	if equipment != null and equipment.supported_actions.has("harvest"):
		%DetailSubtitle.text += tr(" · %d등급까지") % equipment.harvest_grade
	%DetailSubtitle.visible = not %DetailSubtitle.text.is_empty()
	%Info.text = tr("%s · 성장 시간 %s 단축") % [tr(item.grade), item.reduction_text()] if item is Fertilizer else tr(item.description)
	if %HarvestSeasonFact.visible and %PlantingSeasons.visible:
		%Info.text = ""
	if item.is_rare_produce:
		%Info.text = (tr("희귀 수확물 · ") + %Info.text).trim_suffix(" · ")
	elif item is Fertilizer:
		%Info.text += tr(" · 희귀 %d%%") % item.rare_percent
	%Info.visible = equipment == null and not %Info.text.is_empty()
	%RangeFact.visible = equipment != null
	%ReductionFact.visible = equipment != null and equipment.supported_actions.has("harvest")
	%GrowthFact.visible = equipment != null or (seed != null and seed.crop != null)
	%GrowthKey.text = tr("작업 시간") if equipment != null else tr("성장 시간")
	if equipment != null:
		%Growth.text = equipment.duration_text()
		%Reach.text = equipment.range_text()
		%Reduction.text = equipment.harvest_reduction_text()
		if equipment.supported_actions.has("till"):
			%GrowthKey.text = tr("경작 시간")
	elif %GrowthFact.visible:
		%Growth.text = growth_time(seed.crop.growth_seconds)
	%SeedPriceFact.visible = CATALOG.offers(seed)
	if %SeedPriceFact.visible:
		%SeedPriceKey.text = tr("씨앗 구매") if seed.crop else tr("구매")
		if equipment != null:
			%SeedPriceKey.text = tr("가격")
		%SeedPrice.text = tr("%d원") % seed.buy_price
	%HarvestPriceFact.visible = CATALOG.accepts_sale(produce)
	if %HarvestPriceFact.visible:
		%HarvestPrice.text = tr("%d원") % produce.sell_price

func show_recipe(recipe: Resource, inventory: RefCounted, learned: bool) -> void:
	%RecipeMaterials.visible = recipe != null
	if recipe:
		%DetailName.text = tr(recipe.product.display_name) + tr(" 제작법")
		%HarvestSeasonFact.hide()
		%DetailSubtitle.show()
		var skill: String = tr(inventory.progression.skills[recipe.skill].title)
		%DetailSubtitle.text = tr("%s 제작법") % skill
		%SeedPriceFact.visible = not learned
		%SeedPriceKey.text = tr("제작법 가격")
		%SeedPrice.text = tr("%d원") % recipe.price
		%Info.hide()
		%GrowthFact.hide()
		%RangeFact.hide()
		%ReductionFact.hide()
		%HarvestPriceFact.hide()
