extends Resource

enum WorkMethod { SINGLE_TILE }

@export var work_method: WorkMethod = WorkMethod.SINGLE_TILE
@export var tool_name: String = "호미"
@export_range(0.1, 30.0, 0.1) var work_duration: float = 1.5
@export var action_durations: Dictionary[String, float] = {}
@export var work_range: Vector2i = Vector2i.ONE
@export var animation_prefix: StringName = &"hoe"
@export var supported_actions: PackedStringArray = PackedStringArray(["till"])
@export_range(0, 2) var harvest_grade := 0
@export_range(0.001, 1.0, 0.001) var harvest_time_multiplier := 1.0
@export_range(1, 10) var max_tree_size := 1
@export var purpose: String

func harvest_seconds(base_seconds: float) -> float:
	return base_seconds * harvest_time_multiplier

func harvest_reduction_text() -> String:
	return String.num((1.0 - harvest_time_multiplier) * 100.0, 2).trim_suffix(".0") + "%"

func duration_text() -> String:
	return tr("%s초") % String.num(work_duration).trim_suffix(".0")

func range_text() -> String:
	if work_range.x == work_range.y:
		return tr("%d칸 거리") % work_range.x
	return tr("가로 %d칸 · 세로 %d칸") % [work_range.x, work_range.y]
