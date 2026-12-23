extends Resource

enum WorkMethod { SINGLE_TILE }

@export var work_method: WorkMethod = WorkMethod.SINGLE_TILE
@export var tool_name: String = "호미"
@export_range(0.1, 30.0, 0.1) var work_duration: float = 2.0
@export var action_durations: Dictionary[String, float] = {}
## 첫 작업 칸을 선택할 수 있는 거리.
@export var work_range: Vector2i = Vector2i.ONE
## 첫 칸을 포함해 시선 방향으로 한 번에 갈 수 있는 칸 수.
@export_range(1, 32, 1, "or_greater") var till_length := 1
## 실제로 경작한 한 칸의 기력 비용.
@export_range(0, 100) var till_stamina := 2
@export var animation_prefix: StringName = &"hoe"
@export var supported_actions: PackedStringArray = PackedStringArray(["till"])
@export_range(0, 2) var harvest_grade := 0
@export_range(0.001, 1.0, 0.001) var harvest_time_multiplier := 1.0
@export_range(0, 3) var axe_grade := 0
@export_range(1, 10) var max_tree_size := 1
## 이 도구로 벤 나무 자리에 그루터기를 남긴다.
@export var leaves_stump := false
@export var purpose: String

func harvest_seconds(base_seconds: float) -> float:
	return base_seconds * harvest_time_multiplier

func harvest_reduction_text() -> String:
	return String.num((1.0 - harvest_time_multiplier) * 100.0, 2).trim_suffix(".0") + "%"

func duration_for(action: String) -> float:
	return action_durations.get(action, work_duration)

func tills_in_rows() -> bool:
	return till_length > 1 and supported_actions.has("till")

func duration_text() -> String:
	var seconds := duration_for("till") if supported_actions.has("till") else work_duration
	return tr("%s초") % String.num(seconds).trim_suffix(".0")

func range_text() -> String:
	if tills_in_rows():
		return tr("전방 1×%d칸") % till_length
	if work_range.x == work_range.y:
		return tr("%d칸 거리") % work_range.x
	return tr("가로 %d칸 · 세로 %d칸") % [work_range.x, work_range.y]
