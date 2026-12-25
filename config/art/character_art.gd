extends Resource

@export var frames: SpriteFrames
@export_range(0.25, 8.0) var density: float = 1.0
## 원본 픽셀 밀도와 별개로 발을 고정한 채 필드와 실내에서 적용할 배율.
@export_range(0.5, 2.0, 0.01) var display_scale: float = 1.0
@export var idle_foot := Vector2(16, 44)
@export var work_foot := Vector2(24, 52)
@export var shadow: Texture2D
@export var shadow_foot := Vector2(16, 44)
@export_range(0.25, 8.0) var shadow_density: float = 1.0

# 논리 픽셀 좌표. 아래·왼쪽·오른쪽·위의 호미 타격 위치.
@export var hoe_contacts := PackedVector2Array([Vector2(11, 5), Vector2(-12, 5), Vector2(14, 0), Vector2(11, -8)])
@export var weed_contacts := PackedVector2Array([Vector2(1, -3), Vector2(-3, -3), Vector2(5, -2), Vector2(-8, -8)])
@export var weed_recoils := PackedVector2Array([Vector2(-8, -13), Vector2(6, -11), Vector2(-7, -12), Vector2(-4, -8)])

## 원본 시트 기준 오른쪽 첫걸음에서 앞으로 뻗은 도구 손잡이의 보정량.
@export var right_stride_grip := Vector2.ZERO

## 논리 픽셀. 기존 손 아이템 시트를 새 본체 손 위치에 맞추는 방향별 이동량.
@export var carry_grip_shifts := PackedVector2Array()
@export var work_grip_shifts: Dictionary[StringName, PackedVector2Array] = {}
