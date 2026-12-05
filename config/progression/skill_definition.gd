extends Resource

@export var id: String
@export var title: String
@export var icon: Texture2D
@export_range(1, 10) var level_cap := 2
# 도달할 레벨별 목표 목록. 순서는 화면 표시 순서다.
@export var missions: Dictionary[int, Array]
