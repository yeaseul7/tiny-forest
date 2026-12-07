extends Resource

@export var id: String
@export var title: String
@export var icon: Texture2D
@export_range(1, 10) var level_cap := 2
# 키는 도달할 레벨이며 목표는 그 직전 레벨에 주어진다. on_request는 수락 시 공개한다.
# 해당 단계의 모든 목표를 완료해야 승급한다. 행동 조건이 없는 의뢰는 의뢰 완료 시 기록한다.
@export var missions: Dictionary[int, Array]
