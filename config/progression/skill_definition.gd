extends Resource

@export var id: String
@export var title: String
@export var icon: Texture2D
@export_range(1, 10) var level_cap := 2
# 레벨별 누적 경험치 기준은 Lv.1의 0점부터 시작한다.
@export var xp_thresholds: PackedInt32Array
@export var action_xp: Dictionary[String, int]
@export var required_xp_detail: Dictionary[String, String]
@export var gather_xp: Dictionary[String, int]

func points_for(action: String, item: String, detail: String) -> int:
	var required: String = required_xp_detail.get(action, "")
	if not required.is_empty() and required != detail:
		return 0
	var base: int = action_xp.get(action, 0)
	if action == "gather" and not gather_xp.is_empty():
		# 같은 품목도 채취한 시설에 따라 점수가 달라진다.
		return gather_xp.get(item + "/" + detail, gather_xp.get(item, base))
	return base
