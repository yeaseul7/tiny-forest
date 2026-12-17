extends Resource

@export var id: String
@export var title: String
@export var icon: Texture2D
@export_range(1, 10) var level_cap := 2
# 도달할 레벨을 키로 쓰며, 직전 레벨에서 모든 기본 미션을 달성하면 승급한다.
@export var missions: Dictionary[int, Array]
@export var xp_thresholds: PackedInt32Array
@export var action_xp: Dictionary[String, int]
@export var required_xp_detail: Dictionary[String, String]
