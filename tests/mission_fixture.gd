extends RefCounted

static func foraging(progress: RefCounted) -> void:
	progress.record_action("gather", "twig", "", 36)
	progress.record_action("gather", "vine", "", 27)
	progress.record_action("gather", "pebble", "", 27)

static func first_split(progress: RefCounted) -> void:
	progress.learn_recipe("recipe_chopping_block")
	progress.record_action("craft", "chopping_block")
	progress.record_action("place", "chopping_block")
	progress.record_action("split", "wood", "axe")
