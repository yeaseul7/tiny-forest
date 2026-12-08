extends Resource
## 날씨 화면 연출의 파티클 한 층. 화면에 보이는 영역 전체에서 생성한다.

@export var texture: Texture2D
## 가로로 이어 붙인 프레임 수
@export_range(1, 8) var frames := 1
## true면 수명 동안 프레임을 차례로 재생하고, false면 프레임 하나를 무작위로 고른다.
@export var animate := false
@export_range(1, 1000) var amount := 100
@export_range(0.05, 10.0) var lifetime := 0.6
## 월드 단위(32px 타일 기준) 초당 이동량
@export var velocity := Vector2(0, 360)
@export_range(0.0, 180.0) var spread := 0.0
@export var spin := false
