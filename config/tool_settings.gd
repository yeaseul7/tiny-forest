extends Resource

enum WorkMethod { SINGLE_TILE }

@export var work_method: WorkMethod = WorkMethod.SINGLE_TILE
@export var tool_name: String = "호미"
@export_range(0.1, 30.0, 0.1) var work_duration: float = 1.5
@export var action_durations: Dictionary[String, float] = {}
@export var work_range: Vector2i = Vector2i.ONE
@export var animation_prefix: StringName = &"hoe"
@export var supported_actions: PackedStringArray = PackedStringArray(["till"])
@export var harvest_tool_id: StringName
@export_range(0, 99) var harvest_reduction_percent := 0
@export_range(1, 10) var max_tree_size := 1
@export var purpose: String

func harvest_seconds(base_seconds: float) -> float:
	return base_seconds * (100 - harvest_reduction_percent) / 100.0

func duration_text() -> String:
	return "%s초" % String.num(work_duration).trim_suffix(".0")

func range_text() -> String:
	if work_range.x == work_range.y:
		return "%d칸 거리" % work_range.x
	return "가로 %d칸 · 세로 %d칸" % [work_range.x, work_range.y]
