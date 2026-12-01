extends Resource

@export var frames: SpriteFrames
@export_range(0.25, 8.0) var density: float = 1.0
@export var idle_foot := Vector2(16, 44)
@export var work_foot := Vector2(24, 52)
@export var shadow: Texture2D
@export var shadow_foot := Vector2(16, 44)
@export_range(0.25, 8.0) var shadow_density: float = 1.0

# 논리 픽셀 좌표. 아래·왼쪽·오른쪽·위의 호미 타격 위치.
@export var hoe_contacts := PackedVector2Array([Vector2(11, 5), Vector2(-12, 5), Vector2(14, 0), Vector2(11, -8)])
