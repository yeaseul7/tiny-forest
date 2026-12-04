extends Resource

enum Kind { TOOL, SEED, SEEDLING, FERTILIZER, CROP, MATERIAL, STORAGE, WORKBENCH }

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
@export var held_foot := Vector2(24, 52)
@export var work_foot := Vector2(24, 52)
# 0이면 별도 총량 제한 없이 보관 공간을 사용한다.
@export_range(0, 9999) var max_quantity: int = 1
@export_range(0, 99999) var buy_price: int = 0
@export_range(0, 99999) var sell_price: int = 0
@export var consumable: bool = false
# 기존 리소스 필드명으로 경작·파종·물·비료 공통 작업 설정을 참조한다.
@export var tilling_tool: Resource
