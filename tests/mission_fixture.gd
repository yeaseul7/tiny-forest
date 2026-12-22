extends RefCounted

static func foraging(progress: RefCounted) -> void:
	progress.record_action("gather", "twig", "", 4)
	progress.record_action("gather", "vine", "", 3)
	progress.record_action("gather", "pebble", "", 3)

static func first_split(progress: RefCounted) -> void:
	progress.learn_recipe("recipe_chopping_block")
	progress.record_action("craft", "chopping_block")
	progress.record_action("place", "chopping_block")
	progress.record_action("split", "wood", "axe")
