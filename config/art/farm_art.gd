extends Resource

@export var background_tint: Color = Color.WHITE
@export var tree_tint: Color = Color.WHITE

# 원본의 픽셀 수 / 논리 픽셀 수. 논리 타일은 항상 32, 실제 칸 크기는 Grid 설정.
@export_range(0.25, 8.0) var terrain_density: float = 1.0
@export_range(0.25, 8.0) var structure_density: float = 1.0
@export_range(0.25, 8.0) var shopkeeper_density: float = 1.0
@export_range(0.25, 8.0) var crop_density: float = 1.0
@export var terrain: Texture2D
@export var tilled: Texture2D
@export var wet_tilled: Texture2D
@export var planted: Texture2D
@export var wet_planted: Texture2D
@export var fertilizer: Texture2D
@export var ripe_glint: SpriteFrames
@export var untilled: Texture2D
@export var boundaries: Texture2D
@export var grass_corners: Texture2D
@export var bed_rim: Texture2D
@export var footpath: Texture2D
@export var meadow_details: Texture2D
@export var cherry_trees: Texture2D
@export var spring_flowers: Texture2D
@export var trees: Texture2D
@export var fence: Texture2D
@export var seed_shop: Texture2D
@export var workbench: Texture2D
@export var shopkeeper: Texture2D

func density(texture: Texture2D) -> float:
	if texture == shopkeeper:
		return shopkeeper_density
	if texture == fence or texture == trees or texture == cherry_trees or texture == seed_shop:
		return structure_density
	if texture == planted or texture == wet_planted:
		return crop_density
	return terrain_density

func source_region(texture: Texture2D, logical_region: Rect2) -> Rect2:
	var factor := density(texture)
	return Rect2(logical_region.position * factor, logical_region.size * factor)

# 계절 상태가 아닌 현재 봄 외형의 고정 배치다. 충돌·벌목 모델은 바꾸지 않는다.
func tree_texture(cell: Vector2i) -> Texture2D:
	if cherry_trees != null and posmod(cell.x * 17 + cell.y * 31, 5) == 1:
		return cherry_trees
	return trees
