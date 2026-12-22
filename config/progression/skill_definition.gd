extends Resource

@export var id: String
@export var title: String
@export var icon: Texture2D
@export_range(1, 10) var level_cap := 2
# 레벨별 누적 경험치 기준은 Lv.1의 0점부터 시작한다.
@export var xp_thresholds: PackedInt32Array
@export var action_xp: Dictionary[String, int]
@export var required_xp_detail: Dictionary[String, String]
