extends RefCounted

static func foraging(progress: RefCounted) -> void:
	progress.record_action("gather", "twig", "", 2)
	progress.record_action("gather", "vine")
	progress.record_action("craft", "hoe", "", 1, {"twig": 2, "vine": 1})
