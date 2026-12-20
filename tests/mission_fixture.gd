extends RefCounted

static func foraging(progress: RefCounted) -> void:
	progress.record_action("gather", "twig", "", 2)
	progress.record_action("gather", "vine")
	progress.record_action("gather", "pebble")
	progress.record_action("craft", "hoe", "", 1, progress.recipes.recipe_hoe.materials)

static func first_split(progress: RefCounted) -> void:
	progress.learn_recipe("recipe_chopping_block")
	progress.record_action("craft", "chopping_block")
	progress.record_action("place", "chopping_block")
	progress.record_action("split", "wood", "axe")
