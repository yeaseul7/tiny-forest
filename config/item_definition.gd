extends Resource

enum Kind { TOOL, SEED, SEEDLING, FERTILIZER, CROP, MATERIAL, STORAGE, WORKBENCH, FOOD }

@export var id: String
@export var display_name: String
@export_multiline var description: String
@export var kind: Kind = Kind.TOOL
const CropDefinition = preload("res://config/crops/crop_definition.gd")

var is_rare_produce := false

const PlacementShape := preload("res://config/placement_shape.gd")
@export var placement: PlacementShape
@export var crop: CropDefinition
@export var icon: Texture2D
@export var held_texture: Texture2D
@export var work_texture: Texture2D
@export var sprite_frames: SpriteFrames
@export_range(0.25, 8.0) var art_density: float = 1.0
# 대기·걷기 시트의 픽셀 밀도가 작업 시트와 다를 때 지정한다.
@export_range(0.0, 8.0, 0.25) var held_density: float = 0.0
@export var held_foot := Vector2(24, 52)
@export var work_foot := Vector2(24, 52)
# 도구는 한 칸에 하나, 0이면 인벤토리의 기본 중첩 수를 사용한다.
@export_range(0, 9999) var stack_limit: int = 0
@export_range(0, 99999) var buy_price: int = 0
@export_range(0, 99999) var sell_price: int = 0
@export var consumable: bool = false
@export_range(0, 100) var stamina_gain := 0
# 기존 리소스 필드명으로 경작·파종·물·비료 공통 작업 설정을 참조한다.
@export var tilling_tool: Resource

func max_stack(default_limit: int) -> int:
	return 1 if kind == Kind.TOOL else (stack_limit if stack_limit > 0 else default_limit)
