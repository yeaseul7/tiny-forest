extends Control

const ItemTooltip := preload("res://features/inventory/item_tooltip.gd")

var recipe: Resource
var recipe_status: String
var source: String
var price: String

func present(blueprint: Resource, stock: RefCounted, requirement: String) -> void:
	recipe = blueprint
	source = ""
	price = ""
	recipe_status = requirement
	if stock.progression.learned.has(recipe.id):
		recipe_status = tr("습득 완료")
	elif recipe.learn_on_level:
		source = tr("자동 습득")
	elif recipe.listed_in_shop or stock.progression.Life.WOODY_RECIPES.has(recipe.id):
		source = tr("농장 상점") if recipe.listed_in_shop else tr("우디의 목공소")
		price = tr("%d원") % recipe.price if recipe.price else tr("무료 제작법")
		if recipe_status.is_empty():
			recipe_status = stock.unlock_label(recipe.id)
	elif recipe.id == preload("res://features/greeting/woody_visits.gd").BLOCK:
		recipe_status = tr("텐트 설치 · 첫 벌목")
		source = tr("목공소에서 우디와 대화")
	$Tool.texture = recipe.product.icon
	tooltip_text = tr(recipe.product.display_name)
	accessibility_name = tr("%s 제작법") % tooltip_text if recipe_status.is_empty() else tr("%s 제작법 · %s") % [tooltip_text, recipe_status]
	accessibility_description = tr(recipe.description)
	if not source.is_empty():
		accessibility_description += " · " + source
	if not price.is_empty():
		accessibility_description += " · " + price

func _make_custom_tooltip(title: String) -> Object:
	if recipe == null or title.is_empty():
		return null
	var tip := ItemTooltip.new(title, recipe.product, null, ItemTooltip.Context.WORKBENCH)
	if not recipe_status.is_empty():
		tip.add_stat(recipe.icon, tr("제작법") if source.is_empty() else tr("해금 조건"), recipe_status)
	if not source.is_empty():
		tip.add_stat(recipe.icon, tr("습득 방법"), source)
	if not price.is_empty():
		tip.add_stat(ItemTooltip.COIN, tr("제작법 가격"), price)
	return tip
