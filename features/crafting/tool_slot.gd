extends Control

const ItemTooltip := preload("res://features/inventory/item_tooltip.gd")

var recipe: Resource
var recipe_status: String

func present(blueprint: Resource, stock: RefCounted, requirement: String) -> void:
	recipe = blueprint
	recipe_status = tr("습득 완료") if stock.progression.learned.has(recipe.id) else requirement
	$Tool.texture = recipe.product.icon
	tooltip_text = tr(recipe.product.display_name)
	accessibility_name = tr("%s 제작법") % tooltip_text if recipe_status.is_empty() else tr("%s 제작법 · %s") % [tooltip_text, recipe_status]
	accessibility_description = tr(recipe.description)

func _make_custom_tooltip(title: String) -> Object:
	if recipe == null or title.is_empty():
		return null
	var tip := ItemTooltip.new(title, recipe.product, null, ItemTooltip.Context.WORKBENCH)
	if not recipe_status.is_empty():
		tip.add_stat(recipe.icon, tr("제작법"), recipe_status)
	return tip
